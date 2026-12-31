// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace System.Test.Agents.PayablesAgent;

using Microsoft.Agent.PayablesAgent;
using System.Email;
using System.Text;
using System.Utilities;

codeunit 134431 "PA Source Discovery Tests"
{
    Subtype = Test;
    TestType = IntegrationTest;
    TestPermissions = Disabled;
    RequiredTestIsolation = Disabled;
    TestHttpRequestPolicy = BlockOutboundRequests;
    Access = Internal;

    var
        Source: Record "PA Source Setup";
        Dispatcher: Codeunit "PA Source Dispatcher";
        Fake: Codeunit "PA Fake Source";
        Assert: Codeunit Assert;
        BackgroundSessions: Codeunit "Background Sessions Test Lib";
        GraphMessages: JsonArray;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure RollingLimitsArePerSource()
    var
        Waiting: Record "PA Waiting Item";
        Discovery: Codeunit "PA Source Discovery";
        AtTime: DateTime;
        Index: Integer;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 659512] FIND-04, FIND-05 Count first intakes, not receipt-only rows or another mailbox.
        AtTime := CurrentDateTime();

        // [GIVEN] Ninety-eight completed emails, one receipt-only row and 499 attachments.
        Fake.CreateSource(Source);
        Waiting."Source Id" := Source.Id;
        Waiting."Preparation State" := "PA Preparation State"::Done;
        Waiting."Item Id" := 'receipt-only';
        Waiting.Insert(true);
        Waiting."First Intake At" := AtTime;
        for Index := 1 to 98 do begin
            Waiting."Entry No." := 0;
            Waiting."Item Id" := Format(Index);
            Waiting.Insert(true);
        end;
        Waiting."Attachment Count" := 499;
        Waiting.Modify();

        // [WHEN] The next request is sized and three more attachments arrive.
        Assert.AreEqual(2, Discovery.GetRemainingItemLimit(Source.Id, AtTime), 'Remaining emails');
        Assert.AreEqual(50, Discovery.GetRemainingItemLimit(CreateGuid(), AtTime), 'Another source');
        Waiting."Entry No." := 0;
        Waiting."Item Id" := '99';
        Waiting."Attachment Count" := 3;
        Waiting.Insert(true);

        // [THEN] The next request is suppressed until the rolling day ends.
        Assert.AreEqual(0, Discovery.GetRemainingItemLimit(Source.Id, AtTime), '502 attachments');
        Waiting."Attachment Count" := 1;
        Waiting.Modify();
        Assert.AreEqual(0, Discovery.GetRemainingItemLimit(Source.Id, AtTime), '500 attachments');
        Waiting."Attachment Count" := 0;
        Waiting.Modify();
        Waiting."Entry No." := 0;
        Waiting."Item Id" := '100';
        Waiting.Insert(true);
        Assert.AreEqual(0, Discovery.GetRemainingItemLimit(Source.Id, AtTime), '100 emails');
        Assert.AreEqual(50, Discovery.GetRemainingItemLimit(Source.Id, AtTime + 86400000), 'Exactly 24 hours later');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    [HandlerFunctions('CaseOnlyMessagesHandler')]
    procedure ConnectorPreservesCaseOnlyIds()
    var
        Account: Record "Email - Outlook Account";
        Inbox: Record "Email Inbox";
        TempFilters: Record "Email Retrieval Filters" temporary;
        SkipTokenRequest: Codeunit "Skip Outlook API Token Request";
        Email: Codeunit Email;
        FirstId: BigInteger;
        SecondId: BigInteger;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 659512] FIND-03 The Microsoft 365 connector must preserve case before PA checks for duplicates.
        Clear(GraphMessages);

        // [GIVEN] Two distinct invoices with case-only differences in their Graph IDs.
        Account.Id := CreateGuid();
        Account.Name := 'PA connector test';
        Account."Email Address" := LowerCase(DelChr(Format(Account.Id), '=', '{}-')) + '@example.com';
        Account."Outlook API Email Connector" := "Email Connector"::"Microsoft 365";
        Account.Insert();
        BindSubscription(SkipTokenRequest);
        SkipTokenRequest.SetSkipTokenRequest(true);
        AddGraphInvoice('PA-ABC', 1);
        AddGraphInvoice('PA-AbC', 2);
        TempFilters."Load Attachments" := true;
        TempFilters."Max No. of Emails" := 2;
        TempFilters."Folder Id" := 'inbox';

        // [WHEN] The connector stores both messages.
        Email.RetrieveEmails(Account.Id, Account."Outlook API Email Connector", Inbox, TempFilters);

        // [THEN] The two originals have different IDs and bytes. Replay reuses each original.
        FirstId := VerifyConnectorInvoice(Account.Id, 'PA-ABC', 1);
        SecondId := VerifyConnectorInvoice(Account.Id, 'PA-AbC', 2);
        Assert.AreNotEqual(FirstId, SecondId, 'Distinct inbox records');
        Clear(Inbox);
        Email.RetrieveEmails(Account.Id, Account."Outlook API Email Connector", Inbox, TempFilters);
        Assert.AreEqual(FirstId, VerifyConnectorInvoice(Account.Id, 'PA-ABC', 1), 'First original on replay');
        Assert.AreEqual(SecondId, VerifyConnectorInvoice(Account.Id, 'PA-AbC', 2), 'Second original on replay');
    end;

