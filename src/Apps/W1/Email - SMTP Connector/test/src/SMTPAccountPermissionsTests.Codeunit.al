// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace System.Test.Email;

using System.Email;
using System.TestLibraries.Security.AccessControl;
using System.TestLibraries.Utilities;

codeunit 139781 "SMTP Account Permissions Tests"
{
    Subtype = Test;
    TestPermissions = Disabled;
    RequiredTestIsolation = Codeunit;
    Permissions = tabledata "SMTP Account" = rimd;

    var
        Assert: Codeunit "Library Assert";
        PermissionsMock: Codeunit "Permissions Mock";
        PermissionTestHelper: DotNet PermissionTestHelper;
        ManageCredentialsPermissionErr: Label 'You do not have permission to manage SMTP account credentials.';

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure ReadPermissionCannotCreateCredentials()
    var
        SMTPAccount: Record "SMTP Account";
        Replacement: SecretText;
    begin
        Replacement := SecretStrSubstNo('replacement');
        SetPermissions('Email - Edit');

        asserterror SMTPAccount.SetPassword(Replacement);
        Assert.ExpectedError(ManageCredentialsPermissionErr);
        asserterror SMTPAccount.SetClientId(Replacement);
        Assert.ExpectedError(ManageCredentialsPermissionErr);
        asserterror SMTPAccount.SetClientSecret(Replacement);
        Assert.ExpectedError(ManageCredentialsPermissionErr);

        Assert.IsTrue(IsNullGuid(SMTPAccount."Password Key"), 'A denied write must not allocate a password key.');
        Assert.IsTrue(IsNullGuid(SMTPAccount."Client Id Storage Id"), 'A denied write must not allocate a client ID key.');
        Assert.IsTrue(IsNullGuid(SMTPAccount."Client Secret Storage Id"), 'A denied write must not allocate a client secret key.');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure FilteredWritePermissionCannotCreateCredentials()
    var
        SMTPAccount: Record "SMTP Account";
        Replacement: SecretText;
    begin
        Replacement := SecretStrSubstNo('replacement');
        SetFilteredPermissions();
        Assert.IsTrue(SMTPAccount.WritePermission(), 'The filtered role must grant write permission.');

        asserterror SMTPAccount.SetPassword(Replacement);
        asserterror SMTPAccount.SetClientId(Replacement);
        asserterror SMTPAccount.SetClientSecret(Replacement);

        Assert.IsTrue(IsNullGuid(SMTPAccount."Password Key"), 'A filtered write must not allocate a password key.');
        Assert.IsTrue(IsNullGuid(SMTPAccount."Client Id Storage Id"), 'A filtered write must not allocate a client ID key.');
        Assert.IsTrue(IsNullGuid(SMTPAccount."Client Secret Storage Id"), 'A filtered write must not allocate a client secret key.');
        PermissionTestHelper.Dispose();
        DeleteFilteredPermissions();
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure ReadPermissionCannotChangeOrClearCredentials()
    var
        SMTPAccount: Record "SMTP Account";
        OriginalSMTPAccount: Record "SMTP Account";
    begin
        CreateAccount(SMTPAccount);
        OriginalSMTPAccount := SMTPAccount;
        SetPermissions('Email - Edit');

        VerifyCredentialChangesDenied(SMTPAccount);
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
        Replacement := SecretStrSubstNo('replacement');
        CreateAccount(SMTPAccount);
        TempSMTPAccount := SMTPAccount;
        SetPermissions('Email - Edit');

        VerifyCredentialChangesDenied(TempSMTPAccount);
        VerifyCredentialsUnchanged(TempSMTPAccount, SMTPAccount);

        Clear(TempSMTPAccount);
        asserterror TempSMTPAccount.SetClientId(Replacement);
        Assert.ExpectedError(ManageCredentialsPermissionErr);
        asserterror TempSMTPAccount.SetClientSecret(Replacement);
        Assert.ExpectedError(ManageCredentialsPermissionErr);
        asserterror TempSMTPAccount.SetPassword(Replacement);
        Assert.ExpectedError(ManageCredentialsPermissionErr);
        Assert.IsTrue(IsNullGuid(TempSMTPAccount."Password Key"), 'A temporary account must not bypass authorization.');
        Assert.IsTrue(IsNullGuid(TempSMTPAccount."Client Id Storage Id"), 'A temporary account must not allocate a client ID key.');
        Assert.IsTrue(IsNullGuid(TempSMTPAccount."Client Secret Storage Id"), 'A temporary account must not allocate a client secret key.');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure ReadPermissionCannotChangePasswordOnPage()
    var
        SMTPAccount: Record "SMTP Account";
        SMTPAccountPage: TestPage "SMTP Account";
    begin
        CreateAccount(SMTPAccount);
        SetPermissions('Email - Edit');
        SMTPAccountPage.OpenEdit();
        SMTPAccountPage.GoToRecord(SMTPAccount);

        asserterror SMTPAccountPage.Password.SetValue('replacement');
        Assert.ExpectedError(ManageCredentialsPermissionErr);
        SMTPAccountPage.Close();

        VerifyCredentialsUnchanged(SMTPAccount, SMTPAccount);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure WizardCannotCreateSharedOAuthCredentialsWithReadPermission()
    var
        SMTPAccountWizard: TestPage "SMTP Account Wizard";
    begin
        SetPermissions('Email - Admin');
        SMTPAccountWizard.OpenNew();
        SMTPAccountWizard.NameField.SetValue('Test SMTP account');
        SMTPAccountWizard.SenderTypeField.SetValue(Enum::"SMTP Connector Sender Type"::"Current User");
        SMTPAccountWizard.ServerUrl.SetValue('smtp.example.invalid');
        SMTPAccountWizard.Authentication.SetValue(Enum::"SMTP Authentication Types"::"OAuth 2.0");
        SMTPAccountWizard.Next.Invoke();
        SMTPAccountWizard.Custom.SetValue(true);
        SMTPAccountWizard.Next.Invoke();
        SetPermissions('Email - Edit');

        asserterror SMTPAccountWizard.ClientId.SetValue('replacement');
        Assert.ExpectedError(ManageCredentialsPermissionErr);
        asserterror SMTPAccountWizard.ClientSecret.SetValue('replacement');
        Assert.ExpectedError(ManageCredentialsPermissionErr);

        SMTPAccountWizard.Close();
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure DirectWritePermissionCanManageCredentials()
    begin
        VerifyCredentialManagement('SMTP Test Direct');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure IndirectAdminPermissionCanManageCredentials()
    begin
        VerifyCredentialManagement('Email - Admin');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure DeletePermissionCanCleanUpCredentials()
    var
        SMTPAccount: Record "SMTP Account";
        OriginalSMTPAccount: Record "SMTP Account";
    begin
        CreateAccount(SMTPAccount);
        OriginalSMTPAccount := SMTPAccount;
        SetPermissions('SMTP Test Delete');
        Assert.IsFalse(SMTPAccount.WritePermission(), 'The test must not grant full configuration write permission.');
        VerifyCredentialChangesDenied(SMTPAccount);

        SMTPAccount.Delete(true);

        Assert.IsFalse(SMTPAccount.Get(OriginalSMTPAccount.Id), 'The account must be deleted.');
        VerifyCredentialsDeleted(OriginalSMTPAccount);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure ReadPermissionCannotDeleteCredentialsWithAccount()
    var
        SMTPAccount: Record "SMTP Account";
    begin
        CreateAccount(SMTPAccount);
        SetPermissions('Email - Edit');

        asserterror SMTPAccount.Delete(true);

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
        CreateAccount(SMTPAccount);
        TempSMTPAccount := SMTPAccount;
        TempSMTPAccount.Insert();
        SetPermissions('Email - Edit');

        TempSMTPAccount.Delete(true);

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

    local procedure SetFilteredPermissions()
    var
        TenantPermissionSet: Record "Tenant Permission Set";
        TenantPermission: Record "Tenant Permission";
        RoleId: Code[20];
    begin
        RoleId := 'SMTP TEST FILTER';
        if TenantPermissionSet.Get(EmptyGuid, RoleId) then begin
            TenantPermission.SetRange("App ID", EmptyGuid);
            TenantPermission.SetRange("Role ID", RoleId);
            TenantPermission.DeleteAll(true);
            TenantPermissionSet.Delete(true);
        end;

        TenantPermissionSet."App ID" := EmptyGuid;
        TenantPermissionSet."Role ID" := RoleId;
        TenantPermissionSet.Name := 'SMTP filtered permission test';
        TenantPermissionSet.Insert(true);

        TenantPermission."App ID" := EmptyGuid;
        TenantPermission."Role ID" := RoleId;
        TenantPermission."Object Type" := TenantPermission."Object Type"::"Table Data";
        TenantPermission."Object ID" := Database::"SMTP Account";
        TenantPermission."Read Permission" := TenantPermission."Read Permission"::Yes;
        TenantPermission."Insert Permission" := TenantPermission."Insert Permission"::Yes;
        TenantPermission."Modify Permission" := TenantPermission."Modify Permission"::Yes;
        TenantPermission."Delete Permission" := TenantPermission."Delete Permission"::Yes;
        Evaluate(TenantPermission."Security Filter", 'SMTP Account: Name=Filtered');
        TenantPermission.Insert(true);

        PermissionTestHelper := PermissionTestHelper.PermissionTestHelper();
        PermissionTestHelper.AddEffectivePermissionSet('All Objects');
        PermissionTestHelper.AddEffectivePermissionSet(RoleId);
    end;

    local procedure DeleteFilteredPermissions()
    var
        TenantPermissionSet: Record "Tenant Permission Set";
        TenantPermission: Record "Tenant Permission";
        RoleId: Code[20];
    begin
        RoleId := 'SMTP TEST FILTER';
        TenantPermission.SetRange("App ID", EmptyGuid);
        TenantPermission.SetRange("Role ID", RoleId);
        TenantPermission.DeleteAll(true);
        if TenantPermissionSet.Get(EmptyGuid, RoleId) then
            TenantPermissionSet.Delete(true);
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
