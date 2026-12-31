// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace System.Test.Agents.PayablesAgent;

using Microsoft.Agent.PayablesAgent;
using System.Email;
using System.Environment;
using System.TestLibraries.Utilities;
using System.Text;
using System.Utilities;

codeunit 134433 "PA Document Preparation Tests"
{
    Subtype = Test;
    TestType = IntegrationTest;
    RequiredTestIsolation = Disabled;
    TestPermissions = Disabled;
    TestHttpRequestPolicy = BlockOutboundRequests;
    EventSubscriberInstance = Manual;
    Access = Internal;

    var
        Source: Record "PA Source Setup";
        Waiting: Record "PA Waiting Item";
        Stored: Record "Payables Agent Work Item";
        TempResults: Record "PA Source Result" temporary;
        Fake: Codeunit "PA Fake Source";
        Dispatcher: Codeunit "PA Source Dispatcher";
        Preparation: Codeunit "PA Document Preparation";
        Outlook: Codeunit "PA Outlook Source";
        EmailMessage: Codeunit "Email Message";
        LibraryVariableStorage: Codeunit "Library - Variable Storage";
        Assert: Codeunit Assert;
        Original: RecordId;

#if not CLEAN30
    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure ConfirmedLogoOnlyReleasesOriginal()
    var
        Failure: Text;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 659512] DOC-04, RET-01 A settled logo-only message leaves one visible rejection.
        asserterror CheckLogoOnly();
        Failure := Fake.CleanupScenario();
        Commit();
        Assert.AreEqual('', Failure, 'Rejected email cleanup');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure StaleRetryCannotDuplicate()
    var
        Failure: Text;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 659512] TXN-07 Two supervisor pages retry the same stored email.
        asserterror CheckStaleRetry();
        Failure := Fake.CleanupScenario();
        Commit();
        Assert.AreEqual('', Failure, 'Retry from stale page');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    [HandlerFunctions('ConfirmRejection')]
    procedure SupervisorRejectsPausedEmail()
    var
        Failure: Text;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 659512] TXN-08 Reject ends preparation and leaves the pending receipt intact.
        asserterror CheckPageRejection();
        Failure := Fake.CleanupScenario();
        Commit();
        Assert.AreEqual('', Failure, 'Reject from Work Items');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure PdfLimitsAreInclusive()
    var
        Saved: InStream;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 659512] DOC-06, DOC-07 Both limits are inclusive.
        InitializeEmail();

        // [GIVEN] A ten-page PDF of exactly 20 MiB.
        AddSizedPdf('limit.pdf', 10, 20971520);

        // [WHEN] The stored email is classified.
        ReadEmail();

        // [THEN] The parser did not consume or truncate the result stream.
        TempResults.Get(1);
        TempResults.GetPdfStream(Saved);
        Assert.AreEqual(20971520, Saved.Length(), '20 MiB');

        // [WHEN] Either limit is exceeded by one.
        InitializeEmail();
        AddSizedPdf('large.pdf', 1, 20971521);
        ReadEmail();

        // [THEN] A single unusable PDF rejects the entire email.
        VerifyWholeRejection('Attachment too large');
        InitializeEmail();
        AddSizedPdf('long.pdf', 11, 0);
        ReadEmail();
        VerifyWholeRejection('PDF over 10 pages');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure OnlyUsablePdfsCountTowardsLimit()
    var
        Index: Integer;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 659512] DOC-08, DOC-09 Count only usable PDFs before returning any results.
        InitializeEmail();

        // [GIVEN] One usable PDF, a logo and two unusable PDFs.
        AddInvoice('first.pdf', 'application/pdf', 1);
        AddLogo();
        AddSizedPdf('large.pdf', 1, 20971521);
        AddSizedPdf('long.pdf', 11, 0);

        // [WHEN] The email contains one, then ten usable invoices.
        ReadEmail();
        VerifyMixedResults(1);
        for Index := 2 to 10 do
            AddInvoice('first.pdf', 'application/pdf', 2);
        ReadEmail();

        // [THEN] Only the two invalid PDFs have named rejections.
        VerifyMixedResults(10);

        // [WHEN] An eleventh usable PDF is added.
        AddInvoice('last.pdf', 'application/pdf', 1);
        ReadEmail();

        // [THEN] No partial results survive.
        VerifyWholeRejection('11 usable PDFs');
        Assert.IsTrue(TempResults."Rejection Reason".Contains('10'), 'State the limit');
        Assert.IsTrue(TempResults."Rejection Reason".Contains('Split'), 'Split the email');
        Assert.IsTrue(TempResults."Rejection Reason".Contains('resend all'), 'Resend all files');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure PdfContentTypeAndExtension()
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 659512] DOC-04, DOC-05 Ignore unrelated files and require an extension only for binary attachments.
        InitializeEmail();

        // [GIVEN] No attachments, then a logo and misleading names.
        ReadEmail();
        VerifyWholeRejection('No PDF attachment');
        AddLogo();
        AddInvoice('notes.txt', 'application/octet-stream', 1);
        AddInvoice('other.pdf', 'text/plain', 1);
        ReadEmail();
        VerifyWholeRejection('No PDF attachment');

        // [WHEN] The MIME type or the binary file's extension identifies a PDF.
        AddInvoice('invoice.txt', 'application/pdf', 1);
        AddInvoice('invoice.PDF', 'application/octet-stream', 2);
        ReadEmail();

        // [THEN] Both files qualify.
        Assert.AreEqual(2, TempResults.Count(), 'Only the two PDF candidates');
        TempResults.Get(1);
        Assert.AreEqual('invoice.txt', TempResults."File Name", 'PDF content type');
        Assert.IsTrue(TempResults.Content.HasValue(), 'PDF content');
        TempResults.Get(2);
        Assert.AreEqual('invoice.PDF', TempResults."File Name", 'Uppercase extension');
        Assert.IsTrue(TempResults.Content.HasValue(), 'Binary content');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure WrongOriginalTableIsNotDeletion()
    var
        Context: Codeunit "PA Get Documents Context";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 659512] RET-15 An invalid link cannot prove that an email was deleted.
        Initialize();

        // [GIVEN] A source record instead of an inbox row.
        Context.Initialize(Source.Id, 'A', Source.RecordId());

        // [WHEN] The provider checks the link.
        asserterror Outlook.GetDocuments(Context);

        // [THEN] Preparation fails instead of rejecting the email.
        Assert.ExpectedError('Email Inbox');
        Assert.ExpectedErrorCode('Dialog');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure StoredInvoicesAndNamedRejections()
    var
        Failure: Text;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 659512] DOC-03, DOC-10 Duplicate names retain distinct bytes beside three unreadable files.
        asserterror CheckStoredInvoices();
        Failure := Fake.CleanupScenario();
        Commit();
        Assert.AreEqual('', Failure, 'Stored invoices and rejections');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure MissingContentSkipsAttachmentFallback()
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 659512] DOC-10 Do not request external content for a locally removed attachment.
        Initialize();

        // [GIVEN] A second attachment whose content was removed before the message was stored.
        EmailMessage.Create('test@example.com', 'Test invoice', 'Stored invoice body', false);
        AddInvoice('first.pdf', 'application/pdf', 1);
        AddInvoice('second.pdf', 'application/pdf', 2);
        EmailMessage.Attachments_First();
        EmailMessage.Attachments_Next();
        Assert.IsTrue(EmailMessage.Attachments_DeleteContent(), 'Remove only the second attachment content');
        SetMessageId(Original);

        // [WHEN] The fallback would raise a timeout if called.
        BindSubscription(this);
        asserterror ReadEmail();
        UnbindSubscription(this);

        // [THEN] The provider fails locally before requesting any replacement bytes.
        Assert.ExpectedError('Could not read the complete PDF attachment second.pdf.');
        Assert.ExpectedErrorCode('Dialog');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure UnavailableAttachmentRetriesWholeEmail()
    var
        Failure: Text;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 659512] DOC-10, RET-15 An unexplained read error leaves no results.
        asserterror CheckUnavailableAttachment();
        Failure := Fake.CleanupScenario();
        Commit();
        Assert.AreEqual('', Failure, 'Retry the entire email');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure DeletedOriginalPreservesReceipt()
    var
        Failure: Text;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 659512] RET-15 Deletion before preparation does not lose pending or confirmed receipts.
        asserterror CheckDeletedOriginal();
        Failure := Fake.CleanupScenario();
        Commit();
        Assert.AreEqual('', Failure, 'Missing originals');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure FailureWriterDoesNotBlockNextItem()
    var
        Failure: Text;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] TXN-05 A failure updating A's retry state does not prevent B from being prepared.
        asserterror CheckFailureWriterIsolation();
        Failure := Fake.CleanupScenario();
        Commit();
        Assert.AreEqual('', Failure, 'Failure writer isolation');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure LostActivationStopsPreparation()
    var
        Failure: Text;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] TXN-05 A failed error write cannot mask loss of the scheduled activation.
        asserterror CheckLostActivation();
        Failure := Fake.CleanupScenario();
        Commit();
        Assert.AreEqual('', Failure, 'Preparation stopped on deactivation');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure SilentPreparationHasAnExplanation()
    var
        Failure: Text;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] TXN-05 An empty provider error still leaves an actionable preparation failure.
        asserterror CheckSilentPreparation();
        Failure := Fake.CleanupScenario();
        Commit();
        Assert.AreEqual('', Failure, 'Empty preparation error');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure SilentRetryWriteFailureIsReported()
    var
        Failure: Text;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] TXN-07 A silent failure to record a retry is reported to the caller.
        asserterror CheckSilentRetry();
        Failure := Fake.CleanupScenario();
        Commit();
        Assert.AreEqual('', Failure, 'Empty retry error');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure SilentRejectionFailureIsReported()
    var
        Failure: Text;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] TXN-08 A silent failure to store a rejection is reported to the caller.
        asserterror CheckSilentRejection();
        Failure := Fake.CleanupScenario();
        Commit();
        Assert.AreEqual('', Failure, 'Empty rejection error');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure SecondPdfFailureRollsBack()
    var
        Failure: Text;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] TXN-01, DOC-01 A failure saving the second PDF rolls back both documents.
        asserterror CheckSecondPdfFailure();
        Failure := Fake.CleanupScenario();
        Commit();
        Assert.AreEqual('', Failure, 'Atomic PDF storage');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure InvalidOutputPausesOnlyThatItem()
    var
        Failure: Text;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] DOC-02 Empty and contradictory results pause immediately without blocking other items.
        asserterror CheckInvalidOutput();
        Failure := Fake.CleanupScenario();
        Commit();
        Assert.AreEqual('', Failure, 'Invalid provider results');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure SavedItemProgressesWhenDiscoveryFails()
    var
        Failure: Text;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] TXN-06 Failed discovery does not block an earlier item's preparation.
        asserterror CheckDiscoveryFailure();
        Failure := Fake.CleanupScenario();
        Commit();
        Assert.AreEqual('', Failure, 'Independent preparation');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure ReceiptFailuresDoNotCountAsPreparation()
    var
        Failure: Text;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] TXN-05 Only document attempts count towards pausing, even with failing receipts.
        asserterror CheckThreeFailures();
        Failure := Fake.CleanupScenario();
        Commit();
        Assert.AreEqual('', Failure, 'Independent retry counters');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure RetryOnlyTheSelectedPausedItem()
    var
        Failure: Text;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] TXN-05, TXN-07 Manual retrieval pauses after three attempts. Each retry uses only stored data.
        asserterror CheckExplicitRetry();
        Failure := Fake.CleanupScenario();
        Commit();
        Assert.AreEqual('', Failure, 'Explicit retry');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure RejectBeforeReceiptConfirmation()
    var
        Failure: Text;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] TXN-08 A supervisor rejection preserves a pending receipt and the original.
        asserterror CheckSupervisorRejection(true, "PA Receipt State"::Pending);
        Failure := Fake.CleanupScenario();
        Commit();
        Assert.AreEqual('', Failure, 'Reject before receipt');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure RejectAfterReceiptConfirmation()
    var
        Failure: Text;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] TXN-08 A supervisor rejection does not reopen a confirmed receipt.
        asserterror CheckSupervisorRejection(false, "PA Receipt State"::Confirmed);
        Failure := Fake.CleanupScenario();
        Commit();
        Assert.AreEqual('', Failure, 'Reject after receipt');
    end;

    [Test]
    [HandlerFunctions('ReviewStoredEmail')]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure OpenAndDeleteOnlySavedEmail()
    var
        Failure: Text;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 659512] VIEW-02 Open and delete the original using the saved link.
        asserterror CheckSavedEmail();
        Failure := Fake.CleanupScenario();
        Commit();
        Assert.AreEqual('', Failure, 'Saved original');
    end;

    local procedure InitializeEmail()
    begin
        Original := Fake.CreateOriginal();
        LinkMessage(Original);
    end;

    local procedure LinkMessage(LinkedRecord: RecordId)
    begin
        EmailMessage.Create('test@example.com', 'Test invoice', 'Stored invoice body', false);
        SetMessageId(LinkedRecord);
    end;

    local procedure SetMessageId(LinkedRecord: RecordId)
    var
        Inbox: Record "Email Inbox";
    begin
        Inbox.Get(LinkedRecord);
        Inbox."Message Id" := EmailMessage.GetId();
        Inbox.Modify();
    end;

    local procedure ReadEmail()
    var
        Context: Codeunit "PA Get Documents Context";
    begin
        Context.Initialize(CreateGuid(), 'A', Original);
        Outlook.GetDocuments(Context);
        Context.CopyResults(TempResults);
    end;

    local procedure AddInvoice(FileName: Text[250]; ContentType: Text[250]; PdfNo: Integer)
    var
        Pdf: Codeunit "Temp Blob";
        Content: InStream;
    begin
        Fake.CreatePdf(Pdf, PdfNo);
        Pdf.CreateInStream(Content);
        EmailMessage.AddAttachment(FileName, ContentType, false, '', Content, true);
    end;

    local procedure AddLogo()
    var
        Base64: Codeunit "Base64 Convert";
        Logo: Codeunit "Temp Blob";
        Output: OutStream;
        Content: InStream;
    begin
        Logo.CreateOutStream(Output);
        Base64.FromBase64('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=', Output);
        Logo.CreateInStream(Content);
        EmailMessage.AddAttachment('logo.png', 'image/png', true, 'logo', Content, true);
    end;

    local procedure AddSizedPdf(FileName: Text[250]; Pages: Integer; Size: Integer)
    var
        Pdf: Codeunit "Temp Blob";
        Content: InStream;
        Output: OutStream;
        Objects: List of [Text];
        PageRefs: Text;
        PageNo: Integer;
        LineFeed: Char;
        Body: Text;
        Xref: Text;
        Trailer: Text;
        Padding: Integer;
        PagesTok: Label '<< /Type /Pages /Kids [%1] /Count %2 >>', Locked = true;
        TrailerTok: Label 'trailer << /Size %1 /Root 1 0 R >>%2startxref%2%3%2', Locked = true;
    begin
        // Use real page objects and byte offsets. Whitespace before the trailer sets the exact file size.
        LineFeed := 10;
        for PageNo := 1 to Pages do
            PageRefs += Format(PageNo + 2) + ' 0 R ';
        Objects.Add('<< /Type /Catalog /Pages 2 0 R >>');
        Objects.Add(StrSubstNo(PagesTok, PageRefs, Pages));
        for PageNo := 1 to Pages do
            Objects.Add('<< /Type /Page /Parent 2 0 R /MediaBox [0 0 100 100] /Resources << >> >>');
        Body := '%PDF-1.4' + Format(LineFeed);
        Xref := 'xref' + Format(LineFeed) + '0 ' + Format(Objects.Count() + 1) + Format(LineFeed) + '0000000000 65535 f ' + Format(LineFeed);
        for PageNo := 1 to Objects.Count() do begin
            Xref += Format(StrLen(Body), 0, '<Integer,10><Filler Character,0>') + ' 00000 n ' + Format(LineFeed);
            Body += Format(PageNo) + ' 0 obj ' + Objects.Get(PageNo) + ' endobj' + Format(LineFeed);
        end;
        Trailer := StrSubstNo(TrailerTok, Objects.Count() + 1, LineFeed, Format(StrLen(Body), 0, 9)) + '%%EOF';
        Pdf.CreateOutStream(Output);
        Output.WriteText(Body + Xref);
        Padding := Size - StrLen(Body + Xref + Trailer);
        for PageNo := 1 to Padding div 65536 do
            Output.WriteText(PadStr('', 65536));
        if Padding > 0 then
            Output.WriteText(PadStr('', Padding mod 65536));
        Output.WriteText(Trailer);
        Pdf.CreateInStream(Content);
        EmailMessage.AddAttachment(FileName, 'application/pdf', false, '', Content, true);
    end;

    local procedure VerifyWholeRejection(Reason: Text)
    begin
        Assert.AreEqual(1, TempResults.Count(), 'One result');
        TempResults.Get(1);
        Assert.IsTrue(TempResults."Whole Item Rejected", 'Whole email rejected');
        Assert.IsTrue(TempResults."Rejection Reason".Contains(Reason), Reason);
        Assert.IsFalse(TempResults.Content.HasValue(), 'No partial PDF');
    end;

    local procedure VerifyMixedResults(AcceptedCount: Integer)
    begin
        Assert.AreEqual(AcceptedCount + 2, TempResults.Count(), 'Ignore the logo');
        TempResults.SetRange("Rejection Reason", '');
        Assert.AreEqual(AcceptedCount, TempResults.Count(), 'Usable PDFs');
        TempResults.Reset();
        TempResults.Get(2);
        Assert.AreEqual('large.pdf', TempResults."File Name", 'Large file');
        Assert.AreEqual('Attachment too large', TempResults."Rejection Reason", 'Size limit');
        TempResults.Get(3);
        Assert.AreEqual('long.pdf', TempResults."File Name", 'Long file');
        Assert.AreEqual('PDF over 10 pages', TempResults."Rejection Reason", 'Page limit');
    end;

    local procedure CheckStoredInvoices()
    var
        ProtectedPdf: Codeunit "Temp Blob";
        DamagedPdf: Codeunit "Temp Blob";
        InvalidPdf: Codeunit "Temp Blob";
        Output: OutStream;
        Content: InStream;
    begin
        Initialize();

        // [GIVEN] Two distinct invoices with the same name, a logo, and protected, truncated and invalid PDFs.
        LinkMessage(Original);
        AddInvoice('first.pdf', 'application/pdf', 1);
        AddLogo();
        CreateProtectedPdf(ProtectedPdf);
        ProtectedPdf.CreateInStream(Content);
        EmailMessage.AddAttachment('locked.pdf', 'application/pdf', false, '', Content, true);
        DamagedPdf.CreateOutStream(Output);
        Output.WriteText('%PDF-1.4 truncated');
        DamagedPdf.CreateInStream(Content);
        EmailMessage.AddAttachment('damaged.pdf', 'application/pdf', false, '', Content, true);
        InvalidPdf.CreateOutStream(Output);
        Output.WriteText('This is not a PDF file.');
        InvalidPdf.CreateInStream(Content);
        EmailMessage.AddAttachment('invalid.pdf', 'application/pdf', false, '', Content, true);
        AddInvoice('first.pdf', 'application/pdf', 2);
        Commit();

        // [WHEN] Real preparation reads the stored message.
        PrepareEmail();

        // [THEN] Both invoices retain all bytes and the same link. Unusable PDFs have no task or content.
        Waiting.FindFirst();
        Assert.AreEqual("PA Preparation State"::Done, Waiting."Preparation State", Waiting."Last Error");
        Assert.AreEqual(5, Stored.Count(), 'Two documents plus three rejections');
        Stored.FindFirst();
        VerifyPdf(1, Source.Name);
        Stored.Next();
        VerifyFileRejection('locked.pdf', 'password');
        Stored.Next();
        VerifyFileRejection('damaged.pdf', 'damaged');
        Stored.Next();
        VerifyFileRejection('invalid.pdf', 'damaged');
        Stored.Next();
        VerifyPdf(2, Source.Name);
        Fake.CompleteScenario();
    end;

    local procedure VerifyFileRejection(FileName: Text; Reason: Text)
    begin
        Assert.AreEqual("PA Work Item Admission Status"::Rejected, Stored."Admission Status", 'Rejected');
        Assert.AreEqual(FileName, Stored."File Name", 'Rejected filename');
        Assert.IsTrue(Stored."Rejection Reason".ToLower().Contains(Reason), 'Specific reason');
        Assert.AreEqual(Original, Stored."Linked Record", 'Shared email');
        Assert.IsFalse(Stored."File Content".HasValue(), 'No document');
        Assert.AreEqual(0, Stored."Agent Task ID", 'No task');
    end;

    local procedure CheckUnavailableAttachment()
    var
        TenantMedia: Record "Tenant Media";
        Base64: Codeunit "Base64 Convert";
        Pdf: Codeunit "Temp Blob";
        Content: InStream;
        FileName: Text[250];
    begin
        Initialize();

        // [GIVEN] Only the second attachment's bytes are missing. Its recorded length still allows a read.
        EmailMessage.Create('test@example.com', 'Test invoice', 'Stored invoice body', false);
        AddInvoice('first.pdf', 'application/pdf', 1);
        FileName := Format(CreateGuid()) + '.pdf';
        Fake.CreatePdf(Pdf, 2);
        Pdf.CreateInStream(Content);
        EmailMessage.AddAttachment(FileName, 'application/pdf', Base64.ToBase64(Content));
        TenantMedia.SetRange(Description, FileName);
        Assert.AreEqual(1, TenantMedia.Count(), 'Only the test attachment');
        TenantMedia.FindFirst();
        Clear(TenantMedia.Content);
        TenantMedia.Modify();
        SetMessageId(Original);
        Commit();

        // [WHEN] The first PDF can be parsed but the second read times out.
        BindSubscription(this);
        PrepareEmail();
        UnbindSubscription(this);
        Waiting.FindFirst();

        // [THEN] No work or rejection is saved. The email can be retried.
        Assert.AreEqual("PA Preparation State"::New, Waiting."Preparation State", 'Retry the whole email');
        Assert.AreEqual(1, Waiting.Attempts, 'One failed attempt');
        Assert.AreEqual('Attachment read timed out.', Waiting."Last Error", 'Read error recorded');
        Assert.IsTrue(Stored.IsEmpty(), 'No partial work');

        // [WHEN] The message still exists but the content is unavailable for an unknown reason.
        PrepareEmail();
        Waiting.FindFirst();

        // [THEN] The unknown failure also retries the whole email.
        Assert.AreEqual(2, Waiting.Attempts, 'Second attempt');
        Assert.AreEqual("PA Preparation State"::New, Waiting."Preparation State", 'Still retryable');
        Assert.IsTrue(Stored.IsEmpty(), 'No rejection or partial work');
        Fake.CompleteScenario();
    end;

    local procedure CheckDeletedOriginal()
    var
        Inbox: Record "Email Inbox";
        RunManagement: Codeunit "PA Source Run Management";
        Receipts: Codeunit "PA Source Receipts";
        Second: RecordId;
        ActivationId: Guid;
    begin
        Initialize();

        // [GIVEN] Two retrieved originals, only A tagged successfully.
        LinkMessage(Original);
        Second := Fake.CreateOriginal();
        LinkMessage(Second);
        Fake.AddItem('B', true);
        Fake.SetOriginal('B', Second);
        Fake.SetReceiptFailure('B', true);
        Commit();
        DiscoverEmail(RunManagement);

        // [WHEN] Independent cleanup deletes both stored messages before preparation.
        Inbox.Get(Original);
        Inbox.Delete(true);
        Inbox.Get(Second);
        Inbox.Delete(true);
        Commit();
        Preparation.ProcessPending(RunManagement, Outlook);
        RunManagement.ReleaseRun();

        // [THEN] Each email is rejected once and B can still be tagged by external ID.
        VerifyMissingEmail('A', Original, "PA Receipt State"::Confirmed);
        VerifyMissingEmail('B', Second, "PA Receipt State"::Pending);
        Fake.SetReceiptFailure('B', false);
        Assert.IsTrue(RunManagement.TryAcquireRun(Source.Id, ActivationId, true), 'Retry run');
        Receipts.RetryPending(RunManagement, Fake);
        Preparation.ProcessPending(RunManagement, Outlook);
        RunManagement.ReleaseRun();
        VerifyMissingEmail('B', Second, "PA Receipt State"::Confirmed);
        Assert.AreEqual(3, Fake.ReceiptCount(), 'Only B retried');
        Fake.CompleteScenario();
    end;

    local procedure VerifyMissingEmail(ItemId: Text[2048]; Link: RecordId; Receipt: Enum "PA Receipt State")
    begin
        Assert.IsTrue(Waiting.FindByItem(Source.Id, ItemId), 'Keep external ID');
        Assert.AreEqual(Receipt, Waiting."Receipt State", 'Receipt status');
        Assert.AreEqual("PA Preparation State"::Done, Waiting."Preparation State", 'Immediate rejection');
        Assert.AreEqual(1, Waiting.Attempts, 'No preparation retry');
        Stored.SetRange("Item Id Prefix", ItemId);
        Assert.AreEqual(1, Stored.Count(), 'One rejection per email');
        Stored.FindFirst();
        Assert.AreEqual(ItemId, Stored."Source Item Id", 'External ID');
        Assert.AreEqual(Link, Stored."Linked Record", 'Original ID');
        Assert.AreEqual('supplier@example.com', Stored."Sender Address", 'Sender');
        Assert.AreEqual(ItemId, Stored.Subject, 'Subject');
        Assert.AreEqual(Waiting."Received At", Stored."Received At", 'Time');
        Assert.AreEqual("PA Work Item Admission Status"::Rejected, Stored."Admission Status", 'Rejected');
        Assert.IsTrue(Stored."Rejection Reason".Contains('Outlook'), 'Check Outlook');
        Assert.IsTrue(Stored."Rejection Reason".Contains('upload'), 'Upload outstanding invoices');
    end;

    local procedure CheckLogoOnly()
    var
        Inbox: Record "Email Inbox";
        WorkItem: Codeunit "PA Work Item";
    begin
        Initialize();

        // [GIVEN] One logo and no PDF.
        LinkMessage(Original);
        AddLogo();
        Commit();

        // [WHEN] Receipt succeeds before preparation.
        PrepareEmail();

        // [THEN] The rejection survives deletion of the local email.
        Assert.AreEqual(1, Stored.Count(), 'Single rejection');
        Stored.FindFirst();
        VerifyFileRejection('', 'no pdf attachment');
        Assert.IsFalse(Inbox.Get(Original), 'Delete settled original');
        Assert.IsTrue(WorkItem.Load(Stored.SystemId), 'Load rejection');
        asserterror Outlook.OpenOriginal(WorkItem);
        Assert.ExpectedError('no longer available');
        Assert.ExpectedErrorCode('Dialog');
        Fake.CompleteScenario();
    end;

    local procedure CheckSavedEmail()
    var
        Inbox: Record "Email Inbox";
        WorkItem: Codeunit "PA Work Item";
        Other: RecordId;
    begin
        Initialize();

        // [GIVEN] An invoice and an unrelated inbox record.
        LinkMessage(Original);
        AddInvoice('first.pdf', 'application/pdf', 1);
        Other := Fake.CreateOriginal();
        Commit();
        PrepareEmail();
        Stored.FindFirst();
        Assert.IsTrue(WorkItem.Load(Stored.SystemId), 'Load invoice');

        // [WHEN] A person opens the saved link and cleanup later removes the original.
        Outlook.OpenOriginal(WorkItem);
        Assert.IsTrue(LibraryVariableStorage.DequeueText().Contains('Stored invoice body'), 'Original body');
        LibraryVariableStorage.AssertEmpty();
        Outlook.DeleteStoredData(WorkItem);
        Outlook.DeleteStoredData(WorkItem);

        // [THEN] The other email is untouched. Opening the missing email reports the loss.
        Assert.IsFalse(Inbox.Get(Original), 'Local original deleted');
        Assert.IsTrue(Inbox.Get(Other), 'Unrelated row kept');
        Assert.IsTrue(WorkItem.HasPdf(), 'Separate PDF retained');
        Fake.CompleteScenario();
    end;

    local procedure PrepareEmail()
    var
        RunManagement: Codeunit "PA Source Run Management";
    begin
        DiscoverEmail(RunManagement);
        Preparation.ProcessPending(RunManagement, Outlook);
        RunManagement.ReleaseRun();
    end;

    local procedure DiscoverEmail(var RunManagement: Codeunit "PA Source Run Management")
    var
        Discovery: Codeunit "PA Source Discovery";
        Receipts: Codeunit "PA Source Receipts";
        ActivationId: Guid;
    begin
        Assert.IsTrue(RunManagement.TryAcquireRun(Source.Id, ActivationId, true), 'Source run');
        Discovery.FindItems(RunManagement, Fake);
        Receipts.ConfirmNew(RunManagement, Fake);
    end;

    local procedure CreateProtectedPdf(var TempBlob: Codeunit "Temp Blob")
    var
        Base64: Codeunit "Base64 Convert";
        Content: OutStream;
    begin
        // Synthetic one-page PDF that requires a password to open.
        TempBlob.CreateOutStream(Content);
        Base64.FromBase64(
            'JVBERi0xLjMKJeLjz9MKMSAwIG9iago8PAovUHJvZHVjZXIgPGVjNzMzYzJkMGQ+Cj4+CmVuZG9iagoyIDAgb2JqCjw8Ci9UeXBlIC9QYWdlcwovQ291bnQgMQovS2lkcyBbIDQgMCBSIF0K' +
            'Pj4KZW5kb2JqCjMgMCBvYmoKPDwKL1R5cGUgL0NhdGFsb2cKL1BhZ2VzIDIgMCBSCj4+CmVuZG9iago0IDAgb2JqCjw8Ci9UeXBlIC9QYWdlCi9SZXNvdXJjZXMgPDwKPj4KL01lZGlhQm94' +
            'IFsgMC4wIDAuMCAxMDAgMTAwIF0KL1BhcmVudCAyIDAgUgo+PgplbmRvYmoKNSAwIG9iago8PAovViAyCi9SIDMKL0xlbmd0aCAxMjgKL1AgNDI5NDk2NzI5MgovRmlsdGVyIC9TdGFuZGFy' +
            'ZAovTyA8YjY4NTU5NDVkMjlkY2UwNmYxMzI2OGI5YzU5ZDE0NWU5NGUxZmIxOTdjZDFlZDQ1YzgyNmE5NTA3ZDIyMjRhYT4KL1UgPDkwOTE4ZDgwYWQ5ZTFjNDRkZmY0YjZlYWVjMjgzMjJk' +
            'MjhiZjRlNWU0ZTc1OGE0MTY0MDA0ZTU2ZmZmYTAxMDg+Cj4+CmVuZG9iagp4cmVmCjAgNgowMDAwMDAwMDAwIDY1NTM1IGYgCjAwMDAwMDAwMTUgMDAwMDAgbiAKMDAwMDAwMDA1OSAwMDAw' +
            'MCBuIAowMDAwMDAwMTE4IDAwMDAwIG4gCjAwMDAwMDAxNjcgMDAwMDAgbiAKMDAwMDAwMDI2MSAwMDAwMCBuIAp0cmFpbGVyCjw8Ci9TaXplIDYKL1Jvb3QgMyAwIFIKL0luZm8gMSAwIFIK' +
            'L0lEIFsgPDMwMzkzNTMzMzE2NjYzMzg2MTM3MzAzMTYzMzczMDYyMzc2MzM3MzIzMzMwMzAzNjM4MzUzNjMyMzYzODY0NjM+IDwzMDM5MzUzMzMxNjY2MzM4NjEzNzMwMzE2MzM3MzA2' +
            'MjM3NjMzNzMyMzMzMDMwMzYzODM1MzYzMjM2Mzg2NDYzPiBdCi9FbmNyeXB0IDUgMCBSCj4+CnN0YXJ0eHJlZgo0NzYKJSVFT0YK', Content);
    end;

    local procedure Initialize()
    var
        ActivationId: Guid;
    begin
        Clear(Fake);
        Fake.PrepareCompany();
        Fake.CreateSource(Source);
        Original := Fake.CreateOriginal();
        Fake.AddItem('A', true);
        Fake.SetOriginal('A', Original);
        Dispatcher.SetRunContext(ActivationId, true);
        Stored.Reset();
        Stored.SetRange("Source Id", Source.Id);
        Waiting.Reset();
        Waiting.SetRange("Source Id", Source.Id);
    end;

    local procedure CheckFailureWriterIsolation()
    var
        Second: Record "PA Waiting Item";
    begin
        Initialize();

        // [GIVEN] A fails both preparation and its separate error write. B is valid.
        Fake.SetDocumentFailure('A', true);
        Fake.FailPreparationErrorWrite(Source.Id, 'A', false);
        Fake.AddItem('B', true);
        Commit();

        // [WHEN] Both items are processed in one run.
        BindSubscription(Fake);
        Fake.PrepareOnly(Source);
        UnbindSubscription(Fake);

        // [THEN] A remains eligible and B has both documents.
        Assert.IsTrue(Waiting.FindByItem(Source.Id, 'A'), 'A retained');
        Assert.IsTrue(Second.FindByItem(Source.Id, 'B'), 'B retained');
        Assert.IsTrue(Waiting."Entry No." < Second."Entry No.", 'The failed item came first');
        Assert.AreEqual("PA Preparation State"::New, Waiting."Preparation State", 'A is retryable');
        Assert.AreEqual(0, Waiting.Attempts, 'Failed error write rolled back');
        Assert.AreEqual("PA Preparation State"::Done, Second."Preparation State", 'B completed');
        Assert.AreEqual(2, Stored.Count(), 'Only B saved work items');
        VerifyReleased();
        Assert.IsTrue(Source."Last Preparation Error".Contains(Format(Waiting."Entry No.")), 'Identify the failed waiting item');
        Assert.IsTrue(Source."Last Preparation Error".Contains('Simulated failure writing the preparation error.'), 'Preserve the write error');
        Assert.AreEqual('', Source."Last Retrieval Error", 'Discovery was successful');

        // [WHEN] A recovers on the next run.
        Fake.SetDocumentFailure('A', false);
        Fake.PrepareOnly(Source);

        // [THEN] Neither item was duplicated.
        Assert.AreEqual(4, Stored.Count(), 'Two PDFs per item');
        Assert.AreEqual(3, Fake.DocumentCount(), 'Only A retried');
        VerifyReleased();
        Assert.AreEqual('', Source."Last Preparation Error", 'A clean batch clears the warning');
        Fake.CompleteScenario();
    end;

    local procedure CheckLostActivation()
    var
        Schedule: Record "PA Retrieval Schedule";
    begin
        Initialize();

        // [GIVEN] An independent session ends the activation as A's failure is recorded.
        Schedule."Activation ID" := CreateGuid();
        Schedule."Scheduled Task ID" := Source.Id;
        Schedule.Insert();
        Dispatcher.SetRunContext(Schedule."Activation ID", false);
        Fake.SetDocumentFailure('A', true);
        Fake.EndActivationOnFailureWrite(Source.Id, 'A', Schedule."Activation ID");
        Fake.AddItem('B', true);
        Commit();

        // [WHEN] The failure writer rolls back after the activation has ended.
        BindSubscription(Fake);
        asserterror Dispatcher.RunSource(Source, Fake);
        Assert.ExpectedError('The source run is no longer active');
        Assert.ExpectedErrorCode('Dialog');
        UnbindSubscription(Fake);

        // [THEN] A stale run cannot prepare B or write a source warning.
        Assert.AreEqual(1, Fake.DocumentCount(), 'No later provider calls');
        Assert.IsTrue(Stored.IsEmpty(), 'No later documents');
        VerifyReleased();
        Assert.AreEqual('', Source."Last Preparation Error", 'No writes by the stale owner');
        Fake.CompleteScenario();
    end;

    local procedure CheckSilentPreparation()
    begin
        Initialize();

        // [GIVEN] The provider raises an error without a message.
        Fake.FailDocumentsSilently('A');
        Commit();

        // [WHEN] The failed attempt is recorded.
        Dispatcher.RunSource(Source, Fake);
        Waiting.FindFirst();

        // [THEN] The row carries an explanation and can be retried.
        Assert.AreEqual(1, Waiting.Attempts, 'Attempt recorded');
        Assert.AreEqual('The source item could not be prepared.', Waiting."Last Error", 'Fallback explanation');
        Assert.IsTrue(Stored.IsEmpty(), 'No partial work');
        VerifyReleased();
        Fake.CompleteScenario();
    end;

    local procedure CheckSilentRetry()
    begin
        // [GIVEN] A paused item that cannot record a new failure.
        InitializePausedItem();
        Fake.FailPreparationErrorWrite(Source.Id, 'A', true);
        BindSubscription(Fake);

        // [WHEN] The retry fails without a message.
        asserterror Preparation.RetryProcessing(Waiting."Entry No.", Fake);
        Assert.ExpectedError('The preparation error could not be saved');
        Assert.ExpectedErrorCode('Dialog');
        UnbindSubscription(Fake);

        // [THEN] The original state survives and the claim is released.
        VerifyRecoveryRolledBack();
        Fake.CompleteScenario();
    end;

    local procedure CheckSilentRejection()
    begin
        // [GIVEN] A paused item and a silent failure inserting its rejection.
        InitializePausedItem();
        Fake.FailRejectionSilently(Source.Id);
        BindSubscription(Fake);

        // [WHEN] The rejection cannot be saved.
        asserterror Preparation.RejectItem(Waiting."Entry No.", 'Supervisor decision');
        Assert.ExpectedError('The source item could not be rejected');
        Assert.ExpectedErrorCode('Dialog');
        UnbindSubscription(Fake);

        // [THEN] The original state survives and the claim is released.
        VerifyRecoveryRolledBack();
        Fake.CompleteScenario();
    end;

    local procedure InitializePausedItem()
    begin
        Initialize();
        Fake.SetInvalidItems('A', '');
        Commit();
        Dispatcher.RunSource(Source, Fake);
        Waiting.FindFirst();
    end;

    local procedure OpenPausedEmail(var WorkItems: TestPage "Payables Agent Work Items")
    begin
        WorkItems.OpenView();
        WorkItems.Filter.SetFilter("Source Name", Source.Name);
        Assert.IsTrue(WorkItems.First(), 'Paused email');
        Assert.IsTrue(WorkItems.RetryProcessing.Enabled(), 'Retry available');
        Assert.IsTrue(WorkItems.Reject.Enabled(), 'Reject available');
    end;

    local procedure CheckStaleRetry()
    var
        Schedule: Record "PA Retrieval Schedule";
        FirstPage: TestPage "Payables Agent Work Items";
        SecondPage: TestPage "Payables Agent Work Items";
        ScheduleCount: Integer;
        FindPosition: Integer;
    begin
        Initialize();

        // [GIVEN] Two pages show the same paused email with a locally stored PDF.
        LinkMessage(Original);
        AddInvoice('first.pdf', 'application/pdf', 1);
        Fake.SetInvalidItems('A', '');
        Commit();
        Fake.PrepareOnly(Source);
        ScheduleCount := Schedule.Count();
        FindPosition := Fake.FindPosition();
        OpenPausedEmail(FirstPage);
        OpenPausedEmail(SecondPage);

        // [WHEN] One supervisor retries before the other.
        FirstPage.RetryProcessing.Invoke();
        Assert.IsTrue(FirstPage.First(), 'Replacement row');
        Assert.IsFalse(FirstPage.RetryProcessing.Enabled(), 'No retry after success');
        Assert.IsFalse(FirstPage.Reject.Enabled(), 'No rejection after success');
        asserterror SecondPage.RetryProcessing.Invoke();

        // [THEN] A stale click cannot repeat preparation, retrieval or scheduling.
        Assert.ExpectedError('no longer needs attention');
        Assert.ExpectedErrorCode('Dialog');
        Assert.AreEqual(1, Stored.Count(), 'No duplicate work');
        Stored.FindFirst();
        Waiting.FindFirst();
        VerifyPdf(1, Source.Name);
        Assert.AreEqual(2, Waiting.Attempts, 'Only one retry');
        Assert.AreEqual(FindPosition, Fake.FindPosition(), 'No new discovery');
        Assert.AreEqual(ScheduleCount, Schedule.Count(), 'No new schedule');
        FirstPage.Close();
        SecondPage.Close();
        Fake.CompleteScenario();
    end;

    local procedure CheckPageRejection()
    var
        WorkItems: TestPage "Payables Agent Work Items";
    begin
        // [GIVEN] The receipt for a paused email is still pending.
        Initialize();
        Fake.SetReceiptFailure('A', true);
        Fake.SetInvalidItems('A', '');
        Commit();
        Fake.PrepareOnly(Source);
        OpenPausedEmail(WorkItems);

        // [WHEN] A supervisor confirms rejection.
        WorkItems.Reject.Invoke();
        WorkItems.Close();

        // [THEN] Preparation ends without changing the receipt or creating a task.
        Waiting.FindFirst();
        Assert.AreEqual("PA Preparation State"::Done, Waiting."Preparation State", 'Preparation finished');
        Assert.AreEqual("PA Receipt State"::Pending, Waiting."Receipt State", 'Receipt still pending');
        Assert.AreEqual(1, Stored.Count(), 'One rejection');
        Stored.FindFirst();
        VerifyFileRejection('', 'supervisor');
        Fake.CompleteScenario();
    end;

    local procedure VerifyRecoveryRolledBack()
    begin
        Waiting.FindFirst();
        Assert.AreEqual("PA Preparation State"::NeedsAttention, Waiting."Preparation State", 'Still paused');
        Assert.AreEqual(1, Waiting.Attempts, 'No failed writes survived');
        Assert.IsTrue(Stored.IsEmpty(), 'No rejected work item');
        VerifyReleased();
    end;

    local procedure CheckSecondPdfFailure()
    var
        FirstId: Guid;
        SecondId: Guid;
        IntakeName: Text;
    begin
        Initialize();

        // [GIVEN] A storage error after the second work item has been inserted.
        Fake.FailSecondPdf(Source.Id);
        Commit();
        BindSubscription(Fake);
        Dispatcher.RunSource(Source, Fake);
        UnbindSubscription(Fake);
        Waiting.FindFirst();
        Assert.AreEqual(0, Stored.Count(), 'All or none');
        Assert.AreEqual(1, Waiting.Attempts, 'One failed attempt');
        Assert.AreEqual('Simulated second PDF failure.', Waiting."Last Error", 'Storage failure recorded');
        Assert.AreEqual("PA Preparation State"::New, Waiting."Preparation State", 'Eligible for retry');

        // [WHEN] The source is renamed before retry and both PDFs use the same display name.
        Source.Get(Source.Id);
        IntakeName := Source.Name;
        Source.Name := 'Renamed after discovery';
        Source.Modify(true);
        Commit();
        Fake.UseSameFileName(true);
        Fake.PrepareOnly(Source);
        Waiting.FindFirst();
        Assert.AreEqual(2, Stored.Count(), 'Both PDFs saved once');
        Stored.FindFirst();
        FirstId := Stored.SystemId;
        VerifyPdf(1, IntakeName);
        Stored.Next();
        SecondId := Stored.SystemId;
        VerifyPdf(2, IntakeName);
        Fake.PrepareOnly(Source);

        // [THEN] Further runs keep the same records and never repeat preparation.
        Assert.AreEqual(2, Stored.Count(), 'No duplicates');
        Assert.IsTrue(Stored.GetBySystemId(FirstId), 'First work item retained');
        Assert.IsTrue(Stored.GetBySystemId(SecondId), 'Second work item retained');
        Assert.AreEqual(2, Fake.DocumentCount(), 'One call for each attempt');
        Assert.AreEqual("PA Preparation State"::Done, Waiting."Preparation State", 'Done with both PDFs');
        Assert.AreNotEqual(0DT, Waiting."Completed At", 'Completion time recorded');
        Assert.AreEqual('', Waiting."Last Error", 'Error cleared');
        Fake.CompleteScenario();
    end;

    local procedure VerifyPdf(PdfNo: Integer; IntakeName: Text)
    var
        Actual: Codeunit "Temp Blob";
        Expected: Codeunit "Temp Blob";
        Base64: Codeunit "Base64 Convert";
        ActualStream: InStream;
        ExpectedStream: InStream;
    begin
        Assert.AreEqual('first.pdf', Stored."File Name", 'Duplicate display name');
        Assert.AreEqual(IntakeName, Stored."Source Name", 'Source name at discovery');
        Assert.AreEqual(Waiting."Item Id", Stored."Source Item Id", 'Source item');
        Assert.AreEqual(Original, Stored."Linked Record", 'Shared original');
        Assert.AreEqual('supplier@example.com', Stored."Sender Address", 'Sender address');
        Assert.AreEqual('Supplier', Stored."Sender Name", 'Sender name');
        Assert.AreEqual('A', Stored.Subject, 'Subject');
        Assert.AreEqual(Waiting."Received At", Stored."Received At", 'Received time');
        Assert.AreEqual("PA Work Item Admission Status"::Received, Stored."Admission Status", 'Awaiting admission');
        Fake.CreatePdf(Expected, PdfNo);
        Stored.GetFileContent(Actual);
        Expected.CreateInStream(ExpectedStream);
        Actual.CreateInStream(ActualStream);
        Assert.AreEqual(Base64.ToBase64(ExpectedStream), Base64.ToBase64(ActualStream), 'Complete PDF');
    end;

    local procedure CheckInvalidOutput()
    var
        Inbox: Record "Email Inbox";
    begin
        Initialize();

        // [GIVEN] A has no result, B combines a PDF and a whole rejection, C has valid mixed files.
        Fake.AddItem('B', true);
        Fake.AddItem('C', true);
        Fake.AddItem('D', false);
        Fake.SetInvalidItems('A', 'B');
        Fake.IncludeFileRejection('C');
        Commit();

        // [WHEN] All four candidates are processed together.
        Fake.PrepareOnly(Source);
        Waiting.SetRange("Preparation State", "PA Preparation State"::NeedsAttention);

        // [THEN] Only C's three file results and D's whole rejection survive.
        Assert.AreEqual(2, Waiting.Count(), 'Two invalid items paused immediately');
        Waiting.FindSet();
        repeat
            Assert.AreEqual(1, Waiting.Attempts, 'One attempt before pause');
            Assert.AreNotEqual('', Waiting."Last Error", 'Reason retained');
            Assert.AreEqual(0DT, Waiting."Completed At", 'Not completed');
        until Waiting.Next() = 0;
        Assert.IsTrue(Inbox.Get(Original), 'Local original retained');
        Assert.AreEqual(4, Stored.Count(), 'No partial work items for A or B');
        Stored.SetRange("Item Id Prefix", 'C');
        Assert.AreEqual(3, Stored.Count(), 'Two PDFs and a file rejection');
        Stored.SetRange("Admission Status", "PA Work Item Admission Status"::Rejected);
        Stored.FindFirst();
        Assert.AreEqual('damaged.pdf', Stored."File Name", 'Rejected filename');
        Assert.AreEqual('Damaged PDF', Stored."Rejection Reason", 'File rejection reason');
        Stored.SetRange("Item Id Prefix", 'D');
        Assert.AreEqual(1, Stored.Count(), 'One whole-item rejection');
        Stored.FindFirst();
        Assert.AreEqual('No PDF attachment', Stored."Rejection Reason", 'Whole-item rejection reason');
        Assert.IsFalse(Stored."File Content".HasValue(), 'Rejection has no PDF');
        Assert.AreEqual(0, Stored."Agent Task ID", 'No task');
        Fake.CompleteScenario();
    end;

    local procedure CheckDiscoveryFailure()
    begin
        Initialize();

        // [GIVEN] A is already stored and awaiting a second preparation attempt.
        Fake.SetDocumentFailure('A', true);
        Commit();
        Dispatcher.RunSource(Source, Fake);
        Waiting.FindFirst();
        Assert.AreEqual(1, Waiting.Attempts, 'First attempt failed');

        // [WHEN] Discovery fails while the stored original becomes readable.
        Fake.SetDiscoveryFailure(true);
        Fake.SetDocumentFailure('A', false);
        Fake.PrepareOnly(Source);
        Source.Get(Source.Id);
        Waiting.FindFirst();

        // [THEN] The source error remains independent of successful preparation.
        Assert.AreEqual('Simulated discovery failure.', Source."Last Retrieval Error", 'Retrieval failure');
        Assert.AreEqual("PA Preparation State"::Done, Waiting."Preparation State", 'Saved item advanced');
        Assert.AreEqual(2, Stored.Count(), 'Prepared documents');
        Fake.CompleteScenario();
    end;

    local procedure CheckThreeFailures()
    begin
        Initialize();

        // [GIVEN] A cannot be tagged or prepared.
        Fake.SetReceiptFailure('A', true);
        Fake.SetDocumentFailure('A', true);
        Commit();

        // [WHEN] Run three times and then run again with the item paused.
        RunAndVerifyAttempt(1, "PA Preparation State"::New);
        RunAndVerifyAttempt(2, "PA Preparation State"::New);
        RunAndVerifyAttempt(3, "PA Preparation State"::NeedsAttention);
        RunAndVerifyAttempt(3, "PA Preparation State"::NeedsAttention);

        // [THEN] Receipts continue while preparation remains paused.
        Assert.AreEqual(4, Fake.ReceiptCount(), 'Receipts retried independently');
        Assert.AreEqual(3, Fake.DocumentCount(), 'No fourth automatic attempt');
        Assert.IsTrue(Stored.IsEmpty(), 'No partial results');
        Fake.CompleteScenario();
    end;

    local procedure CheckExplicitRetry()
    var
        FindPosition: Integer;
        ReceiptCount: Integer;
    begin
        Initialize();

        // [GIVEN] A is paused under Manual retrieval and B has not been retrieved.
        Source."Retrieval Interval" := "PA Retrieval Interval"::Manual;
        Source.Modify(true);
        Fake.SetReceiptFailure('A', true);
        Fake.SetDocumentFailure('A', true);
        Commit();
        RunAndVerifyAttempt(1, "PA Preparation State"::New);
        RunAndVerifyAttempt(2, "PA Preparation State"::New);
        RunAndVerifyAttempt(3, "PA Preparation State"::NeedsAttention);
        Fake.AddItem('B', false);
        FindPosition := Fake.FindPosition();
        ReceiptCount := Fake.ReceiptCount();

        // [WHEN] The first explicit retry fails, then a second one succeeds.
        Preparation.RetryProcessing(Waiting."Entry No.", Fake);
        Waiting.FindFirst();
        Assert.AreEqual(4, Waiting.Attempts, 'One failed retry');
        Assert.AreEqual("PA Preparation State"::NeedsAttention, Waiting."Preparation State", 'Still paused');
        Assert.AreEqual('Preparation failed for A.', Waiting."Last Error", 'Latest failure retained');
        Assert.IsTrue(Stored.IsEmpty(), 'No partial work');
        Fake.SetDocumentFailure('A', false);
        Preparation.RetryProcessing(Waiting."Entry No.", Fake);
        Waiting.FindFirst();

        // [THEN] A is done once; no mailbox operation or extra receipt was attempted.
        Assert.AreEqual(5, Fake.DocumentCount(), 'Exactly one call per click');
        Assert.AreEqual(2, Stored.Count(), 'Two recovered documents');
        Assert.AreEqual("PA Preparation State"::Done, Waiting."Preparation State", 'Recovered');
        Assert.AreEqual(FindPosition, Fake.FindPosition(), 'No discovery');
        Assert.AreEqual(ReceiptCount, Fake.ReceiptCount(), 'No receipt processing');
        Assert.AreEqual(1, Waiting.Count(), 'No second item fetched');
        asserterror Preparation.RetryProcessing(Waiting."Entry No.", Fake);
        Assert.ExpectedError('no longer needs attention');
        Assert.ExpectedErrorCode('Dialog');
        Assert.AreEqual(2, Stored.Count(), 'Stale retry cannot duplicate the documents');
        VerifyReleased();
        Fake.CompleteScenario();
    end;

    local procedure CheckSupervisorRejection(FailReceipt: Boolean; ReceiptState: Enum "PA Receipt State")
    var
        Inbox: Record "Email Inbox";
        FindPosition: Integer;
    begin
        Initialize();

        // [GIVEN] One paused email, with either a confirmed or a pending receipt.
        Fake.SetReceiptFailure('A', FailReceipt);
        Fake.SetInvalidItems('A', '');
        Commit();
        Dispatcher.RunSource(Source, Fake);
        Waiting.FindFirst();
        FindPosition := Fake.FindPosition();

        // [WHEN] Reject the saved item without retrieving it again.
        Preparation.RejectItem(Waiting."Entry No.", 'Supervisor rejected the stored item.');
        Waiting.FindFirst();
        Stored.FindFirst();

        // [THEN] A rejection preserves the original's identity, metadata and independent receipt state.
        Assert.AreEqual(1, Stored.Count(), 'Single visible rejection');
        Assert.AreEqual("PA Work Item Admission Status"::Rejected, Stored."Admission Status", 'Rejected');
        Assert.AreEqual('Supervisor rejected the stored item.', Stored."Rejection Reason", 'Supervisor reason');
        Assert.AreEqual('supplier@example.com', Stored."Sender Address", 'Saved address');
        Assert.AreEqual('A', Stored.Subject, 'Saved subject');
        Assert.AreEqual(Original, Stored."Linked Record", 'Original link');
        Assert.AreEqual(0, Stored."Agent Task ID", 'No task');
        Assert.AreEqual(ReceiptState, Waiting."Receipt State", 'Receipt unchanged');
        Assert.AreEqual("PA Preparation State"::Done, Waiting."Preparation State", 'Preparation finished');
        Assert.AreEqual(FindPosition, Fake.FindPosition(), 'No discovery');
        Assert.AreEqual(1, Fake.DocumentCount(), 'Reject did not call the provider');
        Assert.AreEqual(FailReceipt, Inbox.Get(Original), 'Only pending receipts protect the rejected original');
        asserterror Preparation.RejectItem(Waiting."Entry No.", 'Duplicate');
        Assert.ExpectedError('no longer needs attention');
        Assert.ExpectedErrorCode('Dialog');
        Assert.AreEqual(1, Stored.Count(), 'No duplicate rejection');
        VerifyReleased();
        Fake.CompleteScenario();
    end;

    local procedure VerifyReleased()
    begin
        Source.Get(Source.Id);
        Assert.IsTrue(IsNullGuid(Source."Run ID"), 'Recovery released the reservation');
    end;

    local procedure RunAndVerifyAttempt(ExpectedAttempts: Integer; State: Enum "PA Preparation State")
    begin
        Dispatcher.RunSource(Source, Fake);
        Waiting.FindFirst();
        Assert.AreEqual(ExpectedAttempts, Waiting.Attempts, 'Preparation attempts');
        Assert.AreEqual(State, Waiting."Preparation State", 'Preparation state');
        Assert.AreEqual('Preparation failed for A.', Waiting."Last Error", 'Preparation error');
        Assert.AreEqual("PA Receipt State"::Pending, Waiting."Receipt State", 'Receipt still pending');
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Email Message", 'OnGetAttachmentContent', '', false, false)]
    local procedure FailAttachmentRead()
    begin
        Error('Attachment read timed out.');
    end;

    [ConfirmHandler]
    procedure ConfirmRejection(Question: Text[1024]; var Reply: Boolean)
    begin
        Reply := true;
    end;

    [PageHandler]
    procedure ReviewStoredEmail(var Review: TestPage "PA Email Review")
    begin
        LibraryVariableStorage.Enqueue(Review.EmailBody.Value());
        Review.Close();
    end;
#endif
}