#if not CLEAN30
    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure InboxLocationRace()
    var
        Failure: Text;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 659512] SRC-03 Two independent sessions save blank and localized Inbox for disabled drafts.
        asserterror CheckLocationRace('', 'localized-inbox-id');
        Failure := Fake.CleanupScenario();
        Commit();
        Assert.AreEqual('', Failure, 'Blank first');
        asserterror CheckLocationRace('localized-inbox-id', '');
        Failure := Fake.CleanupScenario();
        Commit();
        Assert.AreEqual('', Failure, 'Explicit first');
    end;

    local procedure CheckLocationRace(FirstFolder: Text[2048]; SecondFolder: Text[2048])
    var
        Other: Record "PA Source Setup";
        Worker: Record "PA Source Session";
        Location: Record "PA Outlook Setup";
        FirstSession: Integer;
        SecondSession: Integer;
    begin
        Initialize();

        // [GIVEN] Two disabled sources and the same verified Inbox identity.
        Fake.CreateSource(Other);
        Source.Enabled := false;
        Source.Modify(true);
        Other.Enabled := false;
        Other.Modify(true);
        Worker."Run Id" := CreateGuid();
        Worker.Operation := Worker.Operation::SaveLocation;
        Worker.Worker := 1;
        Worker."Source Id" := Source.Id;
        Worker."Item Id" := FirstFolder;
        Worker.Insert();
        Worker.Worker := 2;
        Worker."Source Id" := Other.Id;
        Worker."Item Id" := SecondFolder;
        Worker.Insert();
        Commit();

        // [WHEN] Each worker waits for the other before saving.
        Worker.Get(Worker."Run Id", 1);
        FirstSession := Worker.StartWorker();
        Worker.Get(Worker."Run Id", 2);
        SecondSession := Worker.StartWorker();
        BackgroundSessions.WaitEnd(FirstSession, true);
        BackgroundSessions.WaitEnd(SecondSession, true);
        SelectLatestVersion();

        // [THEN] Both workers reached the barrier, but only one reserved the location.
        Worker.Get(Worker."Run Id", 1);
        Assert.IsTrue(Worker.Ready, 'First worker');
        Worker.Get(Worker."Run Id", 2);
        Assert.IsTrue(Worker.Ready, 'Second worker');
        Location.SetRange("Email Account Id", Worker."Run Id");
        Assert.AreEqual(1, Location.Count(), 'One normalized location');
        Fake.CompleteScenario();
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure FailureRemovesOnlyOwnedFixtures()
    var
        Other: Record "PA Source Setup";
        Observation: Record "PA Source Session";
        OtherFake: Codeunit "PA Fake Source";
        OriginalLink: RecordId;
        SourceId: Guid;
        Failure: Text;
        SourceLeft: Boolean;
        ObservationLeft: Boolean;
        OtherSurvived: Boolean;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] TXN-02 Cleanup after a committed failure must spare a different run.
        Initialize();
        SourceId := Source.Id;

        // [GIVEN] Two independently owned sources and a committed observer.
        OtherFake.CreateSource(Other);
        OriginalLink := Fake.CreateOriginal();
        Fake.AddItem('A', true);
        Fake.SetOriginal('A', OriginalLink);
        Commit();

        // [WHEN] An assertion fails before normal teardown.
        asserterror
        begin
            Fake.PrepareOnly(Source);
            Observation.Observe(SourceId);
            Error('Interrupted source test.');
        end;
        Failure := Fake.CleanupScenario();
        SourceLeft := Source.Get(SourceId);
        OtherSurvived := Other.Get(Other.Id);
        Observation.SetRange("Source Id", SourceId);
        ObservationLeft := not Observation.IsEmpty();
        OtherFake.RestoreCompany();
        Commit();

        // [THEN] The failed run left no source behind.
        Assert.IsTrue(Failure.StartsWith('Interrupted source test.'), 'Preserve the original failure');
        Assert.IsFalse(SourceLeft, 'Committed fixture survived teardown');
        Assert.IsFalse(ObservationLeft, 'Observer survived teardown');
        Assert.IsTrue(OtherSurvived, 'Unrelated source must survive teardown');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure EligibilityIgnoresUncommittedChanges()
    var
        Failure: Text;
    begin
        asserterror CheckUncommittedChanges();
        Failure := Fake.CleanupScenario();
        Commit();
        Assert.AreEqual('', Failure, 'Committed eligibility');
    end;

    local procedure CheckUncommittedChanges()
    var
        Editor: Record "PA Source Session";
        RunManagement: Codeunit "PA Source Run Management";
        SessionNo: Integer;
        ActivationId: Guid;
        VersionAllowed: Boolean;
        AgentAllowed: Boolean;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] TXN-02 Only committed version and agent settings may determine eligibility.
        Initialize();

        // [GIVEN] An independent session rolls back its change to the version.
        Editor."Run Id" := CreateGuid();
        Editor."Source Id" := Source.Id;
        Editor.Operation := Editor.Operation::RollbackVersion;
        Editor.Insert();
        Commit();
        SessionNo := Editor.StartWorker();
        Editor.WaitForReady(0);
        VersionAllowed := RunManagement.TryAcquireRun(Source.Id, ActivationId, true);
        RunManagement.ReleaseRun();
        BackgroundSessions.WaitEnd(SessionNo, true);

        // [WHEN] Another session rolls back its change to the configured agent.
        Editor.Get(Editor."Run Id", 0);
        Editor.Operation := Editor.Operation::RollbackAgent;
        Editor.Modify();
        Commit();
        SessionNo := Editor.StartWorker();
        Editor.WaitForReady(0);
        AgentAllowed := RunManagement.TryAcquireRun(Source.Id, ActivationId, true);
        RunManagement.ReleaseRun();
        BackgroundSessions.WaitEnd(SessionNo, true);
        // [THEN] Neither uncommitted edit stopped the run.
        Assert.IsTrue(VersionAllowed, 'Uncommitted version affected eligibility');
        Assert.IsTrue(AgentAllowed, 'Uncommitted agent association affected eligibility');
        Fake.CompleteScenario();
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure EndedActivationRollsBackDiscoveryBatch()
    var
        Failure: Text;
    begin
        asserterror CheckEndedActivation();
        Failure := Fake.CleanupScenario();
        Commit();
        Assert.AreEqual('', Failure, 'Activation ended during discovery');
    end;

    local procedure CheckEndedActivation()
    var
        Schedule: Record "PA Retrieval Schedule";
        Waiting: Record "PA Waiting Item";
        Ended: Boolean;
        RowCount: Integer;
        Failure: Text;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] TXN-02 End the activation from another session after the first waiting insert.
        Initialize();

        // [GIVEN] A scheduled discovery of two items.
        Schedule."Activation ID" := CreateGuid();
        Schedule."Scheduled Task ID" := Source.Id;
        Schedule.Insert();
        Dispatcher.SetRunContext(Schedule."Activation ID", false);
        Fake.AddItem('A', true);
        Fake.AddItem('B', false);
        Fake.EndActivationOnInsert(Source.Id, Schedule."Activation ID");
        Commit();

        // [WHEN] Activation ends while discovery is writing the batch.
        BindSubscription(Fake);
        asserterror
        begin
            Dispatcher.RunSource(Source, Fake);
            Error('The stale run did not stop.');
        end;
        Failure := GetLastErrorText();
        UnbindSubscription(Fake);
        SelectLatestVersion();
        Ended := not Schedule.Get(Schedule."Activation ID");
        Waiting.SetRange("Source Id", Source.Id);
        RowCount := Waiting.Count();
        Source.Get(Source.Id);
        // [THEN] No part of the batch or its claim remains.
        Assert.IsTrue(Ended, 'Independent session ended the activation');
        Assert.AreEqual('The source run is no longer active.', Failure, 'Stop the stale worker');
        Assert.AreEqual(0, RowCount, 'Stale batch was committed');
        Assert.IsTrue(IsNullGuid(Source."Run ID"), 'Reservation released');
        Assert.AreEqual(0, Fake.ReceiptCount(), 'No stale receipt');
        Fake.CompleteScenario();
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure DiscoveryRollbackPreservesStartDate()
    var
        Failure: Text;
    begin
        asserterror CheckDiscoveryRollback();
        Failure := Fake.CleanupScenario();
        Commit();
        Assert.AreEqual('', Failure, 'Discovery rollback');
    end;

    local procedure CheckDiscoveryRollback()
    var
        Waiting: Record "PA Waiting Item";
        Observation: Record "PA Source Session";
        FirstRequest: Record "PA Source Session";
        OriginalLink: RecordId;
        OriginalStart: DateTime;
        CountAfterFailure: Integer;
        TagsBeforeCommit: Integer;
        Failure: Text;
        Saved: Boolean;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] TXN-02 The first retrieval date survives rollback of the waiting-list transaction.
        Initialize();

        // [GIVEN] Fail after the waiting row is inserted, before its transaction commits.
        OriginalLink := Fake.CreateOriginal();
        Fake.AddItem('A', true);
        Fake.SetOriginal('A', OriginalLink);
        Fake.FailWaitingInsert(Source.Id);
        Commit();

        // [WHEN] A separate session reads the date and waiting list before retry.
        BindSubscription(Fake);
        Dispatcher.RunSource(Source, Fake);
        UnbindSubscription(Fake);
        FirstRequest := Fake.GetFirstRequest();
        Source.Get(Source.Id);
        Failure := Source."Last Retrieval Error";
        Observation.Observe(Source.Id);
        OriginalStart := Observation."Start Date";
        CountAfterFailure := Observation."Waiting Count";
        TagsBeforeCommit := Fake.ReceiptCount();
        Sleep(50);
        Fake.PrepareOnly(Source);
        Source.Get(Source.Id);
        Waiting.SetRange("Source Id", Source.Id);
        Saved := Waiting.FindFirst();

        // [THEN] Recovery uses the original floor and saves one copy before the first receipt.
        Assert.AreNotEqual(0DT, OriginalStart, 'First run committed the start date');
        Assert.AreEqual(OriginalStart, FirstRequest."Start Date", 'Date was durable before the first provider request');
        Assert.IsFalse(IsNullGuid(FirstRequest."Owner Run Id"), 'Reservation visible during discovery');
        Assert.AreEqual(ServiceInstanceId(), FirstRequest."Owner Server Id", 'Owning server');
        Assert.AreEqual(SessionId(), FirstRequest."Owner Session Id", 'Owning session');
        Assert.IsFalse(IsNullGuid(FirstRequest."Owner Session Unique Id"), 'Owning session start identity');
        Assert.IsTrue(IsNullGuid(Observation."Owner Run Id"), 'Failed run released the claim');
        Assert.AreEqual('Simulated waiting insert failure.', Failure, 'The failure was recorded separately');
        Assert.AreEqual(0, CountAfterFailure, 'No uncommitted row survived');
        Assert.AreEqual(0, TagsBeforeCommit, 'Not durable');
        Assert.AreEqual(OriginalStart, Fake.LastStartDate(), 'Retry floor');
        Assert.AreEqual(OriginalStart, Source."Start Date", 'Stable floor');
        Assert.AreEqual('', Source."Last Retrieval Error", 'Successful discovery clears the error');
        Assert.IsTrue(Saved, 'Retry saved the original item');
        Assert.AreEqual('A', Waiting."Item Id", 'Original email retrieved');
        Assert.AreEqual(OriginalLink, Waiting."Linked Record", 'Original link');
        Assert.AreEqual(Source.Name, Waiting."Source Name", 'Source snapshot');
        Assert.AreEqual('supplier@example.com', Waiting."Sender Address", 'Sender snapshot');
        Assert.AreEqual(2, Waiting."Attachment Count", 'Attachment snapshot');
        Assert.IsTrue(IsNullGuid(Source."Run ID"), 'Successful run released the claim');
        Assert.AreEqual(1, Fake.ReceiptCount(), 'One receipt');
        Fake.CompleteScenario();
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure StaleRunCannotReleaseAnotherClaim()
    var
        Failure: Text;
    begin
        asserterror CheckStaleRun();
        Failure := Fake.CleanupScenario();
        Commit();
        Assert.AreEqual('', Failure, 'Stale reservation');
    end;

    local procedure CheckStaleRun()
    var
        Owner: Codeunit "PA Source Run Management";
        Competitor: Codeunit "PA Source Run Management";
        ActivationId: Guid;
        SuccessorId: Guid;
        RemainingId: Guid;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] TXN-03 A competing run cannot claim the same source or release a successor.
        Initialize();

        // [GIVEN] The original run has a committed reservation.
        Commit();
        Assert.IsTrue(Owner.TryAcquireRun(Source.Id, ActivationId, true), 'Initial claim');
        asserterror Competitor.TryAcquireRun(Source.Id, ActivationId, true);
        Assert.ExpectedError('Retrieval is already running');
        Assert.ExpectedErrorCode('Dialog');

        // [WHEN] The reservation changes before the original worker resumes.
        Source.Get(Source.Id);
        SuccessorId := CreateGuid();
        Source."Run ID" := SuccessorId;
        Source.Modify(true);
        Commit();
        asserterror Owner.CheckOwnership();
        Assert.ExpectedError('The source run is no longer active');
        Assert.ExpectedErrorCode('Dialog');
        Owner.ReleaseRun();
        Source.Get(Source.Id);
        RemainingId := Source."Run ID";

        // [THEN] The old token cannot clear the new reservation.
        Assert.AreEqual(SuccessorId, RemainingId, 'Successor still owns the run');
        Fake.CompleteScenario();
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure OpaqueIdsRemainDistinct()
    var
        Failure: Text;
    begin
        asserterror CheckOpaqueIds();
        Failure := Fake.CleanupScenario();
        Commit();
        Assert.AreEqual('', Failure, 'Opaque IDs');
    end;

    local procedure CheckOpaqueIds()
    var
        OtherSource: Record "PA Source Setup";
        Waiting: Record "PA Waiting Item";
        FirstId: Text[2048];
        LastByteId: Text[2048];
        CaseId: Text[2048];
        Before: List of [Guid];
        After: List of [Guid];
        OtherCount: Integer;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] FIND-03 Identity includes the source and every character of the external ID.
        Initialize();

        // [GIVEN] Three full-length IDs share an indexed prefix.
        Fake.CreateSource(OtherSource);
        FirstId := PadStr('A', 2048, 'x');
        LastByteId := CopyStr(FirstId, 1, 2047) + 'y';
        CaseId := CopyStr(FirstId, 1, 2047) + 'X';
        AddIdentifiers(FirstId, LastByteId, CaseId);
        Commit();
        Fake.PrepareOnly(Source);
        CollectIdentities(Before);

        // [WHEN] Replay all three, then repeat one for another source.
        AddIdentifiers(FirstId, LastByteId, CaseId);
        Fake.PrepareOnly(Source);
        CollectIdentities(After);
        Fake.AddItem(FirstId, true);
        Fake.PrepareOnly(OtherSource);
        Waiting.SetRange("Source Id", OtherSource.Id);
        OtherCount := Waiting.Count();

        // [THEN] Replays never replace the original entries.
        Assert.AreEqual(3, Before.Count(), 'Distinct by case and last character');
        Assert.AreEqual(3, After.Count(), 'No duplicate intake');
        Assert.AreEqual(Before.Get(1), After.Get(1), 'First entry');
        Assert.AreEqual(Before.Get(2), After.Get(2), 'Second entry');
        Assert.AreEqual(Before.Get(3), After.Get(3), 'Third entry');
        Assert.AreEqual(1, OtherCount, 'Independent mailbox');
        Fake.CompleteScenario();
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure HistoryPreventsRepeatIntake()
    var
        Failure: Text;
    begin
        asserterror CheckHistory();
        Failure := Fake.CleanupScenario();
        Commit();
        Assert.AreEqual('', Failure, 'History lookup');
    end;

    local procedure CheckHistory()
    var
        History: Record "Payables Agent Work Item";
        Waiting: Record "PA Waiting Item";
        Replayed: Record "PA Waiting Item";
        Different: Record "PA Waiting Item";
        OriginalId: Text[2048];
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] FIND-03 History without a waiting row prevents new intake only for an exact ID.
        Initialize();

        // [GIVEN] One completed item's waiting row has expired.
        OriginalId := PadStr('Original', 2048, 'x');
        History."Source Id" := Source.Id;
        History."Source Type" := Source.Type;
        History."Source Item Id" := OriginalId;
        History.Insert(true);
        Commit();

        // [WHEN] Rediscover that ID and a case-only variation after the lookup prefix.
        Fake.AddItem(OriginalId, true);
        Fake.AddItem(CopyStr(OriginalId, 1, 2047) + 'X', true);
        Fake.PrepareOnly(Source);
        Waiting.SetRange("Source Id", Source.Id);
        Assert.AreEqual(2, Waiting.Count(), 'One receipt-only item and one new item');
        Assert.IsTrue(Replayed.FindByItem(Source.Id, OriginalId), 'Original found');
        Assert.IsTrue(Different.FindByItem(Source.Id, CopyStr(OriginalId, 1, 2047) + 'X'), 'Case variation found');

        // [THEN] Only the case variation consumes an intake.
        Assert.AreEqual(OriginalId, Replayed."Item Id", 'Full historical identity');
        Assert.AreEqual("PA Preparation State"::Done, Replayed."Preparation State", 'No repeat preparation');
        Assert.AreEqual(1, Fake.DocumentCount(), 'Only the case variation is prepared');
        Assert.AreEqual(0DT, Replayed."First Intake At", 'Receipt only');
        Assert.AreEqual("PA Receipt State"::Confirmed, Replayed."Receipt State", 'Retagged');
        Assert.AreNotEqual(0DT, Different."First Intake At", 'New item');
        Assert.AreNotEqual(OriginalId, Different."Item Id", 'Distinct ID');
        Fake.CompleteScenario();
    end;

    local procedure Initialize()
    var
        ActivationId: Guid;
    begin
        Clear(Fake);
        Fake.PrepareCompany();
        Fake.CreateSource(Source);
        Dispatcher.SetRunContext(ActivationId, true);
    end;

    local procedure AddIdentifiers(FirstId: Text[2048]; LastByteId: Text[2048]; CaseId: Text[2048])
    begin
        Fake.AddItem(FirstId, true);
        Fake.AddItem(LastByteId, true);
        Fake.AddItem(CaseId, true);
    end;

    local procedure CollectIdentities(var Ids: List of [Guid])
    var
        Waiting: Record "PA Waiting Item";
    begin
        Waiting.SetRange("Source Id", Source.Id);
        Waiting.FindSet();
        repeat
            Ids.Add(Waiting.SystemId);
        until Waiting.Next() = 0;
    end;
