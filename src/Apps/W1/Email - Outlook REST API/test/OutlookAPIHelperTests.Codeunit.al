// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

codeunit 139752 "Outlook API Helper Tests"
{
    Subtype = Test;
    TestHttpRequestPolicy = BlockOutboundRequests;
    Permissions = tabledata "Email - Outlook Account" = rimd,
                    tabledata "Email Inbox" = rimd,
                    tabledata "Email - Outlook API Setup" = rimd;

    var
        LibraryAssert: Codeunit "Library Assert";
        SendEmailExternalUserErr: Label 'Could not send the email, because the user is delegated or external.';
        AttachmentsExpanded: Boolean;
        RecipientMessages: JsonArray;
        GraphBody: Text;
        GraphStatus: Integer;
        PatchStatus: Integer;
        GetCount: Integer;
        PatchCount: Integer;
        LastGetPath: Text;
        LastPatchPath: Text;
        LastQuery: Dictionary of [Text, Text];
        CategoryTok: Label 'Processed by Payables Agent', Locked = true;

    [Test]
    procedure DefaultRedirectUrlIsAllowed()
    var
        EmailOAuthClient: Codeunit "Email - OAuth Client";
        OAuth2: Codeunit OAuth2;
        DefaultRedirectUrl: Text;
    begin
        // [FEATURE] [AI test 0.4]
        OAuth2.GetDefaultRedirectUrl(DefaultRedirectUrl);

        EmailOAuthClient.ValidateRedirectUrl(DefaultRedirectUrl);
    end;

    [Test]
    procedure NonDefaultRedirectUrlIsBlocked()
    var
        EmailOAuthClient: Codeunit "Email - OAuth Client";
    begin
        // [FEATURE] [AI test 0.4]
        asserterror EmailOAuthClient.ValidateRedirectUrl('https://contoso.example/oauth/callback');

        LibraryAssert.ExpectedError('The redirect URL must be');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure RestoreDefaultRedirectUrlResetsSetupToDefault()
    var
        Setup: Record "Email - Outlook API Setup";
        EmailOAuthClient: Codeunit "Email - OAuth Client";
        OAuth2: Codeunit OAuth2;
        RedirectUrlErrorInfo: ErrorInfo;
        DefaultRedirectUrl: Text;
    begin
        // [FEATURE] [AI test 0.4]
        // [GIVEN] A setup record holding a non-default redirect URL
        if not Setup.Get() then
            Setup.Insert();
        Setup.RedirectURL := 'https://contoso.example/oauth/callback';
        Setup.Modify();

        // [WHEN] The Restore default redirect URL recovery action runs
        EmailOAuthClient.RestoreDefaultRedirectUrl(RedirectUrlErrorInfo);

        // [THEN] The stored redirect URL is reset to the environment default
        OAuth2.GetDefaultRedirectUrl(DefaultRedirectUrl);
        Setup.Get();
        LibraryAssert.AreEqual(CopyStr(DefaultRedirectUrl, 1, MaxStrLen(Setup.RedirectURL)), Setup.RedirectURL, 'Redirect URL should be reset to the environment default.');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure TestSendMailDelegatedAdmin()
    var
        PlanIds: Codeunit "Plan Ids";
        AzureADPlanTestLibrary: Codeunit "Azure AD Plan Test Library";
        AzureADUserTestLibrary: Codeunit "Azure AD User Test Library";
        OutlookAPIClient: Codeunit "Email - Outlook API Client";
        EmailMessage: Codeunit "Email Message";
        AccessToken: SecretText;
    begin
        // [SCENARIO] External user (Delegated Admin) are prevented from sending emails
        // [GIVEN] The user is a delegated admin
        BindSubscription(AzureADUserTestLibrary);
        AzureADUserTestLibrary.SetIsUserDelegatedAdmin(true);
        AzureADPlanTestLibrary.AssignUserToPlan(UserSecurityId(), PlanIds.GetDelegatedAdminPlanId());

        // [WHEN] The user attempts to send an email
        asserterror OutlookAPIClient.SendEmail(AccessToken, GetEmailJson(EmailMessage));

        // [THEN] The email is blocked and an error is shown
        LibraryAssert.ExpectedError(SendEmailExternalUserErr);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure TestSendMailDelegatedHelpdesk()
    var
        PlanIds: Codeunit "Plan Ids";
        AzureADPlanTestLibrary: Codeunit "Azure AD Plan Test Library";
        AzureADUserTestLibrary: Codeunit "Azure AD User Test Library";
        OutlookAPIClient: Codeunit "Email - Outlook API Client";
        EmailMessage: Codeunit "Email Message";
        AccessToken: SecretText;
    begin
        // [SCENARIO] External user (Delegated Helpdesk) is prevented from sending emails
        // [GIVEN] The user is a delegated helpdesk
        BindSubscription(AzureADUserTestLibrary);
        AzureADUserTestLibrary.SetIsUserDelegatedHelpdesk(true);
        AzureADPlanTestLibrary.AssignUserToPlan(UserSecurityId(), PlanIds.GetHelpDeskPlanId());

        // [WHEN] The user attempts to send an email
        asserterror OutlookAPIClient.SendEmail(AccessToken, GetEmailJson(EmailMessage));

        // [THEN] The email is blocked and an error is shown
        LibraryAssert.ExpectedError(SendEmailExternalUserErr);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure TestSendMailExternalAccountant()
    var
        AzureADPlanTestLibrary: Codeunit "Azure AD Plan Test Library";
        OutlookAPIClient: Codeunit "Email - Outlook API Client";
        EmailMessage: Codeunit "Email Message";
        AzureADPlan: Codeunit "Azure AD Plan";
        PlanIds: Codeunit "Plan Ids";
        AccessToken: SecretText;
    begin
        // [SCENARIO] External user (External Accountant) is prevented from sending emails
        DeleteAllFromTablePlanAndUserPlan();

        // [GIVEN] The user only has an External Accountant license assigned
        AzureADPlanTestLibrary.AssignUserToPlan(UserSecurityId(), PlanIds.GetExternalAccountantPlanId());
        LibraryAssert.IsTrue(AzureADPlan.IsPlanAssignedToUser(PlanIds.GetExternalAccountantPlanId()), 'User has no assigned external accountant plan.');

        // [WHEN] The user attempts to send an email
        asserterror OutlookAPIClient.SendEmail(AccessToken, GetEmailJson(EmailMessage));

        // [THEN] The email is blocked and an error is shown
        LibraryAssert.ExpectedError(SendEmailExternalUserErr);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    [HandlerFunctions('GraphRetrieveEmailsHandler')]
    procedure TestRetrieveEmailWithInlineAttachment()
    var
        OutlookAccount: Record "Email - Outlook Account";
        EmailInbox: Record "Email Inbox";
        TempFilters: Record "Email Retrieval Filters" temporary;
        SkipTokenRequest: Codeunit "Skip Outlook API Token Request";
        EmailMessage: Codeunit "Email Message";
        EmailOutlookAPIHelper: Codeunit "Email - Outlook API Helper";
        InStream: InStream;
        AttachmentContent: Text;
    begin
        // [SCENARIO] When retrieving emails with inline attachments, isInline and contentId are correctly parsed

        // [GIVEN] An Outlook account exists
        OutlookAccount.Init();
        OutlookAccount.Id := CreateGuid();
        OutlookAccount."Email Address" := 'testuser@test.com';
        OutlookAccount.Name := 'Test User';
        OutlookAccount."Outlook API Email Connector" := Enum::"Email Connector"::"Test Outlook REST API";
        OutlookAccount.Insert();

        // [GIVEN] OAuth token request is skipped
        BindSubscription(SkipTokenRequest);
        SkipTokenRequest.SetSkipTokenRequest(true);

        // [GIVEN] Filters are set to load attachments
        TempFilters.Init();
        TempFilters."Load Attachments" := true;
        TempFilters."Max No. of Emails" := 10;
        TempFilters."Body Type" := TempFilters."Body Type"::HTML;

        // [WHEN] Emails are retrieved (HTTP calls intercepted by GraphRetrieveEmailsHandler)
        EmailInbox.Init();
        EmailOutlookAPIHelper.RetrieveEmails(OutlookAccount.Id, EmailInbox, TempFilters);

        // [THEN] An email inbox record was created
        EmailInbox.MarkedOnly(true);
        LibraryAssert.IsTrue(EmailInbox.FindFirst(), 'Expected an email inbox record to be created');
        LibraryAssert.AreEqual('Test Inline Attachment', EmailInbox.Description, 'Unexpected email subject');

        // [THEN] The email message has attachments with correct inline properties
        EmailMessage.Get(EmailInbox."Message Id");

        // Verify first attachment (inline)
        LibraryAssert.IsTrue(EmailMessage.Attachments_First(), 'Expected at least one attachment');
        LibraryAssert.AreEqual('inline.txt', EmailMessage.Attachments_GetName(), 'Unexpected attachment name');
        LibraryAssert.AreEqual('text/plain', EmailMessage.Attachments_GetContentType(), 'Unexpected content type');
        LibraryAssert.IsTrue(EmailMessage.Attachments_IsInline(), 'First attachment should be inline');
        LibraryAssert.AreEqual('cid123', EmailMessage.Attachments_GetContentId(), 'Unexpected contentId for inline attachment');

        // Verify inline attachment content
        EmailMessage.Attachments_GetContent(InStream);
        InStream.ReadText(AttachmentContent);
        LibraryAssert.AreEqual('InlineContent', AttachmentContent, 'Unexpected inline attachment content');

        // Verify second attachment (regular)
        LibraryAssert.AreNotEqual(0, EmailMessage.Attachments_Next(), 'Expected a second attachment');
        LibraryAssert.AreEqual('doc.txt', EmailMessage.Attachments_GetName(), 'Unexpected attachment name');
        LibraryAssert.AreEqual('text/plain', EmailMessage.Attachments_GetContentType(), 'Unexpected content type');
        LibraryAssert.IsFalse(EmailMessage.Attachments_IsInline(), 'Second attachment should not be inline');
        LibraryAssert.AreEqual('', EmailMessage.Attachments_GetContentId(), 'Regular attachment should have empty contentId');

        // Verify regular attachment content
        EmailMessage.Attachments_GetContent(InStream);
        InStream.ReadText(AttachmentContent);
        LibraryAssert.AreEqual('RegularContent', AttachmentContent, 'Unexpected regular attachment content');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    [HandlerFunctions('GraphRetrieveEmailsInlineAttachmentsOnlyHandler')]
    procedure TestRetrieveEmailWithInlineAttachmentsWhenHasAttachmentsFalse()
    var
        OutlookAccount: Record "Email - Outlook Account";
        EmailInbox: Record "Email Inbox";
        TempFilters: Record "Email Retrieval Filters" temporary;
        SkipTokenRequest: Codeunit "Skip Outlook API Token Request";
        EmailMessage: Codeunit "Email Message";
        EmailOutlookAPIHelper: Codeunit "Email - Outlook API Helper";
        InStream: InStream;
        AttachmentContent: Text;
    begin
        // [SCENARIO] Microsoft Graph reports hasAttachments=false when an email has only inline
        // attachments. Those attachments must still be imported into the email message.

        // [GIVEN] An Outlook account exists
        OutlookAccount.Init();
        OutlookAccount.Id := CreateGuid();
        OutlookAccount."Email Address" := 'testuser@test.com';
        OutlookAccount.Name := 'Test User';
        OutlookAccount."Outlook API Email Connector" := Enum::"Email Connector"::"Test Outlook REST API";
        OutlookAccount.Insert();

        // [GIVEN] OAuth token request is skipped
        BindSubscription(SkipTokenRequest);
        SkipTokenRequest.SetSkipTokenRequest(true);

        // [GIVEN] Filters are set to load attachments
        TempFilters.Init();
        TempFilters."Load Attachments" := true;
        TempFilters."Max No. of Emails" := 10;
        TempFilters."Body Type" := TempFilters."Body Type"::HTML;

        // [WHEN] Emails are retrieved (response has hasAttachments=false but includes inline attachments)
        EmailInbox.Init();
        EmailOutlookAPIHelper.RetrieveEmails(OutlookAccount.Id, EmailInbox, TempFilters);

        // [THEN] An email inbox record was created
        EmailInbox.MarkedOnly(true);
        LibraryAssert.IsTrue(EmailInbox.FindFirst(), 'Expected an email inbox record to be created');
        LibraryAssert.AreEqual('Test Inline Only Attachments', EmailInbox.Description, 'Unexpected email subject');

        // [THEN] The inline attachment is imported despite hasAttachments=false
        EmailMessage.Get(EmailInbox."Message Id");
        LibraryAssert.IsTrue(EmailMessage.Attachments_First(), 'Expected the inline attachment to be imported');
        LibraryAssert.AreEqual('inline.txt', EmailMessage.Attachments_GetName(), 'Unexpected attachment name');
        LibraryAssert.AreEqual('text/plain', EmailMessage.Attachments_GetContentType(), 'Unexpected content type');
        LibraryAssert.IsTrue(EmailMessage.Attachments_IsInline(), 'Attachment should be inline');
        LibraryAssert.AreEqual('cid456', EmailMessage.Attachments_GetContentId(), 'Unexpected contentId for inline attachment');

        EmailMessage.Attachments_GetContent(InStream);
        InStream.ReadText(AttachmentContent);
        LibraryAssert.AreEqual('InlineContent', AttachmentContent, 'Unexpected inline attachment content');

        LibraryAssert.AreEqual(0, EmailMessage.Attachments_Next(), 'Only the inline attachment should have been imported');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    [HandlerFunctions('GraphRetrieveEmailsInlineAttachmentsBackfillHandler')]
    procedure TestBackfillInlineAttachmentsOnPreviouslyRetrievedEmail()
    var
        OutlookAccount: Record "Email - Outlook Account";
        EmailInbox: Record "Email Inbox";
        TempFilters: Record "Email Retrieval Filters" temporary;
        SkipTokenRequest: Codeunit "Skip Outlook API Token Request";
        EmailMessage: Codeunit "Email Message";
        EmailOutlookAPIHelper: Codeunit "Email - Outlook API Helper";
        MessageId: Guid;
    begin
        // [SCENARIO] An email that was first retrieved without attachments gets its inline-only attachment
        // when it is retrieved again with Load Attachments enabled, and further retrievals do not duplicate it.

        // [GIVEN] An Outlook account exists
        OutlookAccount.Init();
        OutlookAccount.Id := CreateGuid();
        OutlookAccount."Email Address" := 'testuser@test.com';
        OutlookAccount.Name := 'Test User';
        OutlookAccount."Outlook API Email Connector" := Enum::"Email Connector"::"Test Outlook REST API";
        OutlookAccount.Insert();

        // [GIVEN] OAuth token request is skipped
        BindSubscription(SkipTokenRequest);
        SkipTokenRequest.SetSkipTokenRequest(true);

        // [GIVEN] The email was retrieved with Load Attachments = false (no attachments in the response)
        TempFilters.Init();
        TempFilters."Load Attachments" := false;
        TempFilters."Max No. of Emails" := 10;
        TempFilters."Body Type" := TempFilters."Body Type"::HTML;
        AttachmentsExpanded := false;
        EmailInbox.Init();
        EmailOutlookAPIHelper.RetrieveEmails(OutlookAccount.Id, EmailInbox, TempFilters);

        EmailInbox.MarkedOnly(true);
        LibraryAssert.IsTrue(EmailInbox.FindFirst(), 'Expected an email inbox record to be created');
        MessageId := EmailInbox."Message Id";
        EmailMessage.Get(MessageId);
        LibraryAssert.IsFalse(EmailMessage.Attachments_First(), 'No attachments are expected after the first retrieval');

        // [WHEN] The same email is retrieved again with Load Attachments = true (response has hasAttachments=false and inline attachments)
        TempFilters."Load Attachments" := true;
        AttachmentsExpanded := true;
        Clear(EmailInbox);
        EmailInbox.Init();
        EmailOutlookAPIHelper.RetrieveEmails(OutlookAccount.Id, EmailInbox, TempFilters);

        // [THEN] No second inbox entry is created and the inline attachment is added to the existing message
        EmailInbox.Reset();
        EmailInbox.SetRange("Account Id", OutlookAccount.Id);
        LibraryAssert.AreEqual(1, EmailInbox.Count(), 'The email should not have been retrieved twice');
        EmailMessage.Get(MessageId);
        LibraryAssert.IsTrue(EmailMessage.Attachments_First(), 'Expected the inline attachment to be loaded');
        LibraryAssert.AreEqual('inline.txt', EmailMessage.Attachments_GetName(), 'Unexpected attachment name');
        LibraryAssert.IsTrue(EmailMessage.Attachments_IsInline(), 'Attachment should be inline');
        LibraryAssert.AreEqual(0, EmailMessage.Attachments_Next(), 'Only one attachment is expected after the backfill');

        // [WHEN] The same email is retrieved a third time
        Clear(EmailInbox);
        EmailInbox.Init();
        EmailOutlookAPIHelper.RetrieveEmails(OutlookAccount.Id, EmailInbox, TempFilters);

        // [THEN] The attachment is not duplicated
        EmailMessage.Get(MessageId);
        LibraryAssert.IsTrue(EmailMessage.Attachments_First(), 'Expected the inline attachment to still be present');
        LibraryAssert.AreEqual(0, EmailMessage.Attachments_Next(), 'The attachment should not have been duplicated');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    [HandlerFunctions('GraphRetrieveEmailsNullContentIdHandler')]
    procedure TestRetrieveEmailWithNullContentId()
    var
        OutlookAccount: Record "Email - Outlook Account";
        EmailInbox: Record "Email Inbox";
        TempFilters: Record "Email Retrieval Filters" temporary;
        SkipTokenRequest: Codeunit "Skip Outlook API Token Request";
        EmailMessage: Codeunit "Email Message";
        EmailOutlookAPIHelper: Codeunit "Email - Outlook API Helper";
    begin
        // [SCENARIO] When Graph returns contentId as JSON null on a non-inline attachment, parsing must
        // not crash and ContentId must not leak from a previous attachment that had one.

        // [GIVEN] An Outlook account exists
        OutlookAccount.Init();
        OutlookAccount.Id := CreateGuid();
        OutlookAccount."Email Address" := 'testuser@test.com';
        OutlookAccount.Name := 'Test User';
        OutlookAccount."Outlook API Email Connector" := Enum::"Email Connector"::"Test Outlook REST API";
        OutlookAccount.Insert();

        // [GIVEN] OAuth token request is skipped
        BindSubscription(SkipTokenRequest);
        SkipTokenRequest.SetSkipTokenRequest(true);

        // [GIVEN] Filters are set to load attachments
        TempFilters.Init();
        TempFilters."Load Attachments" := true;
        TempFilters."Max No. of Emails" := 10;
        TempFilters."Body Type" := TempFilters."Body Type"::HTML;

        // [WHEN] Emails are retrieved (response has an inline attachment with contentId
        // followed by a non-inline attachment with contentId: null)
        EmailInbox.Init();
        EmailOutlookAPIHelper.RetrieveEmails(OutlookAccount.Id, EmailInbox, TempFilters);

        // [THEN] An email inbox record was created
        EmailInbox.MarkedOnly(true);
        LibraryAssert.IsTrue(EmailInbox.FindFirst(), 'Expected an email inbox record to be created');

        // [THEN] The inline attachment keeps its contentId
        EmailMessage.Get(EmailInbox."Message Id");
        LibraryAssert.IsTrue(EmailMessage.Attachments_First(), 'Expected at least one attachment');
        LibraryAssert.AreEqual('cid789', EmailMessage.Attachments_GetContentId(), 'Unexpected contentId for inline attachment');

        // [THEN] The next attachment with contentId: null comes through as empty,
        // not the previous attachment's value
        LibraryAssert.AreNotEqual(0, EmailMessage.Attachments_Next(), 'Expected a second attachment');
        LibraryAssert.AreEqual('doc.pdf', EmailMessage.Attachments_GetName(), 'Unexpected attachment name');
        LibraryAssert.AreEqual('', EmailMessage.Attachments_GetContentId(), 'Null contentId must parse as empty and not leak the previous value');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    [HandlerFunctions('GraphRetrieveEmailsNonFileAttachmentsHandler')]
    procedure TestRetrieveEmailWithNonFileAttachments()
    var
        OutlookAccount: Record "Email - Outlook Account";
        EmailInbox: Record "Email Inbox";
        TempFilters: Record "Email Retrieval Filters" temporary;
        SkipTokenRequest: Codeunit "Skip Outlook API Token Request";
        EmailMessage: Codeunit "Email Message";
        EmailOutlookAPIHelper: Codeunit "Email - Outlook API Helper";
        InStream: InStream;
        AttachmentContent: Text;
    begin
        // [SCENARIO] An email whose attachments include item/reference attachments (which Microsoft Graph
        // returns without a 'contentBytes' property, e.g. bounce/NDR notifications) must not abort the batch.
        // Only file attachments must be imported; the others are skipped gracefully.

        // [GIVEN] An Outlook account exists
        OutlookAccount.Init();
        OutlookAccount.Id := CreateGuid();
        OutlookAccount."Email Address" := 'testuser@test.com';
        OutlookAccount.Name := 'Test User';
        OutlookAccount."Outlook API Email Connector" := Enum::"Email Connector"::"Test Outlook REST API";
        OutlookAccount.Insert();

        // [GIVEN] OAuth token request is skipped
        BindSubscription(SkipTokenRequest);
        SkipTokenRequest.SetSkipTokenRequest(true);

        // [GIVEN] Filters are set to load attachments
        TempFilters.Init();
        TempFilters."Load Attachments" := true;
        TempFilters."Max No. of Emails" := 10;
        TempFilters."Body Type" := TempFilters."Body Type"::HTML;

        // [WHEN] Emails are retrieved (response has an item attachment and a reference attachment
        // without contentBytes, followed by a regular file attachment)
        EmailInbox.Init();
        EmailOutlookAPIHelper.RetrieveEmails(OutlookAccount.Id, EmailInbox, TempFilters);

        // [THEN] The email is imported instead of the whole batch failing with a missing 'contentBytes' error
        EmailInbox.MarkedOnly(true);
        LibraryAssert.IsTrue(EmailInbox.FindFirst(), 'Expected an email inbox record to be created');
        LibraryAssert.AreEqual('Test Bounce With Item Attachment', EmailInbox.Description, 'Unexpected email subject');

        // [THEN] Only the file attachment is present; the item and reference attachments were skipped
        EmailMessage.Get(EmailInbox."Message Id");
        LibraryAssert.IsTrue(EmailMessage.Attachments_First(), 'Expected the file attachment to be imported');
        LibraryAssert.AreEqual('report.txt', EmailMessage.Attachments_GetName(), 'Unexpected attachment name');
        LibraryAssert.AreEqual('text/plain', EmailMessage.Attachments_GetContentType(), 'Unexpected content type');

        EmailMessage.Attachments_GetContent(InStream);
        InStream.ReadText(AttachmentContent);
        LibraryAssert.AreEqual('RegularContent', AttachmentContent, 'Unexpected file attachment content');

        // [THEN] There are no further attachments (item and reference attachments were not imported)
        LibraryAssert.AreEqual(0, EmailMessage.Attachments_Next(), 'Only the file attachment should have been imported');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    [HandlerFunctions('GraphRetrieveEmailsWithHeadersHandler')]
    procedure TestRetrieveEmailPersistsInternetMessageHeaders()
    var
        OutlookAccount: Record "Email - Outlook Account";
        EmailInbox: Record "Email Inbox";
        TempFilters: Record "Email Retrieval Filters" temporary;
        SkipTokenRequest: Codeunit "Skip Outlook API Token Request";
        EmailMessage: Codeunit "Email Message";
        EmailOutlookAPIHelper: Codeunit "Email - Outlook API Helper";
        HeaderValue: Text;
        LineFeed: Text[1];
    begin
        LineFeed[1] := 10;
        // [SCENARIO] When Graph returns internetMessageHeaders, they are persisted on the
        // Email Message and readable case-insensitively. Repeated headers (e.g. Received) are
        // joined with a line feed.

        // [GIVEN] An Outlook account exists
        OutlookAccount.Init();
        OutlookAccount.Id := CreateGuid();
        OutlookAccount."Email Address" := 'testuser@test.com';
        OutlookAccount.Name := 'Test User';
        OutlookAccount."Outlook API Email Connector" := Enum::"Email Connector"::"Test Outlook REST API";
        OutlookAccount.Insert();

        // [GIVEN] OAuth token request is skipped
        BindSubscription(SkipTokenRequest);
        SkipTokenRequest.SetSkipTokenRequest(true);

        // [GIVEN] Retrieval filters opt in to loading headers
        TempFilters.Init();
        TempFilters."Load Headers" := true;
        TempFilters."Max No. of Emails" := 10;
        TempFilters."Body Type" := TempFilters."Body Type"::HTML;

        // [WHEN] Emails are retrieved (response carries internetMessageHeaders)
        EmailInbox.Init();
        EmailOutlookAPIHelper.RetrieveEmails(OutlookAccount.Id, EmailInbox, TempFilters);

        // [THEN] An email inbox record was created
        EmailInbox.MarkedOnly(true);
        LibraryAssert.IsTrue(EmailInbox.FindFirst(), 'Expected an email inbox record to be created');

        // [THEN] Single-value headers round-trip case-insensitively
        EmailMessage.Get(EmailInbox."Message Id");
        LibraryAssert.IsTrue(EmailMessage.GetHeader('Authentication-Results', HeaderValue), 'Expected Authentication-Results header to be persisted');
        LibraryAssert.AreEqual('spf=pass smtp.mailfrom=test.com; dkim=pass; dmarc=pass action=none header.from=test.com; compauth=pass reason=100', HeaderValue, 'Unexpected Authentication-Results value');
        LibraryAssert.IsTrue(EmailMessage.GetHeader('X-MS-Exchange-Organization-AuthAs', HeaderValue), 'Expected AuthAs header to be persisted');
        LibraryAssert.AreEqual('Internal', HeaderValue, 'Unexpected AuthAs value');

        // [THEN] Repeated headers are joined with a line feed in document order
        LibraryAssert.IsTrue(EmailMessage.GetHeader('Received', HeaderValue), 'Expected Received header to be persisted');
        LibraryAssert.AreEqual('from MX1.test.com by EX1.test.com' + LineFeed + 'from sender.test.com by MX1.test.com', HeaderValue, 'Repeated Received headers should be joined with line feed');

        // [THEN] Headers that were not present return false
        LibraryAssert.IsFalse(EmailMessage.GetHeader('X-Not-Present', HeaderValue), 'Missing header should return false');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    [HandlerFunctions('GraphRetrieveEmailsWithHeadersHandler')]
    procedure TestRetrieveEmailDoesNotPersistHeadersWhenNotRequested()
    var
        OutlookAccount: Record "Email - Outlook Account";
        EmailInbox: Record "Email Inbox";
        TempFilters: Record "Email Retrieval Filters" temporary;
        SkipTokenRequest: Codeunit "Skip Outlook API Token Request";
        EmailMessage: Codeunit "Email Message";
        EmailOutlookAPIHelper: Codeunit "Email - Outlook API Helper";
        HeaderValue: Text;
    begin
        // [SCENARIO] When Load Headers is not set, internetMessageHeaders returned by Graph
        // must not be persisted on the Email Message.

        // [GIVEN] An Outlook account exists
        OutlookAccount.Init();
        OutlookAccount.Id := CreateGuid();
        OutlookAccount."Email Address" := 'testuser@test.com';
        OutlookAccount.Name := 'Test User';
        OutlookAccount."Outlook API Email Connector" := Enum::"Email Connector"::"Test Outlook REST API";
        OutlookAccount.Insert();

        // [GIVEN] OAuth token request is skipped
        BindSubscription(SkipTokenRequest);
        SkipTokenRequest.SetSkipTokenRequest(true);

        // [GIVEN] Retrieval filters with Load Headers left at its default (false)
        TempFilters.Init();
        TempFilters."Max No. of Emails" := 10;
        TempFilters."Body Type" := TempFilters."Body Type"::HTML;

        // [WHEN] Emails are retrieved (response still carries internetMessageHeaders)
        EmailInbox.Init();
        EmailOutlookAPIHelper.RetrieveEmails(OutlookAccount.Id, EmailInbox, TempFilters);

        // [THEN] An email inbox record was created
        EmailInbox.MarkedOnly(true);
        LibraryAssert.IsTrue(EmailInbox.FindFirst(), 'Expected an email inbox record to be created');

        // [THEN] Headers from the Graph response are not persisted on the Email Message
        EmailMessage.Get(EmailInbox."Message Id");
        LibraryAssert.IsFalse(EmailMessage.GetHeader('Authentication-Results', HeaderValue), 'Authentication-Results must not be persisted when Load Headers is false');
        LibraryAssert.IsFalse(EmailMessage.GetHeader('Received', HeaderValue), 'Received must not be persisted when Load Headers is false');
        LibraryAssert.IsFalse(EmailMessage.GetHeader('X-MS-Exchange-Organization-AuthAs', HeaderValue), 'AuthAs must not be persisted when Load Headers is false');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    [HandlerFunctions('GraphRetrieveEmailsUnsafeBodyHandler')]
    procedure TestRetrieveEmailSanitizesBodyByDefault()
    var
        OutlookAccount: Record "Email - Outlook Account";
        EmailInbox: Record "Email Inbox";
        TempFilters: Record "Email Retrieval Filters" temporary;
        SkipTokenRequest: Codeunit "Skip Outlook API Token Request";
        EmailMessage: Codeunit "Email Message";
        EmailOutlookAPIHelper: Codeunit "Email - Outlook API Helper";
        Body: Text;
    begin
        // [SCENARIO] By default, retrieved email bodies are sanitized, stripping unsafe HTML.

        // [GIVEN] An Outlook account exists
        OutlookAccount.Init();
        OutlookAccount.Id := CreateGuid();
        OutlookAccount."Email Address" := 'testuser@test.com';
        OutlookAccount.Name := 'Test User';
        OutlookAccount."Outlook API Email Connector" := Enum::"Email Connector"::"Test Outlook REST API";
        OutlookAccount.Insert();

        // [GIVEN] OAuth token request is skipped
        BindSubscription(SkipTokenRequest);
        SkipTokenRequest.SetSkipTokenRequest(true);

        // [GIVEN] Filters that do not opt out of sanitization (default)
        TempFilters.Init();
        TempFilters."Max No. of Emails" := 10;
        TempFilters."Body Type" := TempFilters."Body Type"::HTML;

        // [WHEN] Emails are retrieved (response body contains unsafe HTML)
        EmailInbox.Init();
        EmailOutlookAPIHelper.RetrieveEmails(OutlookAccount.Id, EmailInbox, TempFilters);

        // [THEN] An email inbox record was created
        EmailInbox.MarkedOnly(true);
        LibraryAssert.IsTrue(EmailInbox.FindFirst(), 'Expected an email inbox record to be created');

        // [THEN] The unsafe markup is stripped from the body, but safe content remains
        EmailMessage.Get(EmailInbox."Message Id");
        Body := EmailMessage.GetBody();
        LibraryAssert.IsTrue(Body.Contains('Safe Content'), 'Safe content should be preserved');
        LibraryAssert.IsFalse(Body.ToLower().Contains('<script'), 'Script element should be sanitized out by default');
        LibraryAssert.IsFalse(Body.ToLower().Contains('onerror'), 'Event handler attribute should be sanitized out by default');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    [HandlerFunctions('GraphRetrieveEmailsUnsafeBodyHandler')]
    procedure TestRetrieveEmailBypassSanitizationKeepsRawBody()
    var
        OutlookAccount: Record "Email - Outlook Account";
        EmailInbox: Record "Email Inbox";
        TempFilters: Record "Email Retrieval Filters" temporary;
        SkipTokenRequest: Codeunit "Skip Outlook API Token Request";
        EmailMessage: Codeunit "Email Message";
        EmailOutlookAPIHelper: Codeunit "Email - Outlook API Helper";
        Body: Text;
    begin
        // [SCENARIO] When a first-party caller opts out via SetBypassBodySanitization, the raw
        // email body (including unsafe HTML) is preserved unsanitized.

        // [GIVEN] An Outlook account exists
        OutlookAccount.Init();
        OutlookAccount.Id := CreateGuid();
        OutlookAccount."Email Address" := 'testuser@test.com';
        OutlookAccount.Name := 'Test User';
        OutlookAccount."Outlook API Email Connector" := Enum::"Email Connector"::"Test Outlook REST API";
        OutlookAccount.Insert();

        // [GIVEN] OAuth token request is skipped
        BindSubscription(SkipTokenRequest);
        SkipTokenRequest.SetSkipTokenRequest(true);

        // [GIVEN] Filters that opt out of body sanitization
        TempFilters.Init();
        TempFilters."Max No. of Emails" := 10;
        TempFilters."Body Type" := TempFilters."Body Type"::HTML;
        TempFilters.SetBypassBodySanitization(true);

        // [WHEN] Emails are retrieved (response body contains unsafe HTML)
        EmailInbox.Init();
        EmailOutlookAPIHelper.RetrieveEmails(OutlookAccount.Id, EmailInbox, TempFilters);

        // [THEN] An email inbox record was created
        EmailInbox.MarkedOnly(true);
        LibraryAssert.IsTrue(EmailInbox.FindFirst(), 'Expected an email inbox record to be created');

        // [THEN] The raw body is kept verbatim, including the unsafe markup
        EmailMessage.Get(EmailInbox."Message Id");
        Body := EmailMessage.GetBody();
        LibraryAssert.IsTrue(Body.Contains('Safe Content'), 'Safe content should be preserved');
        LibraryAssert.IsTrue(Body.ToLower().Contains('<script'), 'Script element should be preserved when sanitization is bypassed');
        LibraryAssert.IsTrue(Body.ToLower().Contains('onerror'), 'Event handler attribute should be preserved when sanitization is bypassed');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    [HandlerFunctions('GraphRetrieveRecipientEmailsHandler')]
    procedure TestRetrieveEmailPreservesToAndCc()
    var
        OutlookAccount: Record "Email - Outlook Account";
        SkipTokenRequest: Codeunit "Skip Outlook API Token Request";
        MessageObject: JsonObject;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 632233] Original multiple To and third-party Cc recipients survive retrieval and re-opening.
        Initialize();

        // [GIVEN] Account "A" and message "M" addressed to multiple To and Cc recipients.
        CreateRecipientAccount(OutlookAccount, SkipTokenRequest);
        MessageObject := CreateRecipientMessage('multiple-recipients');
        AddJsonRecipients(MessageObject, 'toRecipients', 'first@example.com;second@example.com');
        AddJsonRecipients(MessageObject, 'ccRecipients', 'third@example.com;fourth@example.com');
        RecipientMessages.Add(MessageObject);

        // [WHEN] "M" is retrieved through the public Outlook API helper.
        RetrieveRecipientEmails(OutlookAccount.Id);

        // [THEN] Re-opening the stored message returns both original recipient types.
        VerifyPersistedRecipients(OutlookAccount.Id, 'multiple-recipients', 2, 'first@example.com;second@example.com', 2, 'third@example.com;fourth@example.com');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    [HandlerFunctions('GraphRetrieveRecipientEmailsHandler')]
    procedure TestRetrieveEmailPreservesSenderAndMailboxRecipients()
    var
        OutlookAccount: Record "Email - Outlook Account";
        SkipTokenRequest: Codeunit "Skip Outlook API Token Request";
        MessageObject: JsonObject;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 632233] Incoming Cc retains the sender and receiving mailbox rather than applying reply exclusions.
        Initialize();

        // [GIVEN] Message "M" copies both its sender and account "A".
        CreateRecipientAccount(OutlookAccount, SkipTokenRequest);
        MessageObject := CreateRecipientMessage('sender-and-mailbox');
        AddJsonRecipients(MessageObject, 'toRecipients', OutlookAccount."Email Address");
        AddJsonRecipients(MessageObject, 'ccRecipients', 'sender@test.com;' + OutlookAccount."Email Address");
        RecipientMessages.Add(MessageObject);

        // [WHEN] "M" is retrieved.
        RetrieveRecipientEmails(OutlookAccount.Id);

        // [THEN] Incoming recipients are preserved without outgoing reply filtering.
        VerifyPersistedRecipients(OutlookAccount.Id, 'sender-and-mailbox', 1, OutlookAccount."Email Address", 2, 'sender@test.com;' + OutlookAccount."Email Address");
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    [HandlerFunctions('GraphRetrieveRecipientEmailsHandler')]
    procedure TestRetrieveEmailPreservesRecipientTypeOverlap()
    var
        OutlookAccount: Record "Email - Outlook Account";
        SkipTokenRequest: Codeunit "Skip Outlook API Token Request";
        MessageObject: JsonObject;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 632233] An address appearing in both To and Cc remains in both incoming recipient types.
        Initialize();

        // [GIVEN] Message "M" has the same address in To and Cc.
        CreateRecipientAccount(OutlookAccount, SkipTokenRequest);
        MessageObject := CreateRecipientMessage('overlapping-recipients');
        AddJsonRecipients(MessageObject, 'toRecipients', 'overlap@example.com');
        AddJsonRecipients(MessageObject, 'ccRecipients', 'overlap@example.com');
        RecipientMessages.Add(MessageObject);

        // [WHEN] "M" is retrieved.
        RetrieveRecipientEmails(OutlookAccount.Id);

        // [THEN] Deduplication does not remove original cross-type facts.
        VerifyPersistedRecipients(OutlookAccount.Id, 'overlapping-recipients', 1, 'overlap@example.com', 1, 'overlap@example.com');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    [HandlerFunctions('GraphRetrieveRecipientEmailsHandler')]
    procedure TestRetrieveEmailNormalizesRecipientsPerType()
    var
        OutlookAccount: Record "Email - Outlook Account";
        SkipTokenRequest: Codeunit "Skip Outlook API Token Request";
        MessageObject: JsonObject;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 632233] Standard recipient normalization trims whitespace and deduplicates case-insensitively per type.
        Initialize();

        // [GIVEN] Message "M" contains padded and differently cased duplicates in each type.
        CreateRecipientAccount(OutlookAccount, SkipTokenRequest);
        MessageObject := CreateRecipientMessage('normalized-recipients');
        AddJsonRecipients(MessageObject, 'toRecipients', '  Shared@Example.com  ;shared@example.com; ; other@example.com ');
        AddJsonRecipients(MessageObject, 'ccRecipients', ' Shared@Example.com ;SHARED@EXAMPLE.COM; Copy@Example.com ;copy@example.com; ');
        RecipientMessages.Add(MessageObject);

        // [WHEN] "M" is retrieved.
        RetrieveRecipientEmails(OutlookAccount.Id);

        // [THEN] Each type retains trimmed unique addresses, including their first occurrence's casing.
        VerifyPersistedRecipients(OutlookAccount.Id, 'normalized-recipients', 2, 'Shared@Example.com;other@example.com', 2, 'Shared@Example.com;Copy@Example.com');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    [HandlerFunctions('GraphRetrieveRecipientEmailsHandler')]
    procedure TestRetrieveEmailWithoutRecipientProperties()
    var
        OutlookAccount: Record "Email - Outlook Account";
        SkipTokenRequest: Codeunit "Skip Outlook API Token Request";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 632233] Missing To and Cc properties do not prevent importing a message.
        Initialize();

        // [GIVEN] Message "M" has no recipient properties.
        CreateRecipientAccount(OutlookAccount, SkipTokenRequest);
        RecipientMessages.Add(CreateRecipientMessage('absent-recipients'));

        // [WHEN] "M" is retrieved.
        RetrieveRecipientEmails(OutlookAccount.Id);

        // [THEN] The stored message has no recipients.
        VerifyPersistedRecipients(OutlookAccount.Id, 'absent-recipients', 0, '', 0, '');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    [HandlerFunctions('GraphRetrieveRecipientEmailsHandler')]
    procedure TestRetrieveEmailWithNullRecipientArrays()
    var
        OutlookAccount: Record "Email - Outlook Account";
        SkipTokenRequest: Codeunit "Skip Outlook API Token Request";
        MessageObject: JsonObject;
        NullRecipients: JsonValue;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 632233] Null To and Cc arrays do not prevent importing a message.
        Initialize();

        // [GIVEN] Message "M" has null recipient arrays.
        CreateRecipientAccount(OutlookAccount, SkipTokenRequest);
        MessageObject := CreateRecipientMessage('null-recipients');
        NullRecipients.SetValueToNull();
        MessageObject.Add('toRecipients', NullRecipients);
        MessageObject.Add('ccRecipients', NullRecipients);
        RecipientMessages.Add(MessageObject);

        // [WHEN] "M" is retrieved.
        RetrieveRecipientEmails(OutlookAccount.Id);

        // [THEN] The stored message has no recipients.
        VerifyPersistedRecipients(OutlookAccount.Id, 'null-recipients', 0, '', 0, '');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    [HandlerFunctions('GraphRetrieveRecipientEmailsHandler')]
    procedure TestRetrieveEmailWithEmptyRecipientArrays()
    var
        OutlookAccount: Record "Email - Outlook Account";
        SkipTokenRequest: Codeunit "Skip Outlook API Token Request";
        MessageObject: JsonObject;
        EmptyRecipients: JsonArray;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 632233] Empty To and Cc arrays do not prevent importing a message.
        Initialize();

        // [GIVEN] Message "M" has empty recipient arrays.
        CreateRecipientAccount(OutlookAccount, SkipTokenRequest);
        MessageObject := CreateRecipientMessage('empty-recipients');
        MessageObject.Add('toRecipients', EmptyRecipients);
        MessageObject.Add('ccRecipients', EmptyRecipients);
        RecipientMessages.Add(MessageObject);

        // [WHEN] "M" is retrieved.
        RetrieveRecipientEmails(OutlookAccount.Id);

        // [THEN] The stored message has no recipients.
        VerifyPersistedRecipients(OutlookAccount.Id, 'empty-recipients', 0, '', 0, '');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    [HandlerFunctions('GraphRetrieveRecipientEmailsHandler')]
    procedure TestRetrieveEmailRecipientsAreMessageIsolated()
    var
        OutlookAccount: Record "Email - Outlook Account";
        SkipTokenRequest: Codeunit "Skip Outlook API Token Request";
        FirstMessage: JsonObject;
        SecondMessage: JsonObject;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 632233] A batch never carries recipients from one message into another.
        Initialize();

        // [GIVEN] Messages "M1", "M2", and "M3" have distinct or absent recipients.
        CreateRecipientAccount(OutlookAccount, SkipTokenRequest);
        FirstMessage := CreateRecipientMessage('isolated-first');
        AddJsonRecipients(FirstMessage, 'toRecipients', 'first-to@example.com');
        AddJsonRecipients(FirstMessage, 'ccRecipients', 'first-cc@example.com');
        RecipientMessages.Add(FirstMessage);
        SecondMessage := CreateRecipientMessage('isolated-second');
        AddJsonRecipients(SecondMessage, 'toRecipients', 'second-to@example.com');
        AddJsonRecipients(SecondMessage, 'ccRecipients', 'second-cc@example.com');
        RecipientMessages.Add(SecondMessage);
        RecipientMessages.Add(CreateRecipientMessage('isolated-empty'));

        // [WHEN] All messages are retrieved in one call.
        RetrieveRecipientEmails(OutlookAccount.Id);

        // [THEN] Each re-opened message contains only its own original recipients.
        VerifyIsolatedMessageRecipients(OutlookAccount.Id);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    [HandlerFunctions('GraphRetrieveRecipientEmailsHandler')]
    procedure TestRepeatedRetrievalPreservesOriginalRecipients()
    var
        OutlookAccount: Record "Email - Outlook Account";
        SkipTokenRequest: Codeunit "Skip Outlook API Token Request";
        MessageObject: JsonObject;
        OriginalMessageId: Guid;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 632233] Repeated retrieval does not replace or rewrite recipients on an immutable inbox message.
        Initialize();

        // [GIVEN] Message "M" was retrieved with original To and Cc recipients.
        CreateRecipientAccount(OutlookAccount, SkipTokenRequest);
        MessageObject := CreateRecipientMessage('repeat-recipients');
        AddJsonRecipients(MessageObject, 'toRecipients', 'original-to@example.com');
        AddJsonRecipients(MessageObject, 'ccRecipients', 'original-cc@example.com');
        RecipientMessages.Add(MessageObject);
        RetrieveRecipientEmails(OutlookAccount.Id);
        OriginalMessageId := VerifyRecipientMessage(OutlookAccount.Id, 'repeat-recipients');

        // [GIVEN] Graph now returns different recipients for the same external message.
        Clear(RecipientMessages);
        MessageObject := CreateRecipientMessage('repeat-recipients');
        AddJsonRecipients(MessageObject, 'toRecipients', 'replacement-to@example.com');
        AddJsonRecipients(MessageObject, 'ccRecipients', 'replacement-cc@example.com');
        RecipientMessages.Add(MessageObject);

        // [WHEN] "M" is retrieved again.
        RetrieveRecipientEmails(OutlookAccount.Id);

        // [THEN] The same persisted message retains its original recipients without a duplicate inbox entry.
        VerifyRepeatedMessageRecipients(OutlookAccount.Id, OriginalMessageId);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    [HandlerFunctions('GraphRetrieveRecipientEmailsHandler')]
    procedure TestRetrieveEmailDoesNotImportBcc()
    var
        OutlookAccount: Record "Email - Outlook Account";
        SkipTokenRequest: Codeunit "Skip Outlook API Token Request";
        MessageObject: JsonObject;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 632233] Preserving To and Cc does not introduce incoming Bcc storage.
        Initialize();

        // [GIVEN] Message "M" includes To, Cc, and an unexpected Bcc array.
        CreateRecipientAccount(OutlookAccount, SkipTokenRequest);
        MessageObject := CreateRecipientMessage('unchanged-bcc');
        AddJsonRecipients(MessageObject, 'toRecipients', 'to@example.com');
        AddJsonRecipients(MessageObject, 'ccRecipients', 'cc@example.com');
        AddJsonRecipients(MessageObject, 'bccRecipients', 'hidden@example.com');
        RecipientMessages.Add(MessageObject);

        // [WHEN] "M" is retrieved.
        RetrieveRecipientEmails(OutlookAccount.Id);

        // [THEN] Only To and Cc are stored; Bcc remains empty.
        VerifyPersistedRecipients(OutlookAccount.Id, 'unchanged-bcc', 1, 'to@example.com', 1, 'cc@example.com');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    [HandlerFunctions('StrictGraphHandler')]
    procedure MissingEmailPermissionsBlockGraph()
    var
        Account: Record "Email - Outlook Account";
        TempFilters: Record "Email Retrieval Filters" temporary;
        SkipToken: Codeunit "Skip Outlook API Token Request";
        Helper: Codeunit "Email - Outlook API Helper";
        Email: Codeunit Email;
        PermissionsMock: Codeunit "Permissions Mock";
        Categories: List of [Text];
        StartedHere: Boolean;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 659512] ACK-11 Denied access stops the new operations and the standard Email path before HTTP.
        Initialize();

        // [GIVEN] Standard indirect Email permissions suffice before removing them.
        CreateRecipientAccount(Account, SkipToken);
        GraphBody := '{"id":"inbox-id"}';
        Categories.Add(CategoryTok);
        StartedHere := not PermissionsMock.IsStarted();
        if StartedHere then
            PermissionsMock.Start();
        PermissionsMock.Set('Email - Edit');
        PermissionsMock.Assign('Email ORA - Read');
        LibraryAssert.AreEqual('inbox-id', Helper.GetInboxFolderId(Account.Id), 'Allowed control');
        Clear(GetCount);
        PermissionsMock.SetExactPermissionSet('ALL OBJECTS');
        PermissionsMock.Assign('Email ORA - Read');

        // [WHEN] Neither the new operations nor standard tagging may access email.
        asserterror Helper.ApplyEmailCategoryStrict(Account.Id, 'message-id', Categories);
        VerifyPermissionError();
        asserterror Email.ApplyEmailCategory(Account.Id, Account."Outlook API Email Connector", 'message-id', Categories);
        VerifyPermissionError();
        asserterror Helper.GetInboxFolderId(Account.Id);
        VerifyPermissionError();
        asserterror Helper.HasMatchingEmails(Account.Id, TempFilters);
        VerifyPermissionError();
        asserterror Helper.ApplyEmailCategoryStrict(Account.Id, 'message-id', Categories);
        VerifyPermissionError();
        if StartedHere then
            PermissionsMock.Stop();

        // [THEN] No reads or writes reached Graph.
        LibraryAssert.AreEqual(0, GetCount, 'No unauthorized GET');
        LibraryAssert.AreEqual(0, PatchCount, 'No unauthorized PATCH');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    [HandlerFunctions('StrictGraphHandler')]
    procedure WellKnownInboxUsesId()
    var
        Account: Record "Email - Outlook Account";
        SkipToken: Codeunit "Skip Outlook API Token Request";
        Helper: Codeunit "Email - Outlook API Helper";
        FolderId: Text[2048];
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 659512] SRC-03 Resolve the well-known folder without guessing from the localized name.
        Initialize();

        // [GIVEN] A localized Inbox and an opaque ID.
        CreateRecipientAccount(Account, SkipToken);
        GraphBody := '{"displayName":"Posteingang","id":"AaB-C="}';

        // [WHEN] The mailbox is configured.
        FolderId := Helper.GetInboxFolderId(Account.Id);

        // [THEN] Only the ID was requested. A missing or invalid ID is an error.
        LibraryAssert.AreEqual('AaB-C=', FolderId, 'Preserve the Graph ID');
        LibraryAssert.IsTrue(LastGetPath.EndsWith('/users/recipient-mailbox@example.com/mailFolders/inbox'), 'Well-known folder');
        LibraryAssert.AreEqual('id', LastQuery.Get('$select'), 'Only the ID');
        VerifyInvalidInbox(Account, '{"displayName":"Inbox"}', 200);
        VerifyInvalidInbox(Account, '{"id":null}', 200);
        VerifyInvalidInbox(Account, '{"id":" "}', 200);
        VerifyInvalidInbox(Account, '{"id":17}', 200);
        VerifyInvalidInbox(Account, '{"id":"' + PadStr('', 2049, 'a') + '"}', 200);
        VerifyInvalidInbox(Account, '{"id":"not-a-success"}', 503);
        LibraryAssert.AreEqual(7, GetCount, 'One read per lookup');
        LibraryAssert.AreEqual(0, PatchCount, 'No updates');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    [HandlerFunctions('StrictGraphHandler')]
    procedure StrictFailureNeverPatches()
    var
        Account: Record "Email - Outlook Account";
        SkipToken: Codeunit "Skip Outlook API Token Request";
        Client: Codeunit "Email - Outlook API Client";
        Categories: List of [Text];
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 659512] ACK-08, ACK-11 Invalid category reads cannot overwrite the message's existing categories.
        Initialize();

        // [GIVEN] The legacy and strict operations share one client and the category GET fails.
        CreateRecipientAccount(Account, SkipToken);
        Categories.Add(CategoryTok);
        GraphStatus := 503;

        // [WHEN] Strict then legacy, followed by legacy then strict.
        VerifyCategoryCallOrders(Client, Account, Categories, '{}');
        LibraryAssert.AreEqual(2, PatchCount, 'Only legacy patched');

        // [THEN] The same protection applies to unreadable, malformed and incomplete responses.
        GraphStatus := 200;
        VerifyCategoryCallOrders(Client, Account, Categories, '');
        VerifyCategoryCallOrders(Client, Account, Categories, 'not JSON');
        VerifyCategoryCallOrders(Client, Account, Categories, '{}');
        VerifyCategoryCallOrders(Client, Account, Categories, '{"categories":null}');
        VerifyCategoryCallOrders(Client, Account, Categories, '{"categories":"Urgent"}');
        VerifyCategoryCallOrders(Client, Account, Categories, '{"categories":["Urgent",null]}');
        VerifyCategoryCallOrders(Client, Account, Categories, '{"categories":[{}]}');
        VerifyCategoryCallOrders(Client, Account, Categories, '{"categories":[7]}');
        VerifyCategoryCallOrders(Client, Account, Categories, '{"categories":[true]}');
        VerifyCategoryCallOrders(Client, Account, Categories, '{"categories":[" "]}');
        VerifyCategoryCallOrders(Client, Account, Categories, '{"categories":[],"error":{"message":"Unavailable"}}');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    [HandlerFunctions('StrictGraphHandler')]
    procedure StrictCategoriesPreserveExistingValues()
    var
        Account: Record "Email - Outlook Account";
        SkipToken: Codeunit "Skip Outlook API Token Request";
        Helper: Codeunit "Email - Outlook API Helper";
        Client: Codeunit "Email - Outlook API Client";
        Categories: List of [Text];
        Merged: JsonArray;
        Existing: JsonObject;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 659512] ACK-07, ACK-08 Keep existing categories and add each new category once.
        Initialize();

        // [GIVEN] Two unrelated categories and duplicate input.
        CreateRecipientAccount(Account, SkipToken);
        Categories.Add(CategoryTok);
        Categories.Add(CategoryTok);
        GraphBody := '{"categories":["Urgent","December closing"]}';
        Existing.ReadFrom(GraphBody);

        // [WHEN] The strict operation merges and sends the update.
        Merged := Client.MergeMessageCategories(Existing, Categories);
        Helper.ApplyEmailCategoryStrict(Account.Id, 'message-id', Categories);

        // [THEN] Verify the array passed to the PATCH writer and the HTTP transcript.
        LibraryAssert.AreEqual(3, Merged.Count(), 'Unique addition');
        LibraryAssert.AreEqual('Urgent', Merged.GetText(0), 'First category');
        LibraryAssert.AreEqual('December closing', Merged.GetText(1), 'Second category');
        LibraryAssert.AreEqual(CategoryTok, Merged.GetText(2), 'New category');
        LibraryAssert.AreEqual('categories', LastQuery.Get('$select'), 'Read only categories');
        LibraryAssert.IsTrue(LastGetPath.EndsWith('/messages/message-id'), 'Correct message');
        LibraryAssert.AreEqual(LastGetPath, LastPatchPath, 'Update the same message');
        LibraryAssert.AreEqual(1, PatchCount, 'One update');
        GraphBody := '{"categories":["Urgent","December closing","Processed by Payables Agent"]}';
        Helper.ApplyEmailCategoryStrict(Account.Id, 'message-id', Categories);
        LibraryAssert.AreEqual(1, PatchCount, 'No repeated update');
        GraphBody := '{"categories":[]}';
        Helper.ApplyEmailCategoryStrict(Account.Id, 'message-id', Categories);
        LibraryAssert.AreEqual(2, PatchCount, 'An empty array permits an update');
        PatchStatus := 503;
        asserterror Helper.ApplyEmailCategoryStrict(Account.Id, 'message-id', Categories);
        LibraryAssert.ExpectedError('503');
        LibraryAssert.ExpectedErrorCode('Dialog');
        LibraryAssert.AreEqual(3, PatchCount, 'Report a failed update');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    [HandlerFunctions('StrictGraphHandler')]
    procedure LegacyEmptyResultIsNotAConfirmedBacklog()
    var
        Account: Record "Email - Outlook Account";
        SkipToken: Codeunit "Skip Outlook API Token Request";
        Client: Codeunit "Email - Outlook API Client";
        TempFilters: Record "Email Retrieval Filters" temporary;
        Token: SecretText;
        Messages: JsonArray;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 659512] SRC-12 An unconfirmed legacy empty result must not reset the retrieval start date.
        Initialize();

        // [GIVEN] Graph sends an incomplete response to the existing retrieval operation.
        CreateRecipientAccount(Account, SkipToken);
        GraphBody := '{"value":[]}';
        TempFilters."Max No. of Emails" := 50;
        Messages := Client.RetrieveEmails(Token, Account, TempFilters);
        LibraryAssert.AreEqual(0, Messages.Count(), 'Legacy fallback');

        // [WHEN] The read-only check receives the same response.
        VerifyUnknownBacklog(Account, GraphBody, 200);

        // [THEN] The strict check did not change the original operation.
        Messages := Client.RetrieveEmails(Token, Account, TempFilters);
        LibraryAssert.AreEqual(0, Messages.Count(), 'Legacy fallback after strict failure');
        LibraryAssert.AreEqual('50', LastQuery.Get('$top'), 'Legacy request size');
        LibraryAssert.AreEqual(3, GetCount, 'Independent requests');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    [HandlerFunctions('StrictGraphHandler')]
    procedure BacklogRequiresConfirmedResponse()
    var
        Account: Record "Email - Outlook Account";
        Inbox: Record "Email Inbox";
        TempFilters: Record "Email Retrieval Filters" temporary;
        SkipToken: Codeunit "Skip Outlook API Token Request";
        Helper: Codeunit "Email - Outlook API Helper";
        FilterText: Text;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 659512] SRC-05, SRC-12 Probe one matching ID without downloading or modifying messages.
        Initialize();

        // [GIVEN] Normal retrieval requests attachments and headers from a selected folder.
        CreateRecipientAccount(Account, SkipToken);
        TempFilters."Folder Id" := 'folder-id';
        TempFilters."Earliest Email" := CreateDateTime(20261201D, 120000T);
        TempFilters."Category Filter Type" := TempFilters."Category Filter Type"::Exclude;
        TempFilters.AddCategoryFilter(CategoryTok);
        TempFilters."Load Attachments" := true;
        TempFilters."Load Headers" := true;
        TempFilters."Max No. of Emails" := 50;

        // [WHEN] Graph reports a backlog larger than the single requested record.
        GraphBody := '{"@odata.count":42,"value":[{"id":"opaque"}]}';
        LibraryAssert.IsTrue(Helper.HasMatchingEmails(Account.Id, TempFilters), 'Matching mail');

        // [THEN] The request contains the same filters, but no content and no side effects.
        LibraryAssert.IsTrue(LastGetPath.EndsWith('/mailFolders/folder-id/messages'), 'Folder preserved');
        LibraryAssert.AreEqual('1', LastQuery.Get('$top'), 'At most one');
        LibraryAssert.AreEqual('id', LastQuery.Get('$select'), 'No message body or headers');
        LibraryAssert.AreEqual('true', LastQuery.Get('$count'), 'Require a count');
        LibraryAssert.IsFalse(LastQuery.ContainsKey('$expand'), 'No attachments');
        FilterText := LastQuery.Get('$filter');
        LibraryAssert.IsTrue(FilterText.Contains('receivedDateTime ge ' + Format(TempFilters."Earliest Email", 0, 9)), 'Start preserved');
        LibraryAssert.IsTrue(FilterText.Contains('not(categories/any(c:c eq ''Processed by Payables Agent''))'), 'Category preserved');
        LibraryAssert.AreEqual(50, TempFilters."Max No. of Emails", 'Unmodified caller filters');
        GraphBody := '{"@odata.count":0,"value":[]}';
        LibraryAssert.IsFalse(Helper.HasMatchingEmails(Account.Id, TempFilters), 'Confirmed empty');
        Inbox.SetRange("Account Id", Account.Id);
        LibraryAssert.IsTrue(Inbox.IsEmpty(), 'No inbox writes');
        LibraryAssert.AreEqual(2, GetCount, 'Two read-only requests');
        LibraryAssert.AreEqual(0, PatchCount, 'No tag or read update');
        VerifyUnknownBacklog(Account, '', 200);
        VerifyUnknownBacklog(Account, 'bad JSON', 200);
        VerifyUnknownBacklog(Account, '{"value":[]}', 200);
        VerifyUnknownBacklog(Account, '{"@odata.count":0}', 200);
        VerifyUnknownBacklog(Account, '{"@odata.count":0,"value":null}', 200);
        VerifyUnknownBacklog(Account, '{"@odata.count":0,"value":[],"@odata.nextLink":"next"}', 200);
        VerifyUnknownBacklog(Account, '{"error":{"message":"Unavailable"},"@odata.count":0,"value":[]}', 200);
        VerifyUnknownBacklog(Account, '{"@odata.count":1,"value":[]}', 200);
        VerifyUnknownBacklog(Account, '{"@odata.count":0,"value":[{"id":"x"}]}', 200);
        VerifyUnknownBacklog(Account, '{"@odata.count":"0","value":[]}', 200);
        VerifyUnknownBacklog(Account, '{"@odata.count":-1,"value":[]}', 200);
        VerifyUnknownBacklog(Account, '{"@odata.count":1,"value":[{}]}', 200);
        VerifyUnknownBacklog(Account, '{"@odata.count":1,"value":[{"id":false}]}', 200);
        VerifyUnknownBacklog(Account, '{"@odata.count":2,"value":[{"id":"x"},{"id":"y"}]}', 200);
        VerifyUnknownBacklog(Account, '{"@odata.count":0,"value":[]}', 503);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure RejectMissingAccountAndMessage()
    var
        Helper: Codeunit "Email - Outlook API Helper";
        Categories: List of [Text];
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 659512] ACK-08 Fail before acquiring a token for invalid arguments.
        Initialize();

        // [WHEN] The message ID is missing.
        asserterror Helper.ApplyEmailCategoryStrict(CreateGuid(), ' ', Categories);

        // [THEN] Input errors precede any Graph call.
        LibraryAssert.ExpectedError('message ID');
        LibraryAssert.ExpectedErrorCode('Dialog');
        asserterror Helper.GetInboxFolderId(CreateGuid());
        LibraryAssert.ExpectedError('could not find the account');
        LibraryAssert.ExpectedErrorCode('Dialog');
    end;

    local procedure VerifyPermissionError()
    begin
        LibraryAssert.ExpectedError('Sent Email and Email Outbox');
        LibraryAssert.ExpectedErrorCode('Dialog');
    end;

    local procedure VerifyInvalidInbox(Account: Record "Email - Outlook Account"; Body: Text; Status: Integer)
    var
        Client: Codeunit "Email - Outlook API Client";
        Token: SecretText;
    begin
        GraphStatus := Status;
        GraphBody := Body;
        asserterror Client.GetInboxFolderId(Token, Account);
        LibraryAssert.ExpectedError(Status = 200 ? 'Inbox' : '503');
        LibraryAssert.ExpectedErrorCode('Dialog');
    end;

    local procedure VerifyCategoryCallOrders(Client: Codeunit "Email - Outlook API Client"; Account: Record "Email - Outlook Account"; Categories: List of [Text]; Body: Text)
    var
        BeforePatch: Integer;
        BeforeGet: Integer;
        FirstResult: Boolean;
        SecondResult: Boolean;
    begin
        GraphBody := Body;
        BeforeGet := GetCount;
        VerifyStrictReadFailure(Client, Account, Categories);
        // Legacy can itself fail on a malformed member. Its behavior must be independent of call order.
        BeforePatch := PatchCount;
        FirstResult := TryLegacyUpdate(Client, Account, Categories);
        LibraryAssert.AreEqual(BeforePatch + (FirstResult ? 1 : 0), PatchCount, 'Legacy after strict');
        BeforePatch := PatchCount;
        SecondResult := TryLegacyUpdate(Client, Account, Categories);
        LibraryAssert.AreEqual(FirstResult, SecondResult, 'No session-wide strict mode');
        LibraryAssert.AreEqual(BeforePatch + (SecondResult ? 1 : 0), PatchCount, 'Legacy before strict');
        VerifyStrictReadFailure(Client, Account, Categories);
        LibraryAssert.AreEqual(BeforeGet + 4, GetCount, 'All four calls read categories');
    end;

    [TryFunction]
    local procedure TryLegacyUpdate(Client: Codeunit "Email - Outlook API Client"; Account: Record "Email - Outlook Account"; Categories: List of [Text])
    var
        Token: SecretText;
    begin
        Client.ApplyEmailCategory(Token, Account, 'message-id', Categories);
    end;

    local procedure VerifyStrictReadFailure(Client: Codeunit "Email - Outlook API Client"; Account: Record "Email - Outlook Account"; Categories: List of [Text])
    var
        Token: SecretText;
        BeforePatch: Integer;
    begin
        BeforePatch := PatchCount;
        asserterror Client.ApplyEmailCategoryStrict(Token, Account, 'message-id', Categories);
        LibraryAssert.ExpectedErrorCode('Dialog');
        LibraryAssert.AreEqual(BeforePatch, PatchCount, 'Invalid GET must not lead to PATCH');
    end;

    local procedure VerifyUnknownBacklog(Account: Record "Email - Outlook Account"; Body: Text; Status: Integer)
    var
        TempFilters: Record "Email Retrieval Filters" temporary;
        Client: Codeunit "Email - Outlook API Client";
        Token: SecretText;
        BeforeGet: Integer;
    begin
        GraphStatus := Status;
        GraphBody := Body;
        BeforeGet := GetCount;
        asserterror Client.HasMatchingEmails(Token, Account, TempFilters);
        LibraryAssert.ExpectedErrorCode('Dialog');
        LibraryAssert.AreEqual(BeforeGet + 1, GetCount, 'One probe');
        LibraryAssert.AreEqual(0, PatchCount, 'A failed probe cannot update mail');
    end;

    local procedure Initialize()
    begin
        Clear(RecipientMessages);
        GraphStatus := 200;
        PatchStatus := 200;
        Clear(GetCount);
        Clear(PatchCount);
        Clear(LastQuery);
        Clear(LastGetPath);
        Clear(LastPatchPath);
        Clear(GraphBody);
    end;

    local procedure AddJsonRecipients(var MessageObject: JsonObject; PropertyName: Text; Addresses: Text)
    var
        AddressObject: JsonObject;
        RecipientObject: JsonObject;
        RecipientsArray: JsonArray;
        Address: Text;
    begin
        foreach Address in Addresses.Split(';') do begin
            Clear(AddressObject);
            Clear(RecipientObject);
            AddressObject.Add('address', Address);
            RecipientObject.Add('emailAddress', AddressObject);
            RecipientsArray.Add(RecipientObject);
        end;
        MessageObject.Add(PropertyName, RecipientsArray);
    end;

    local procedure CreateRecipientAccount(var OutlookAccount: Record "Email - Outlook Account"; var SkipTokenRequest: Codeunit "Skip Outlook API Token Request")
    begin
        OutlookAccount.Init();
        OutlookAccount.Id := CreateGuid();
        OutlookAccount."Email Address" := 'recipient-mailbox@example.com';
        OutlookAccount.Name := 'Recipient Test Mailbox';
        OutlookAccount."Outlook API Email Connector" := Enum::"Email Connector"::"Test Outlook REST API";
        OutlookAccount.Insert();
        BindSubscription(SkipTokenRequest);
        SkipTokenRequest.SetSkipTokenRequest(true);
    end;

    local procedure CreateRecipientMessage(ExternalMessageId: Text): JsonObject
    var
        ResponseObject: JsonObject;
        MessageObject: JsonObject;
        MessagesArray: JsonArray;
        JsonToken: JsonToken;
        RetrieveEmailFileTok: Label 'RetrieveEmailWithoutAttachmentsExpanded.txt', Locked = true;
    begin
        ResponseObject.ReadFrom(NavApp.GetResourceAsText(RetrieveEmailFileTok, TextEncoding::UTF8));
        ResponseObject.Get('value', JsonToken);
        MessagesArray := JsonToken.AsArray();
        MessagesArray.Get(0, JsonToken);
        MessageObject := JsonToken.AsObject();
        MessageObject.Replace('id', ExternalMessageId);
        exit(MessageObject);
    end;

    local procedure DeleteAllFromTablePlanAndUserPlan()
    var
        AzureADPlanTestLibraries: Codeunit "Azure AD Plan Test Library";
    begin
        AzureADPlanTestLibraries.DeleteAllPlans();
        AzureADPlanTestLibraries.DeleteAllUserPlan();
    end;

    local procedure GetEmailJson(EmailMessage: Codeunit "Email Message"): JsonObject
    var
        LibraryOutlookRestAPI: Codeunit "Library - Outlook Rest API";
        APIHelper: Codeunit "Email - Outlook API Helper";
    begin
        LibraryOutlookRestAPI.CreateEmailMessage(true, EmailMessage);
        exit(APIHelper.EmailMessageToJson(EmailMessage));
    end;

    local procedure RetrieveRecipientEmails(AccountId: Guid)
    var
        EmailInbox: Record "Email Inbox";
        TempFilters: Record "Email Retrieval Filters" temporary;
        EmailOutlookAPIHelper: Codeunit "Email - Outlook API Helper";
    begin
        TempFilters."Max No. of Emails" := 10;
        TempFilters."Body Type" := TempFilters."Body Type"::HTML;
        EmailOutlookAPIHelper.RetrieveEmails(AccountId, EmailInbox, TempFilters);
    end;

    local procedure VerifyIsolatedMessageRecipients(AccountId: Guid)
    var
        EmailInbox: Record "Email Inbox";
    begin
        EmailInbox.SetRange("Account Id", AccountId);
        LibraryAssert.AreEqual(3, EmailInbox.Count(), 'Each Graph message must create exactly one inbox entry.');
        VerifyPersistedRecipients(AccountId, 'isolated-first', 1, 'first-to@example.com', 1, 'first-cc@example.com');
        VerifyPersistedRecipients(AccountId, 'isolated-second', 1, 'second-to@example.com', 1, 'second-cc@example.com');
        VerifyPersistedRecipients(AccountId, 'isolated-empty', 0, '', 0, '');
    end;

    local procedure VerifyPersistedRecipients(AccountId: Guid; ExternalMessageId: Text; ExpectedToCount: Integer; ExpectedTo: Text; ExpectedCcCount: Integer; ExpectedCc: Text)
    var
        EmailMessage: Codeunit "Email Message";
    begin
        LibraryAssert.IsTrue(EmailMessage.Get(VerifyRecipientMessage(AccountId, ExternalMessageId)), 'The retrieved message must be persisted and re-openable.');
        VerifyRecipients(EmailMessage, Enum::"Email Recipient Type"::"To", ExpectedToCount, ExpectedTo);
        VerifyRecipients(EmailMessage, Enum::"Email Recipient Type"::Cc, ExpectedCcCount, ExpectedCc);
        VerifyRecipients(EmailMessage, Enum::"Email Recipient Type"::Bcc, 0, '');
    end;

    local procedure VerifyRecipientMessage(AccountId: Guid; ExternalMessageId: Text): Guid
    var
        EmailInbox: Record "Email Inbox";
    begin
        EmailInbox.SetRange("Account Id", AccountId);
        EmailInbox.SetRange("External Message Id", ExternalMessageId);
        LibraryAssert.AreEqual(1, EmailInbox.Count(), 'Expected exactly one inbox entry for the account and external message.');
        LibraryAssert.IsTrue(EmailInbox.FindFirst(), 'The retrieved inbox entry must exist.');
        exit(EmailInbox."Message Id");
    end;

    local procedure VerifyRecipients(EmailMessage: Codeunit "Email Message"; RecipientType: Enum "Email Recipient Type"; ExpectedCount: Integer; ExpectedAddresses: Text)
    var
        Recipients: List of [Text];
        Recipient: Text;
        UnexpectedRecipientCountErr: Label 'Unexpected persisted %1 recipient count.', Comment = '%1 = recipient type';
        UnexpectedRecipientErr: Label 'Unexpected persisted %1 recipient: %2.', Comment = '%1 = recipient type, %2 = email address';
    begin
        EmailMessage.GetRecipients(RecipientType, Recipients);
        LibraryAssert.AreEqual(ExpectedCount, Recipients.Count(), StrSubstNo(UnexpectedRecipientCountErr, RecipientType));
        foreach Recipient in Recipients do
            LibraryAssert.IsTrue(
                StrPos(';' + ExpectedAddresses + ';', ';' + Recipient + ';') > 0,
                StrSubstNo(UnexpectedRecipientErr, RecipientType, Recipient));
    end;

    local procedure VerifyRepeatedMessageRecipients(AccountId: Guid; OriginalMessageId: Guid)
    begin
        LibraryAssert.AreEqual(OriginalMessageId, VerifyRecipientMessage(AccountId, 'repeat-recipients'), 'Repeated retrieval must retain the original message identity.');
        VerifyPersistedRecipients(AccountId, 'repeat-recipients', 1, 'original-to@example.com', 1, 'original-cc@example.com');
    end;

    [HttpClientHandler]
    procedure StrictGraphHandler(Request: TestHttpRequestMessage; var Response: TestHttpResponseMessage): Boolean
    begin
        case Request.RequestType of
            HttpRequestType::GET:
                begin
                    GetCount += 1;
                    LastGetPath := Request.Path;
                    LastQuery := Request.QueryParameters();
                    Response.HttpStatusCode := GraphStatus;
                    Response.Content.WriteFrom(GraphBody);
                end;
            HttpRequestType::PATCH:
                begin
                    PatchCount += 1;
                    LastPatchPath := Request.Path;
                    Response.HttpStatusCode := PatchStatus;
                    Response.Content.WriteFrom('{}');
                end;
            else
                Error('Unexpected Graph request.');
        end;
        exit(false);
    end;

    [HttpClientHandler]
    procedure GraphRetrieveRecipientEmailsHandler(Request: TestHttpRequestMessage; var Response: TestHttpResponseMessage): Boolean
    var
        ResponseObject: JsonObject;
        ResponseText: Text;
    begin
        ResponseObject.Add('@odata.count', RecipientMessages.Count());
        ResponseObject.Add('value', RecipientMessages);
        ResponseObject.WriteTo(ResponseText);
        Response.Content.WriteFrom(ResponseText);
        Response.HttpStatusCode := 200;
        exit(false);
    end;

    [HttpClientHandler]
    procedure GraphRetrieveEmailsHandler(Request: TestHttpRequestMessage; var Response: TestHttpResponseMessage): Boolean
    var
        RetrieveEmailFileTok: Label 'RetrieveEmailWithAttachments.txt', Locked = true;
    begin
        Response.Content.WriteFrom(NavApp.GetResourceAsText(RetrieveEmailFileTok, TextEncoding::UTF8));
        Response.HttpStatusCode := 200;
        exit(false);
    end;

    [HttpClientHandler]
    procedure GraphRetrieveEmailsInlineAttachmentsOnlyHandler(Request: TestHttpRequestMessage; var Response: TestHttpResponseMessage): Boolean
    var
        RetrieveEmailFileTok: Label 'RetrieveEmailWithInlineAttachmentsOnly.txt', Locked = true;
    begin
        Response.Content.WriteFrom(NavApp.GetResourceAsText(RetrieveEmailFileTok, TextEncoding::UTF8));
        Response.HttpStatusCode := 200;
        exit(false);
    end;

    [HttpClientHandler]
    procedure GraphRetrieveEmailsInlineAttachmentsBackfillHandler(Request: TestHttpRequestMessage; var Response: TestHttpResponseMessage): Boolean
    var
        WithAttachmentsFileTok: Label 'RetrieveEmailWithInlineAttachmentsOnly.txt', Locked = true;
        WithoutAttachmentsFileTok: Label 'RetrieveEmailWithoutAttachmentsExpanded.txt', Locked = true;
    begin
        if AttachmentsExpanded then
            Response.Content.WriteFrom(NavApp.GetResourceAsText(WithAttachmentsFileTok, TextEncoding::UTF8))
        else
            Response.Content.WriteFrom(NavApp.GetResourceAsText(WithoutAttachmentsFileTok, TextEncoding::UTF8));
        Response.HttpStatusCode := 200;
        exit(false);
    end;

    [HttpClientHandler]
    procedure GraphRetrieveEmailsNullContentIdHandler(Request: TestHttpRequestMessage; var Response: TestHttpResponseMessage): Boolean
    var
        RetrieveEmailFileTok: Label 'RetrieveEmailWithNullContentId.txt', Locked = true;
    begin
        Response.Content.WriteFrom(NavApp.GetResourceAsText(RetrieveEmailFileTok, TextEncoding::UTF8));
        Response.HttpStatusCode := 200;
        exit(false);
    end;

    [HttpClientHandler]
    procedure GraphRetrieveEmailsNonFileAttachmentsHandler(Request: TestHttpRequestMessage; var Response: TestHttpResponseMessage): Boolean
    var
        RetrieveEmailFileTok: Label 'RetrieveEmailWithNonFileAttachments.txt', Locked = true;
    begin
        Response.Content.WriteFrom(NavApp.GetResourceAsText(RetrieveEmailFileTok, TextEncoding::UTF8));
        Response.HttpStatusCode := 200;
        exit(false);
    end;

    [HttpClientHandler]
    procedure GraphRetrieveEmailsWithHeadersHandler(Request: TestHttpRequestMessage; var Response: TestHttpResponseMessage): Boolean
    var
        RetrieveEmailFileTok: Label 'RetrieveEmailWithHeaders.txt', Locked = true;
    begin
        Response.Content.WriteFrom(NavApp.GetResourceAsText(RetrieveEmailFileTok, TextEncoding::UTF8));
        Response.HttpStatusCode := 200;
        exit(false);
    end;

    [HttpClientHandler]
    procedure GraphRetrieveEmailsUnsafeBodyHandler(Request: TestHttpRequestMessage; var Response: TestHttpResponseMessage): Boolean
    var
        RetrieveEmailFileTok: Label 'RetrieveEmailWithUnsafeBody.txt', Locked = true;
    begin
        Response.Content.WriteFrom(NavApp.GetResourceAsText(RetrieveEmailFileTok, TextEncoding::UTF8));
        Response.HttpStatusCode := 200;
        exit(false);
    end;
}
