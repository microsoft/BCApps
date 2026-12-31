// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

codeunit 139760 "SMTP Connector Test"
{
    Subtype = Test;
    TestPermissions = Disabled;

    [Test]
    [Scope('OnPrem')]
    [HandlerFunctions('SMTPAccountRegisterPageHandler')]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure TestMultipleAccountsCanBeRegistered()
    var
        TempEmailAccount: Record "Email Account";
        SMTPConnector: Codeunit "SMTP Connector Impl.";
        EmailAccounts: TestPage "Email Accounts";
        AccountIds: array[3] of Guid;
        AccountName: array[3] of Text[250];
        AccountUserId: array[3] of Text[250];
        Index: Integer;
    begin
        // [Scenario] Create multiple SMTP accounts
        Initialize();

        // [When] Multiple accounts are registered
        for Index := 1 to 3 do begin
            SetBasicAccount(Index);

            Assert.IsTrue(SMTPConnector.RegisterAccount(TempEmailAccount), 'Failed to register account.');
            AccountIds[Index] := TempEmailAccount."Account Id";
            AccountName[Index] := SMTPAccountMock.Name();
            AccountUserId[Index] := SMTPAccountMock.UserID();

            // [Then] Accounts are retrieved from the GetAccounts method
            TempEmailAccount.DeleteAll();
            SMTPConnector.GetAccounts(TempEmailAccount);
            Assert.RecordCount(TempEmailAccount, Index);
        end;

        EmailAccounts.OpenView();
        for Index := 1 to 3 do begin
            EmailAccounts.GoToKey(AccountIds[Index], Enum::"Email Connector"::SMTP);
            Assert.AreEqual(AccountName[Index], EmailAccounts.NameField.Value(), 'A different name was expected.');
            Assert.AreEqual(AccountUserId[Index], EmailAccounts.EmailAddress.Value(), 'A different email address was expected.');
        end;
    end;

    [Test]
    [Scope('OnPrem')]
    [HandlerFunctions('SMTPAccountRegisterPageHandler')]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure TestCurrentUserAccountsCanBeRegistered()
    var
        TempEmailAccount: Record "Email Account";
        SMTPConnector: Codeunit "SMTP Connector Impl.";
        AccountIds: array[3] of Guid;
        AccountName: array[3] of Text[250];
        GivenEmail: Text;
        GivenName: Text;
        Index: Integer;
    begin
        // [Scenario] Create multiple SMTP accounts
        Initialize();
        GivenEmail := Any.Email();
        GivenName := Any.AlphabeticText(250);
        SetCurrentUserMailInfo(GivenName, GivenEmail);

        // [When] Multiple accounts are registered
        for Index := 1 to 3 do begin
            SetCurrentUserAccount(Index);

            Assert.IsTrue(SMTPConnector.RegisterAccount(TempEmailAccount), 'Failed to register account.');
            AccountIds[Index] := TempEmailAccount."Account Id";
            AccountName[Index] := SMTPAccountMock.Name();

            // [Then] Accounts are retrieved from the GetAccounts method
            TempEmailAccount.DeleteAll();
            SMTPConnector.GetAccounts(TempEmailAccount);
            Assert.IsTrue(TempEmailAccount.Get(AccountIds[Index], Enum::"Email Connector"::SMTP), 'Email account does not exist.');
            Assert.AreEqual(AccountName[Index], TempEmailAccount.Name, 'A different name was expected.');
            Assert.AreEqual(GivenEmail, TempEmailAccount."Email Address", 'A different email address was expected.');
        end;
    end;

    [Test]
    [Scope('OnPrem')]
    [HandlerFunctions('SMTPAccountRegisterPageHandler')]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure TestCurrentUserAccountWithBlankContactEmail()
    var
        TempEmailAccount: Record "Email Account";
        EmailMessage: Codeunit "Email Message";
        SMTPConnector: Codeunit "SMTP Connector Impl.";
        AccountId: Guid;
        AccountName: Text[250];
        GivenName: Text;
        UserHasNoContactEmailErr: Label 'The user specified for SMTP emailing does not have a contact email set. Please update the user''s contact email to use Current User type for SMTP.';
    begin
        // [Scenario] Create multiple SMTP accounts
        Initialize();
        GivenName := Any.AlphabeticText(250);
        SetCurrentUserMailInfo(GivenName, '');

        // [When] Account is registered with blank email
        SetCurrentUserAccount(0, Enum::"SMTP Authentication Types"::Anonymous);

        Assert.IsTrue(SMTPConnector.RegisterAccount(TempEmailAccount), 'Failed to register account.');
        AccountId := TempEmailAccount."Account Id";
        AccountName := SMTPAccountMock.Name();

        // [When] Email Message created and sent
        // [Then] Sending fails and error with User has no contact email
        EmailMessage.Create(Any.Email(), Any.AlphabeticText(10), Any.AlphabeticText(10));
        assertError SMTPConnector.Send(EmailMessage, AccountId);
        Assert.ExpectedError(UserHasNoContactEmailErr);
    end;

    [Test]
    [Scope('OnPrem')]
    [HandlerFunctions('SMTPAccountRegisterPageHandler,SMTPAccountShowPageHandler')]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure TestShowAccountInformation()
    var
        TempEmailAccount: Record "Email Account";
        SMTPConnector: Codeunit "SMTP Connector Impl.";
    begin
        // [Scenario] Account Information is displayed in the "SMTP Account" page.

        // [Given] An SMTP account
        Initialize();
        SetBasicAccount(1);
        SMTPConnector.RegisterAccount(TempEmailAccount);

        // [When] The ShowAccountInformation method is invoked
        SMTPConnector.ShowAccountInformation(TempEmailAccount."Account Id");

        // [Then] The account page opens and displays the information
        // Verify in SMTPAccountModalPageHandler
    end;

    local procedure Initialize()
    var
        SMTPAccount: Record "SMTP Account";
    begin
        SMTPAccount.DeleteAll();
    end;

    local procedure SetBasicAccount(Index: Integer)
    begin
        SMTPAccountMock.Name(CopyStr(Any.AlphanumericText(250), 1, 250));
        SMTPAccountMock.Server('smtp.office365.com');
        SMTPAccountMock.ServerPort(587);
        SMTPAccountMock.Authentication("SMTP Authentication Types"::Basic);
        SMTPAccountMock.EmailAddress('test' + Format(Index) + '@mail.com');
        SMTPAccountMock.UserID('test' + Format(Index) + '@mail.com');
        SMTPAccountMock.Password('testpassword');
        SMTPAccountMock.SecureConnection(true);
        SMTPAccountMock.SenderType(Enum::"SMTP Connector Sender Type"::"Specific User");
    end;

    local procedure SetCurrentUserAccount(Index: Integer)
    begin
        SetCurrentUserAccount(Index, Enum::"SMTP Authentication Types"::Basic);
    end;

    local procedure SetCurrentUserAccount(Index: Integer; AuthenticationType: Enum "SMTP Authentication Types")
    begin
        SMTPAccountMock.Name(CopyStr(Any.AlphanumericText(250), 1, 250));
        SMTPAccountMock.Server('smtp.office365.com');
        SMTPAccountMock.ServerPort(587);
        SMTPAccountMock.Authentication(AuthenticationType);
        SMTPAccountMock.UserID('test' + Format(Index) + '@mail.com');
        SMTPAccountMock.Password('testpassword');
        SMTPAccountMock.SenderType(Enum::"SMTP Connector Sender Type"::"Current User");
        SMTPAccountMock.SecureConnection(true);
    end;

    local procedure SetCurrentUserMailInfo(Name: Text; Email: Text)
    var
        User: Record User;
    begin
        // User should exist, otherwise create locally
        // Test is in bucket that creates users
        User.Get(UserSecurityId());
        User."Contact Email" := CopyStr(Email, 1, MaxStrLen(User."Contact Email"));
        User."Full Name" := CopyStr(Name, 1, MaxStrLen(User."Full Name"));
        User.Modify();
    end;

    [ModalPageHandler]
    procedure SMTPAccountRegisterPageHandler(var SMTPAccountWizard: TestPage "SMTP Account Wizard")
    begin
        // Setup SMTP account

        SMTPAccountWizard.NameField.SetValue(SMTPAccountMock.Name());
        SMTPAccountWizard.ServerUrl.SetValue(SMTPAccountMock.Server());
        SMTPAccountWizard.ServerPort.SetValue(SMTPAccountMock.ServerPort());
        SMTPAccountWizard.Authentication.SetValue(SMTPAccountMock.Authentication());
        SMTPAccountWizard.SenderTypeField.SetValue(SMTPAccountMock.SenderType());
        if (SMTPAccountMock.SenderType() = Enum::"SMTP Connector Sender Type"::"Specific User") then
            SMTPAccountWizard.EmailAddress.SetValue(SMTPAccountMock.UserID());
        SMTPAccountWizard.UserName.SetValue(SMTPAccountMock.UserID());
        SMTPAccountWizard.Password.SetValue(SMTPAccountMock.Password());
        SMTPAccountWizard.SecureConnection.SetValue(SMTPAccountMock.SecureConnection());

        // Need to clike two Next to complete the wizard
        SMTPAccountWizard.Next.Invoke();
        SMTPAccountWizard.Next.Invoke();
    end;

    [Test]
    [Scope('OnPrem')]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure OAuth2WithStalePasswordKeyFailsGetPassword()
    var
        Account: Record "SMTP Account";
    begin
        // [Scenario] IcM: Customer switched a Basic SMTP account to OAuth 2.0.
        // Send fails with "Unable to get SMTP Account password" because the stale
        // Password Key still references a missing IsolatedStorage entry.
        // The fix in Send uses EmptyPassword for non-Basic/NTLM auth types
        // instead of calling GetPassword, preventing the error.
        Initialize();

        // [Given] An OAuth 2.0 account with a stale Password Key — simulates a Basic account that was switched to OAuth 2.0 without proper cleanup, and the IsolatedStorage entry was lost (e.g. environment refresh).
        Account.Init();
        Account.Id := CreateGuid();
        Account.Name := 'Stale OAuth2 Account';
        Account.Server := 'smtp.office365.com';
        Account."Server Port" := 587;
        Account."Authentication Type" := Account."Authentication Type"::"OAuth 2.0";
        Account."User Name" := 'test@mail.com';
        Account."Email Address" := 'test@mail.com';
        Account."Secure Connection" := true;
        Account."Sender Type" := Account."Sender Type"::"Specific User";
        Account."Password Key" := CreateGuid(); // Stale key with no IsolatedStorage entry
        Account.Insert();

        // [Then] GetPassword fails with the exact IcM error because IsolatedStorage has no entry for the stale Password Key.
        Assert.IsFalse(IsNullGuid(Account."Password Key"),
            'Stale Password Key should be present.');
        asserterror Account.GetPassword(Account."Password Key");
        Assert.ExpectedError('Unable to get SMTP Account password');
    end;

    [Test]
    [Scope('OnPrem')]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure CreateAccountWithOAuth2DoesNotSetPassword()
    var
        SMTPAccountToCreate: Record "SMTP Account";
        NewAccount: Record "SMTP Account";
        EmailAccount: Record "Email Account";
        SMTPConnector: Codeunit "SMTP Connector Impl.";
    begin
        // [Scenario] Creating an account via CreateAccount with OAuth 2.0 should not
        // call SetPassword, so Password Key remains empty (null GUID).
        Initialize();

        // [Given] Account data with OAuth 2.0 authentication type.
        SMTPAccountToCreate.Init();
        SMTPAccountToCreate.Name := 'OAuth2 Account';
        SMTPAccountToCreate.Server := 'smtp.office365.com';
        SMTPAccountToCreate."Server Port" := 587;
        SMTPAccountToCreate."Authentication Type" := SMTPAccountToCreate."Authentication Type"::"OAuth 2.0";
        SMTPAccountToCreate."User Name" := 'test@mail.com';
        SMTPAccountToCreate."Email Address" := 'test@mail.com';
        SMTPAccountToCreate."Secure Connection" := true;
        SMTPAccountToCreate."Sender Type" := SMTPAccountToCreate."Sender Type"::"Specific User";

        // [When] CreateAccount is called with OAuth 2.0 auth type.
        SMTPConnector.CreateAccount(SMTPAccountToCreate, '', EmailAccount);

        // [Then] Password Key should not be set because SetPassword was not called.
        NewAccount.Get(EmailAccount."Account Id");
        Assert.IsTrue(IsNullGuid(NewAccount."Password Key"),
            'OAuth 2.0 account should not have Password Key set via CreateAccount.');
    end;

    [Test]
    [Scope('OnPrem')]
    [HandlerFunctions('SMTPAccountRegisterPageHandler,AuthMessageHandler')]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure SwitchBasicToOAuth2ViaPageClearsPassword()
    var
        EmailAccount: Record "Email Account";
        SMTPAccount: Record "SMTP Account";
        SMTPConnector: Codeunit "SMTP Connector Impl.";
        SMTPAccountPage: TestPage "SMTP Account";
        OriginalPasswordKey: Guid;
    begin
        // [Scenario] User switches a Basic SMTP account to OAuth 2.0 via the SMTP Account page.
        // The page's Authentication OnValidate should clear the Password Key and
        // remove the IsolatedStorage entry.
        Initialize();

        // [Given] A Basic SMTP account registered through the wizard.
        SetBasicAccount(1);
        SMTPConnector.RegisterAccount(EmailAccount);
        SMTPAccount.Get(EmailAccount."Account Id");
        OriginalPasswordKey := SMTPAccount."Password Key";
        Assert.IsFalse(IsNullGuid(OriginalPasswordKey), 'Basic account should have Password Key set.');

        // [When] User opens the SMTP Account page and switches Authentication to OAuth 2.0.
        SMTPAccountPage.OpenEdit();
        SMTPAccountPage.GoToRecord(SMTPAccount);
        SMTPAccountPage.Authentication.SetValue("SMTP Authentication Types"::"OAuth 2.0");
        SMTPAccountPage.Close();

        // [Then] Password Key is cleared after switching to OAuth 2.0 via page.
        SMTPAccount.Get(EmailAccount."Account Id");
        Assert.IsTrue(IsNullGuid(SMTPAccount."Password Key"),
            'Password Key should be cleared after switching to OAuth 2.0 via page.');
    end;

    [MessageHandler]
    procedure AuthMessageHandler(Message: Text[1024])
    begin
        // Handle the message shown when switching to OAuth 2.0
    end;

    [PageHandler]
    procedure SMTPAccountShowPageHandler(var SMTPAccount: TestPage "SMTP Account")
    begin
        // Verify the SMTP account
        Assert.AreEqual(SMTPAccountMock.Name(), SMTPAccount.NameField.Value(), 'A different name was expected.');
        Assert.AreEqual(SMTPAccountMock.UserID(), SMTPAccount.UserName.Value(), 'A different email address was expected.');
        Assert.AreEqual(SMTPAccountMock.Server(), SMTPAccount.ServerUrl.Value(), 'A different server url was expected.');
        Assert.AreEqual(SMTPAccountMock.ServerPort(), SMTPAccount.ServerPort.AsInteger(), 'A different server port was expected.');
        Assert.AreEqual(Format(SMTPAccountMock.Authentication()), SMTPAccount.Authentication.Value(), 'A different authentication was expected.');
        Assert.AreEqual(SMTPAccountMock.SecureConnection(), SMTPAccount.SecureConnection.AsBoolean(), 'A different secure connection was expected.');
        Assert.AreEqual(Format(SMTPAccountMock.SenderType()), SMTPAccount.SenderTypeField.Value(), 'A different sender type was expected.');
    end;

    [Test]
    [Scope('OnPrem')]
    procedure AddSingleAttachmentSucceeds()
    var
        SMTPMessage: Codeunit "SMTP Message";
        TempBlob: Codeunit "Temp Blob";
        OutStr: OutStream;
        InStr: InStream;
    begin
        // [Scenario] Adding a single attachment to an SMTP message should succeed
        // [Given] A valid InStream with content
        TempBlob.CreateOutStream(OutStr);
        OutStr.WriteText('Test attachment content');
        TempBlob.CreateInStream(InStr);

        // [When] AddAttachment is called
        // [Then] It returns true
        Assert.IsTrue(SMTPMessage.AddAttachment(InStr, 'test.pdf'), 'AddAttachment should succeed for a valid InStream.');
    end;

    [Test]
    [Scope('OnPrem')]
    procedure AddMultipleAttachmentsSucceeds()
    var
        SMTPMessage: Codeunit "SMTP Message";
        TempBlob: Codeunit "Temp Blob";
        OutStr: OutStream;
        InStr: InStream;
        i: Integer;
    begin
        // [Scenario] Adding multiple attachments should all succeed
        for i := 1 to 3 do begin
            Clear(TempBlob);
            TempBlob.CreateOutStream(OutStr);
            OutStr.WriteText('Attachment content #' + Format(i));
            TempBlob.CreateInStream(InStr);

            Assert.IsTrue(
                SMTPMessage.AddAttachment(InStr, 'file' + Format(i) + '.txt'),
                StrSubstNo('AddAttachment should succeed for attachment %1.', i));
        end;
    end;

    [Test]
    [Scope('OnPrem')]
    procedure AddAttachmentWithMinimalContent()
    var
        SMTPMessage: Codeunit "SMTP Message";
        TempBlob: Codeunit "Temp Blob";
        OutStr: OutStream;
        InStr: InStream;
    begin
        // [Scenario] Adding an attachment with minimal (1 byte) content should succeed
        TempBlob.CreateOutStream(OutStr);
        OutStr.WriteText('x');
        TempBlob.CreateInStream(InStr);

        Assert.IsTrue(SMTPMessage.AddAttachment(InStr, 'minimal.txt'), 'AddAttachment should succeed for minimal content.');
    end;

    [Test]
    [Scope('OnPrem')]
    procedure AddAttachmentWithLargeContent()
    var
        SMTPMessage: Codeunit "SMTP Message";
        TempBlob: Codeunit "Temp Blob";
        OutStr: OutStream;
        InStr: InStream;
        i: Integer;
    begin
        // [Scenario] Adding a large attachment should succeed
        TempBlob.CreateOutStream(OutStr);
        for i := 1 to 1024 do
            OutStr.WriteText('ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/abcdefghijklmnopqrstuv');
        TempBlob.CreateInStream(InStr);

        Assert.IsTrue(SMTPMessage.AddAttachment(InStr, 'large-file.bin'), 'AddAttachment should succeed for large content.');
    end;

    [Test]
    [Scope('OnPrem')]
    procedure AddAttachmentAfterSettingBody()
    var
        SMTPMessage: Codeunit "SMTP Message";
        TempBlob: Codeunit "Temp Blob";
        OutStr: OutStream;
        InStr: InStream;
    begin
        // [Scenario] Adding attachment after setting email body should succeed
        SMTPMessage.SetBody('<html><body><p>Hello</p></body></html>', true);

        TempBlob.CreateOutStream(OutStr);
        OutStr.WriteText('Attachment after body');
        TempBlob.CreateInStream(InStr);

        Assert.IsTrue(SMTPMessage.AddAttachment(InStr, 'after-body.pdf'), 'AddAttachment should succeed after setting body.');
    end;

    [Test]
    [Scope('OnPrem')]
    procedure AddAttachmentVariousFileTypes()
    var
        SMTPMessage: Codeunit "SMTP Message";
        TempBlob: Codeunit "Temp Blob";
        OutStr: OutStream;
        InStr: InStream;
        FileNames: List of [Text];
        FileName: Text;
    begin
        // [Scenario] Adding attachments with various file extensions should succeed
        FileNames.Add('document.pdf');
        FileNames.Add('spreadsheet.xlsx');
        FileNames.Add('image.png');
        FileNames.Add('archive.zip');
        FileNames.Add('textfile.txt');

        foreach FileName in FileNames do begin
            Clear(TempBlob);
            TempBlob.CreateOutStream(OutStr);
            OutStr.WriteText('Content for ' + FileName);
            TempBlob.CreateInStream(InStr);

            Assert.IsTrue(
                SMTPMessage.AddAttachment(InStr, FileName),
                StrSubstNo('AddAttachment should succeed for file type %1.', FileName));
        end;
    end;

    [Test]
    [Scope('OnPrem')]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure OnlyInlineAttachmentWithContentIdOfHtmlEmailIsLinkedResource()
    var
        SMTPConnector: Codeunit "SMTP Connector Impl.";
        EmailMessage: Codeunit "Email Message";
    begin
        // [Scenario] Only an inline attachment with a content id of an HTML email is sent as a linked resource with its Content-ID
        // [Given] An HTML email with an inline attachment with a content id, an inline attachment without one and a regular attachment with one
        EmailMessage.Create('recipient@contoso.com', 'Subject', '<img src="cid:test-1">', true);
        AddAttachment(EmailMessage, 'inline.png', true, 'test-1');
        AddAttachment(EmailMessage, 'inline-no-id.png', true, '');
        AddAttachment(EmailMessage, 'regular.png', false, 'test-2');

        // [When] The connector decides for each attachment whether it is a linked resource
        // [Then] Only the inline attachment with a content id is a linked resource
        Assert.IsTrue(EmailMessage.Attachments_First(), 'The email should have attachments.');
        repeat
            Assert.AreEqual(
                EmailMessage.Attachments_GetName() = 'inline.png',
                SMTPConnector.IsLinkedResource(EmailMessage),
                StrSubstNo(WrongAttachmentHandlingErr, EmailMessage.Attachments_GetName()));
        until EmailMessage.Attachments_Next() = 0;
    end;

    [Test]
    [Scope('OnPrem')]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure InlineAttachmentOfPlainTextEmailIsRegularAttachment()
    var
        SMTPConnector: Codeunit "SMTP Connector Impl.";
        EmailMessage: Codeunit "Email Message";
    begin
        // [Scenario] A plain text email is unchanged: an inline attachment with a content id is sent as a regular attachment
        // [Given] A plain text email with an inline attachment with a content id
        EmailMessage.Create('recipient@contoso.com', 'Subject', 'Plain text body', false);
        AddAttachment(EmailMessage, 'inline.png', true, 'test-1');

        // [When] The connector decides whether the attachment is a linked resource
        // [Then] The attachment is not a linked resource
        Assert.IsTrue(EmailMessage.Attachments_First(), 'The email should have an attachment.');
        Assert.IsFalse(SMTPConnector.IsLinkedResource(EmailMessage), 'An attachment of a plain text email should not be a linked resource.');
    end;

    local procedure AddAttachment(var EmailMessage: Codeunit "Email Message"; AttachmentName: Text[250]; IsInline: Boolean; ContentId: Text[40])
    var
        TempBlob: Codeunit "Temp Blob";
        OutStr: OutStream;
        InStr: InStream;
    begin
        TempBlob.CreateOutStream(OutStr);
        OutStr.WriteText('Attachment content');
        TempBlob.CreateInStream(InStr);
        EmailMessage.AddAttachment(AttachmentName, 'image/png', IsInline, ContentId, InStr);
    end;

    var
        Any: Codeunit Any;
        Assert: Codeunit "Library Assert";
        SMTPAccountMock: Codeunit "SMTP Account Mock";
        WrongAttachmentHandlingErr: Label 'Wrong handling of attachment %1.', Comment = '%1 = attachment name', Locked = true;
}