#endif

    local procedure InvoiceBytes(PdfNo: Integer): Text
    var
        Pdf: Codeunit "Temp Blob";
        Base64: Codeunit "Base64 Convert";
        Content: InStream;
    begin
        Fake.CreatePdf(Pdf, PdfNo);
        Pdf.CreateInStream(Content);
        exit(Base64.ToBase64(Content));
    end;

    local procedure AddGraphInvoice(ItemId: Text; PdfNo: Integer)
    var
        Mail: JsonObject;
        Attachment: JsonObject;
        Attachments: JsonArray;
    begin
        Mail.ReadFrom('{"receivedDateTime":"2026-12-01T12:00:00Z","sentDateTime":"2026-12-01T11:59:00Z","subject":"Invoice","isDraft":false,"isRead":false,"body":{"content":"Invoice"},"sender":{"emailAddress":{"name":"Supplier","address":"supplier@example.com"}},"toRecipients":[],"ccRecipients":[]}');
        Mail.Add('id', ItemId);
        Mail.Add('conversationId', ItemId);
        Attachment.Add('@odata.type', '#microsoft.graph.fileAttachment');
        Attachment.Add('name', 'invoice.pdf');
        Attachment.Add('contentType', 'application/pdf');
        Attachment.Add('isInline', false);
        Attachment.Add('contentBytes', InvoiceBytes(PdfNo));
        Attachments.Add(Attachment);
        Mail.Add('attachments', Attachments);
        GraphMessages.Add(Mail);
    end;

    local procedure VerifyConnectorInvoice(AccountId: Guid; ItemId: Text; PdfNo: Integer): BigInteger
    var
        Inbox: Record "Email Inbox";
        EmailMessage: Codeunit "Email Message";
    begin
        Inbox.SetRange("Account Id", AccountId);
        Assert.AreEqual(2, Inbox.Count(), 'Two case-distinct Graph IDs must produce two inbox records');
        Inbox.FindSet();
        repeat
            if Inbox."External Message Id" = ItemId then begin
                Assert.IsTrue(EmailMessage.Get(Inbox."Message Id"), 'Retained message');
                Assert.IsTrue(EmailMessage.Attachments_First(), 'Retained invoice');
                Assert.AreEqual(InvoiceBytes(PdfNo), EmailMessage.Attachments_GetContentBase64(), 'Correct invoice bytes');
                exit(Inbox.Id);
            end;
        until Inbox.Next() = 0;
        Error('Missing case-sensitive message ID %1.', ItemId);
    end;

    [HttpClientHandler]
    procedure CaseOnlyMessagesHandler(Request: TestHttpRequestMessage; var Response: TestHttpResponseMessage): Boolean
    var
        Result: JsonObject;
        Body: Text;
    begin
        Result.Add('@odata.count', GraphMessages.Count());
        Result.Add('value', GraphMessages);
        Result.WriteTo(Body);
        Response.Content.WriteFrom(Body);
        Response.HttpStatusCode := 200;
        exit(false);
    end;
}
