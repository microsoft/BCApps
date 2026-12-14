// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace System.Test.Email;

using System.Email;
using System.TestLibraries.Security.AccessControl;
using System.TestLibraries.Utilities;

codeunit 139950 "SMTP Account Permissions UI Tests"
{
    // [FEATURE] SMTP account credential permission UI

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
    procedure ReadPermissionCannotChangePasswordOnPage()
    var
        SMTPAccount: Record "SMTP Account";
        SMTPAccountPage: TestPage "SMTP Account";
    begin
        // [SCENARIO] Read-only users cannot change an SMTP password from the setup page.
        // [GIVEN] An SMTP account with stored credentials and edit-only permissions.
        CreateAccount(SMTPAccount);
        SetPermissions('Email - Edit');
        SMTPAccountPage.OpenEdit();
        SMTPAccountPage.GoToRecord(SMTPAccount);

        // [WHEN] The password field is changed on the page.
        asserterror SMTPAccountPage.Password.SetValue('replacement');
        Assert.ExpectedError(ManageCredentialsPermissionErr);
        SMTPAccountPage.Close();

        // [THEN] The stored credentials remain unchanged.
        VerifyCredentialsUnchanged(SMTPAccount);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure WizardCannotCreateSharedOAuthCredentialsWithReadPermission()
    var
        SMTPAccountWizard: TestPage "SMTP Account Wizard";
    begin
        // [SCENARIO] Read-only users cannot add shared OAuth credentials through the setup wizard.
        // [GIVEN] The wizard has reached the custom OAuth credential step.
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

        // [WHEN] The client ID and client secret fields are changed.
        asserterror SMTPAccountWizard.ClientId.SetValue('replacement');
        Assert.ExpectedError(ManageCredentialsPermissionErr);
        asserterror SMTPAccountWizard.ClientSecret.SetValue('replacement');
        Assert.ExpectedError(ManageCredentialsPermissionErr);

        // [THEN] Both denied updates leave the wizard open for cancellation.
        SMTPAccountWizard.Close();
    end;

    local procedure SetPermissions(RoleId: Code[20])
    begin
        if not PermissionsMock.IsStarted() then
            PermissionsMock.Start();
        PermissionsMock.Set(RoleId);
        PermissionsMock.Assign('Media - Read');
    end;

    local procedure CreateAccount(var SMTPAccount: Record "SMTP Account")
    var
        Credential: SecretText;
    begin
        SetPermissions('SMTP Test Direct');
        SMTPAccount.Id := CreateGuid();
        SMTPAccount."Authentication Type" := SMTPAccount."Authentication Type"::Basic;
        Credential := SecretStrSubstNo('original password');
        SMTPAccount.SetPassword(Credential);
        Credential := SecretStrSubstNo('original client ID');
        SMTPAccount.SetClientId(Credential);
        Credential := SecretStrSubstNo('original client secret');
        SMTPAccount.SetClientSecret(Credential);
        SMTPAccount.Insert();
        Commit();
    end;

    [NonDebuggable]
    local procedure VerifyCredentialsUnchanged(SMTPAccount: Record "SMTP Account")
    var
        Secret: SecretText;
    begin
        Secret := SMTPAccount.GetPassword(SMTPAccount."Password Key");
        Assert.AreEqual('original password', Secret.Unwrap(), 'The shared password must not change.');
        Secret := SMTPAccount.GetClientId(SMTPAccount."Client Id Storage Id");
        Assert.AreEqual('original client ID', Secret.Unwrap(), 'The shared client ID must not change.');
        Secret := SMTPAccount.GetClientSecret(SMTPAccount."Client Secret Storage Id");
        Assert.AreEqual('original client secret', Secret.Unwrap(), 'The shared client secret must not change.');
    end;
}
