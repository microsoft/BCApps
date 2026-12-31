// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace System.Test.Agents.PayablesAgent;

using Microsoft.Agent.PayablesAgent;
using System.Agents;
using System.Email;
using System.Environment;
using System.TestLibraries.Utilities;
using System.Text;
using System.Utilities;

codeunit 134436 "PA Source Admission Tests"
{
    Subtype = Test;
    TestType = IntegrationTest;
    TestPermissions = Disabled;
    RequiredTestIsolation = Function;
    TestHttpRequestPolicy = BlockOutboundRequests;
    EventSubscriberInstance = Manual;
    Access = Internal;

    var
        Source: Record "PA Source Setup";
        Stored: Record "Payables Agent Work Item";
        Fake: Codeunit "PA Fake Source";
        Dispatcher: Codeunit "PA Source Dispatcher";
        Intake: Codeunit "PA Work Item Intake";
        Trial: Codeunit "PA Trial";
        Assert: Codeunit Assert;
        LibraryVariableStorage: Codeunit "Library - Variable Storage";
        FailAssociationFor: Text;
        DeactivateAfterPreparationId: Guid;
        Mailbox: Record "PA Outlook Setup";
        GraphMail: JsonArray;
        Tagged: List of [Text];
        PendingPatch: Text;
        RequestedSizes: Text;
        LastFilter: Text;
        FirstFilter: Text;
        LastFolderPath: Text;
        LastOrder: Text;
        LastSelect: Text;
        LastExpand: Text;
        FailureStatus: Integer;
        RejectAbove: Integer;
        FailCategoryFor: Text;
        FailPatchFor: Text;
        FailRead: Boolean;
        ReadCount: Integer;
        PatchCount: Integer;
        TagReads: Integer;
        ExposeTagged: Boolean;
        ChangedFilter: Boolean;
        InterruptConfirmation: Boolean;

#if not CLEAN30
    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure SharedPdfPageUsesSavedSource()
    var
        TaskMessage: Record "Agent Task Message";
        PdfPage: TestPage "PA Agent Upload Task";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 659512] VIEW-04 The shared PDF page displays a non-upload provider's saved name and assigned PDF.
        Initialize();
        Commit();

        // [GIVEN] A PDF task from the injected provider, followed by a source rename.
        Dispatcher.RunSource(Source, Fake);
        Stored.FindFirst();
        TaskMessage.SetRange("Task ID", Stored."Agent Task ID");
        TaskMessage.FindFirst();
        Source.Get(Source.Id);
        Source.Name := 'New name';
        Source.Modify(true);

        // [WHEN] Open the shared PDF presentation directly, without adding another enum value.
        PdfPage.OpenView();
        PdfPage.GoToRecord(TaskMessage);

        // [THEN] No live setup is needed for the displayed metadata.
        Assert.AreEqual(Stored."Source Name", PdfPage.SourceName.Value(), 'Source snapshot');
        Assert.AreEqual(Stored."File Name", PdfPage.FileName.Value(), 'Assigned file');
        Assert.IsTrue(PdfPage.ViewFile.Visible(), 'View the saved PDF');
        PdfPage.Close();
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    [HandlerFunctions('GraphHandler')]
    procedure AdmissionPolicySurvivesEdit()
    var
        First: Record "Payables Agent Work Item";
        Second: Record "Payables Agent Work Item";
        Sender: Record "PA Known Sender";
        SkipToken: Codeunit "Skip Outlook API Token Request";
        WorkItem: Codeunit "PA Work Item";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 659512] REV-02, REV-04, SND-01, SND-06 Admission stores the policy, not just the initial review decision.
        InitializeMailbox('trusted', SkipToken);

        // [GIVEN] Two invoices skip review for different reasons. Neither task has started.
        Source."Review Policy" := "PA Email Review Policy"::Never;
        Source.Modify(true);
        AddMessage('never', 1, false);
        Commit();
        Dispatcher.RunSource(Source);
        Stored.FindFirst();
        First := Stored;
        Source.Get(Source.Id);
        Source."Review Policy" := "PA Email Review Policy"::OnlyIfUntrusted;
        Source.Modify(true);
        AddMessage('trusted', 2, false);
        Commit();
        Dispatcher.RunSource(Source);
        Stored.FindLast();
        Second := Stored;

        // [WHEN] Retry admission after the source policy has changed.
        Assert.IsTrue(WorkItem.Load(First.SystemId), 'First item');
        Assert.AreEqual("PA Admission Result"::AlreadyAdmitted, Intake.AdmitForDispatch(WorkItem), 'Do not readmit');
        Source.Get(Source.Id);
        Source."Review Policy" := "PA Email Review Policy"::Never;
        Source.Modify(true);
        Assert.IsTrue(WorkItem.Load(Second.SystemId), 'Second item');
        Assert.AreEqual("PA Admission Result"::AlreadyAdmitted, Intake.AdmitForDispatch(WorkItem), 'Do not readmit sibling');

        // [THEN] Each task retains the original policy and no sender is registered by admission.
        First.GetBySystemId(First.SystemId);
        Second.GetBySystemId(Second.SystemId);
        Assert.AreEqual("PA Email Review Policy"::Never, First."Review Policy at Admission", 'Never snapshot');
        Assert.AreEqual("PA Email Review Policy"::OnlyIfUntrusted, Second."Review Policy at Admission", 'Trusted folder snapshot');
        VerifyNoReview(First);
        VerifyNoReview(Second);
        Sender.SetRange("Source Id", Source.Id);
        Assert.IsTrue(Sender.IsEmpty(), 'No first action');

        // [WHEN] Exercise the registration logic directly, independently of the platform notification.
        Assert.IsTrue(WorkItem.Load(First.SystemId), 'Original Never task');
        Sender.RecordIfNew(WorkItem);
        Sender.FindFirst();
        Assert.AreEqual("PA Sender Policy"::Ask, Sender."Sender Policy", 'Never seeds Ask');
        Sender."Sender Policy" := "PA Sender Policy"::Reject;
        Sender.Modify(true);
        Assert.IsTrue(WorkItem.Load(Second.SystemId), 'Other task for this sender');
        Sender.RecordIfNew(WorkItem);

        // [THEN] A later first action must never overwrite a supervisor edit.
        Assert.AreEqual(1, Sender.Count(), 'One entry');
        Sender.FindFirst();
        Assert.AreEqual("PA Sender Policy"::Reject, Sender."Sender Policy", 'Preserve human decision');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    [HandlerFunctions('GraphHandler')]
    procedure RegistrationUsesStoredPolicyOnly()
    var
        SkipToken: Codeunit "Skip Outlook API Token Request";
        WorkItem: Codeunit "PA Work Item";
        Sender: Record "PA Known Sender";
        Other: Record "PA Source Setup";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 659512] SND-03, SND-04, SND-06 Registration logic uses the admitted policy without claiming execution evidence.
        InitializeMailbox('trusted', SkipToken);
        Source."Review Policy" := "PA Email Review Policy"::OnlyIfUntrusted;
        Source.Modify(true);
        AddMessage('first-action', 1, false);
        Commit();
        Dispatcher.RunSource(Source);
        Stored.FindFirst();
        Assert.IsTrue(WorkItem.Load(Stored.SystemId), 'Admitted invoice');

        // [WHEN] The policy is changed before the registration method is called.
        Source.Get(Source.Id);
        Source."Review Policy" := "PA Email Review Policy"::Always;
        Source.Modify(true);
        Sender.RecordIfNew(WorkItem);
        Sender.RecordIfNew(WorkItem);

        // [THEN] Only the original source has one approval.
        Sender.SetRange("Source Id", Source.Id);
        Assert.AreEqual(1, Sender.Count(), 'Idempotent registration');
        Sender.FindFirst();
        Assert.AreEqual("PA Sender Policy"::Approve, Sender."Sender Policy", 'Manage per sender at admission');
        Fake.CreateSource(Other);
        Sender.SetRange("Source Id", Other.Id);
        Assert.IsTrue(Sender.IsEmpty(), 'No approval for another mailbox');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    [HandlerFunctions('GraphHandler')]
    procedure ManualRetrievalDoesNotAlterSchedule()
    var
        Schedule: Record "PA Retrieval Schedule";
        SkipToken: Codeunit "Skip Outlook API Token Request";
        ScheduleCount: Integer;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 659512] SCH-04, FIND-09 An explicit request processes a Manual-interval source without scheduling.
        InitializeMailbox('manual-folder', SkipToken);
        Source."Retrieval Interval" := "PA Retrieval Interval"::Manual;
        Clear(Source."Start Date");
        Source.Modify(true);
        ScheduleCount := Schedule.Count();
        AddMessage('manual-invoice', 1, false);
        Commit();

        // [WHEN] The current supervisor explicitly retrieves the mailbox.
        Dispatcher.RetrieveNow(Source.Id);
        Source.Get(Source.Id);

        // [THEN] The first run date is durable and automatic scheduling remains unchanged.
        Assert.AreNotEqual(0DT, Source."Start Date", 'Manual floor');
        Assert.AreEqual(0DT, Source."Last Scheduled Attempt", 'No automatic attempt');
        Assert.AreEqual(ScheduleCount, Schedule.Count(), 'No replacement schedule');
        Assert.AreEqual(1, Stored.Count(), 'Invoice processed');
        VerifyQuery('manual-folder');
    end;

    local procedure VerifyNoReview(Item: Record "Payables Agent Work Item")
    var
        TaskMessage: Record "Agent Task Message";
    begin
        TaskMessage.SetRange("Task ID", Item."Agent Task ID");
        TaskMessage.FindFirst();
        Assert.IsFalse(TaskMessage."Requires Review", 'Initial review skipped');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    [HandlerFunctions('GraphHandler')]
    procedure FiveInvoicesSinceSwitch()
    var
        SkipToken: Codeunit "Skip Outlook API Token Request";
        Index: Integer;
        Floor: DateTime;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 659512] UPG-06, FIND-09 First dispatch after enablement retains the transfer date on failure and replay.
        InitializeMailbox('invoices', SkipToken);
        Floor := Source."Start Date";
        Source.Enabled := false;
        Source."First Enable After Handover" := true;
        Source.Modify(true);
        Source.SetEnabled(true);
        FailureStatus := 429;
        Commit();

        // [WHEN] Retrieval fails once, then finds all five invoices since the switch.
        Dispatcher.RunSource(Source);
        Assert.IsTrue(Stored.IsEmpty(), 'No failed intake');
        Clear(FailureStatus);
        for Index := 1 to 5 do
            AddMessage('switch-' + Format(Index), 1, false);
        Dispatcher.RunSource(Source);
        Dispatcher.RunSource(Source);

        // [THEN] The same floor is used throughout, with exactly five tasks.
        Source.Get(Source.Id);
        Assert.AreEqual(Floor, Source."Start Date", 'First failure did not move the date');
        Assert.IsFalse(ChangedFilter, 'Stable filters');
        Assert.AreEqual(5, Stored.Count(), 'Five invoices');
        Stored.SetFilter("Agent Task ID", '<>0');
        Assert.AreEqual(5, Stored.Count(), 'Five tasks');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    [HandlerFunctions('GraphHandler')]
    procedure FullBatchFailureWarnsOnFirstRun()
    var
        SkipToken: Codeunit "Skip Outlook API Token Request";
        Index: Integer;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 659512] ACK-03 An untagged first window must not advance simply because retrieval repeats.
        InitializeMailbox('', SkipToken);
        FailCategoryFor := '*';
        for Index := 1 to 50 do
            AddMessage('blocked-' + Format(Index), 0, false);
        AddMessage('next-invoice', 1, false);
        Commit();

        // [WHEN] Every read fails in the first window.
        Dispatcher.RunSource(Source);
        Source.Get(Source.Id);
        Assert.IsTrue(Source."Receipt Warning", 'Immediate full-window warning');
        Assert.AreEqual(50, Source.PendingReceiptCount(), 'All pending');
        Assert.AreEqual(0, PatchCount, 'No unsafe category write');
        Assert.AreEqual(50, Stored.Count(), 'Saved rejections progress');
        Dispatcher.RunSource(Source);
        Assert.AreEqual(50, Stored.Count(), 'Window still blocked');

        // [THEN] Receipts recover before discovery. Newer invoices can progress.
        Clear(FailCategoryFor);
        Dispatcher.RunSource(Source);
        Source.Get(Source.Id);
        Assert.IsFalse(Source."Receipt Warning", 'Cleared when settled');
        Assert.AreEqual(51, Stored.Count(), 'One additional invoice');
        Assert.AreEqual(51, Tagged.Count(), 'One category per message');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    [HandlerFunctions('GraphHandler')]
    procedure CategorySurvivesLocalConfirmationFailure()
    var
        Waiting: Record "PA Waiting Item";
        SkipToken: Codeunit "Skip Outlook API Token Request";
        TaskId: BigInteger;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 659512] ACK-04 Outlook accepted the tag but the local confirmation rolled back.
        InitializeMailbox('', SkipToken);

        // [GIVEN] A successful external category write followed by a local failure.
        AddMessage('already-tagged', 1, false);
        Commit();
        InterruptConfirmation := true;
        BindSubscription(this);
        Dispatcher.RunSource(Source);
        UnbindSubscription(this);
        InterruptConfirmation := false;
        Assert.IsTrue(Tagged.Contains('already-tagged'), 'Graph retained the category');
        Assert.IsTrue(Waiting.FindByItem(Source.Id, 'already-tagged'), 'Saved receipt');
        Assert.AreEqual("PA Receipt State"::Pending, Waiting."Receipt State", 'Local confirmation failed');
        Assert.AreEqual(0, ReadCount, 'No premature read attempt');
        Stored.FindFirst();
        TaskId := Stored."Agent Task ID";
        Assert.AreNotEqual(0, TaskId, 'Admission independent of receipt');

        // [WHEN] The next run cannot discover the tagged message.
        Dispatcher.RunSource(Source);

        // [THEN] Retry by ID confirms the receipt without another category write or task.
        Waiting.Get(Waiting."Entry No.");
        Assert.AreEqual("PA Receipt State"::Confirmed, Waiting."Receipt State", 'Confirmed on retry');
        Assert.AreEqual(2, TagReads, 'Re-read the category');
        Assert.AreEqual(1, PatchCount, 'No duplicate category write');
        Assert.AreEqual(1, ReadCount, 'Read only after confirmation');
        Assert.AreEqual(1, Stored.Count(), 'One work item');
        Stored.FindFirst();
        Assert.AreEqual(TaskId, Stored."Agent Task ID", 'Same task');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    [HandlerFunctions('GraphHandler')]
    procedure ExpiredContentRetriesOnlyReceipt()
    var
        Waiting: Record "PA Waiting Item";
        WorkItem: Codeunit "PA Work Item";
        Outlook: Codeunit "PA Outlook Source";
        SkipToken: Codeunit "Skip Outlook API Token Request";
        WorkItemId: Guid;
        TaskId: BigInteger;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 659512] ACK-05 Simulated content expiry leaves only history when the Outlook tag is removed.
        InitializeMailbox('', SkipToken);
        AddMessage('history-only', 1, false);
        Commit();
        Dispatcher.RunSource(Source);

        // [GIVEN] The stored message, document and waiting row are gone. The task link remains.
        Stored.FindFirst();
        WorkItemId := Stored.SystemId;
        TaskId := Stored."Agent Task ID";
        Assert.AreNotEqual(0, TaskId, 'Original task');
        Assert.IsTrue(WorkItem.Load(WorkItemId), 'Original work item');
        Outlook.DeleteStoredData(WorkItem);
        Clear(Stored."File Content");
        Clear(Stored."Extracted Text");
        Stored."Content Type" := "PA Content Type"::None;
        Stored.Modify();
        Assert.IsTrue(Waiting.FindByItem(Source.Id, 'history-only'), 'Original waiting row');
        Waiting.Delete();
        Tagged.Remove('history-only');
        FailPatchFor := 'history-only';
        Commit();

        // [WHEN] The first retag fails. A new dispatcher retries before discovery.
        Dispatcher.RunSource(Source);
        Assert.IsTrue(Waiting.FindByItem(Source.Id, 'history-only'), 'Receipt recreated');
        Assert.AreEqual("PA Receipt State"::Pending, Waiting."Receipt State", 'Retry persisted');
        Assert.AreEqual("PA Preparation State"::Done, Waiting."Preparation State", 'No preparation');
        Assert.AreEqual(0DT, Waiting."First Intake At", 'No new allowance consumed');
        Clear(FailPatchFor);
        Clear(Dispatcher);
        SetManualRun();
        Dispatcher.RunSource(Source);

        // [THEN] The second attempt settles the same receipt without recreating documents or tasks.
        Waiting.Get(Waiting."Entry No.");
        Assert.AreEqual("PA Receipt State"::Confirmed, Waiting."Receipt State", 'Retagged');
        Assert.AreEqual(3, PatchCount, 'Initial tag, failed retag and retry');
        Assert.AreEqual(1, Stored.Count(), 'No replacement work');
        Stored.GetBySystemId(WorkItemId);
        Assert.AreEqual(TaskId, Stored."Agent Task ID", 'Original task link');
        Assert.IsFalse(Stored."File Content".HasValue(), 'Expired PDF not restored');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    [HandlerFunctions('GraphHandler')]
    procedure OutlookReplayKeepsTasksAndOriginals()
    var
        Waiting: Record "PA Waiting Item";
        First: Record "Payables Agent Work Item";
        Second: Record "Payables Agent Work Item";
        SkipToken: Codeunit "Skip Outlook API Token Request";
        FirstTask: BigInteger;
        SecondTask: BigInteger;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 659512] FIND-01, FIND-03, ACK-05, ACK-06 Keep opaque IDs, complete documents and task links on replay.
        InitializeMailbox('', SkipToken);

        // [GIVEN] Two case-distinct IDs, one already read and a read update that fails.
        AddMessage('case-A', 1, true);
        AddMessage('case-a', 2, false);
        FailRead := true;
        Commit();

        // [WHEN] Production dispatch retrieves the default Inbox.
        Dispatcher.RunSource(Source);

        // [THEN] Both IDs retain their own PDF, linked email and review task.
        VerifyQuery('inbox');
        Assert.AreEqual(2, Stored.Count(), 'Independent invoices');
        Stored.FindFirst();
        First := Stored;
        Stored.FindLast();
        Second := Stored;
        Assert.AreNotEqual(First."Linked Record", Second."Linked Record", 'Distinct originals');
        FirstTask := First."Agent Task ID";
        SecondTask := Second."Agent Task ID";
        Assert.AreNotEqual(0, FirstTask, 'First task');
        Assert.AreNotEqual(0, SecondTask, 'Second task');
        Assert.AreNotEqual(FirstTask, SecondTask, 'Different tasks');
        VerifyInvoiceBytes(First);
        VerifyInvoiceBytes(Second);
        Assert.AreEqual(2, ReadCount, 'Read update tried once per tag');
        Assert.IsTrue(Waiting.FindByItem(Source.Id, 'case-A'), 'First saved ID');
        Assert.AreEqual("PA Receipt State"::Confirmed, Waiting."Receipt State", 'Read failure does not reopen receipt');
        Assert.AreEqual(1, Waiting."Attachment Count", 'Stored attachment count');

        // [WHEN] One item has only work history. Graph returns both IDs again, already tagged.
        Waiting.Delete();
        ExposeTagged := true;
        Commit();
        Dispatcher.RunSource(Source);

        // [THEN] No new intake, no duplicate category update and no replacement task.
        Assert.AreEqual(2, Stored.Count(), 'Same work items');
        Assert.IsTrue(Stored.GetBySystemId(First.SystemId), 'First history');
        Assert.AreEqual(FirstTask, Stored."Agent Task ID", 'First task unchanged');
        Assert.IsTrue(Stored.GetBySystemId(Second.SystemId), 'Second history');
        Assert.AreEqual(SecondTask, Stored."Agent Task ID", 'Second task unchanged');
        Assert.IsTrue(Waiting.FindByItem(Source.Id, 'case-A'), 'Receipt-only replay');
        Assert.AreEqual(0DT, Waiting."First Intake At", 'No quota charge');
        Assert.AreEqual(2, PatchCount, 'No duplicate category PATCH');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    [HandlerFunctions('GraphHandler')]
    procedure OldestWindowAdvances()
    var
        SkipToken: Codeunit "Skip Outlook API Token Request";
        Index: Integer;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 659512] ACK-01, FIND-02 Tagging 60 rejections exposes the next invoice without paging.
        InitializeMailbox('selected-folder', SkipToken);
        Mailbox."Mark Email as Read" := false;
        Mailbox.Modify(true);
        for Index := 1 to 60 do
            AddMessage('empty-' + Format(Index), 0, false);
        AddMessage('invoice-61', 1, false);
        Commit();

        // [WHEN] Graph only removes successfully tagged messages from the oldest window.
        Dispatcher.RunSource(Source);
        Assert.AreEqual(50, Tagged.Count(), 'First batch');
        Assert.AreEqual(50, Stored.Count(), 'No later page');
        Dispatcher.RunSource(Source);

        // [THEN] One invoice reaches admission, even though unread status has not changed.
        VerifyQuery('selected-folder');
        Stored.SetRange("Admission Status", "PA Work Item Admission Status"::Rejected);
        Assert.AreEqual(60, Stored.Count(), 'Visible rejections');
        Stored.SetRange("Admission Status", "PA Work Item Admission Status"::Accepted);
        Assert.AreEqual(1, Stored.Count(), 'Invoice 61');
        Stored.FindFirst();
        Assert.AreEqual('invoice-61', Stored."Source Item Id", 'Oldest untagged invoice');
        Assert.AreNotEqual(0, Stored."Agent Task ID", 'Admitted');
        Assert.AreEqual(0, ReadCount, 'Read updates disabled');
        Assert.AreEqual(61, Tagged.Count(), 'Every message tagged');
        AddMessage('moved-in', 1, true);
        Dispatcher.RunSource(Source);
        Assert.AreEqual(2, Stored.Count(), 'Older mail moved into the folder is found');
        Assert.IsFalse(ChangedFilter, 'No advancing watermark');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    [HandlerFunctions('GraphHandler')]
    procedure StrictReceiptFailuresStayIndependent()
    var
        Waiting: Record "PA Waiting Item";
        Inbox: Record "Email Inbox";
        SkipToken: Codeunit "Skip Outlook API Token Request";
        Link: RecordId;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 659512] ACK-02, ACK-08, RET-03 Failed reads never patch. Failed writes retry before discovery.
        InitializeMailbox('', SkipToken);
        AddMessage('bad-read', 0, false);
        AddMessage('bad-write', 1, false);
        AddMessage('ok', 2, false);
        FailCategoryFor := 'bad-read';
        FailPatchFor := 'bad-write';
        Commit();

        // [WHEN] The first two receipts fail at different steps.
        Dispatcher.RunSource(Source);
        Assert.AreEqual(2, PatchCount, 'Malformed read did not patch');
        Assert.AreEqual(1, ReadCount, 'Only confirmed email marked read');
        Assert.IsTrue(Waiting.FindByItem(Source.Id, 'bad-read'), 'Pending original');
        Link := Waiting."Linked Record";
        Assert.IsTrue(Inbox.Get(Link), 'Keep rejected original');
        Assert.AreEqual("PA Receipt State"::Pending, Waiting."Receipt State", 'Read pending');
        Assert.IsTrue(Waiting.FindByItem(Source.Id, 'bad-write'), 'Other invoice');
        Assert.AreEqual("PA Receipt State"::Pending, Waiting."Receipt State", 'Write pending');
        Assert.AreEqual(3, Stored.Count(), 'All items prepared');

        // [THEN] A second failure retains the link. Recovery tags both without recreating work.
        Dispatcher.RunSource(Source);
        Assert.IsTrue(Waiting.FindByItem(Source.Id, 'bad-read'), 'Same receipt');
        Assert.AreEqual(Link, Waiting."Linked Record", 'Same saved original');
        Assert.AreEqual(5, TagReads, 'Failed retries not repeated during discovery');
        Clear(FailCategoryFor);
        Clear(FailPatchFor);
        Dispatcher.RunSource(Source);
        Assert.AreEqual(3, Tagged.Count(), 'All confirmed');
        Assert.AreEqual(3, ReadCount, 'One read update per confirmation');
        Assert.AreEqual(3, Stored.Count(), 'No duplicate work');
        Assert.IsFalse(Inbox.Get(Link), 'Rejected original released');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    [HandlerFunctions('GraphHandler')]
    procedure BatchShrinksOnlyOnAmbiguousFailure()
    var
        Waiting: Record "PA Waiting Item";
        SkipToken: Codeunit "Skip Outlook API Token Request";
        Index: Integer;
        StartDate: DateTime;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 659512] FIND-07, FIND-08, FIND-09 Retry smaller batches with the same date, never retry access or throttle errors.
        InitializeMailbox('', SkipToken);
        Clear(Source."Start Date");
        Source.Modify(true);
        FailureStatus := 503;
        Commit();

        // [WHEN] Even a single message fails.
        Dispatcher.RunSource(Source);
        Source.Get(Source.Id);
        StartDate := Source."Start Date";
        Assert.AreNotEqual(0DT, StartDate, 'First request established the floor');
        Assert.AreEqual('50,10,5,1', RequestedSizes, 'All four attempts');
        Assert.IsTrue(Source."Last Retrieval Error".Contains('oldest'), 'Actionable guidance');
        Assert.IsTrue(Stored.IsEmpty(), 'No partial work');

        // [THEN] A clean empty response ends retries and the next run starts with its own allowance.
        Clear(RequestedSizes);
        RejectAbove := 5;
        Dispatcher.RunSource(Source);
        Assert.AreEqual('50,10,5', RequestedSizes, 'Empty success');
        Waiting."Source Id" := Source.Id;
        Waiting."Preparation State" := "PA Preparation State"::Done;
        Waiting."First Intake At" := CurrentDateTime();
        for Index := 1 to 83 do begin
            Waiting."Entry No." := 0;
            Waiting."Item Id" := Format(Index);
            Waiting.Insert(true);
        end;
        Commit();
        Clear(RequestedSizes);
        Dispatcher.RunSource(Source);
        Assert.AreEqual('17,10,5', RequestedSizes, 'Reduced daily allowance');
        for Index := 84 to 98 do begin
            Waiting."Entry No." := 0;
            Waiting."Item Id" := Format(Index);
            Waiting.Insert(true);
        end;
        Commit();
        Clear(RequestedSizes);
        RejectAbove := 1;
        Dispatcher.RunSource(Source);
        Assert.AreEqual('2,1', RequestedSizes, 'Strictly smaller');
        RejectAbove := 0;
        VerifyNoReduction(401);
        VerifyNoReduction(403);
        VerifyNoReduction(429);
        Source.Get(Source.Id);
        Assert.AreEqual(StartDate, Source."Start Date", 'Floor preserved');
        Assert.IsFalse(ChangedFilter, 'Only request size changed');
    end;

    local procedure VerifyNoReduction(Status: Integer)
    begin
        Clear(RequestedSizes);
        FailureStatus := Status;
        Dispatcher.RunSource(Source);
        Assert.AreEqual('2', RequestedSizes, 'Do not retry authentication or throttling');
    end;

    local procedure InitializeMailbox(FolderId: Text[2048]; var SkipToken: Codeunit "Skip Outlook API Token Request")
    var
        Account: Record "Email - Outlook Account";
    begin
        Initialize();
        Clear(GraphMail);
        Clear(Tagged);
        Clear(RequestedSizes);
        Clear(FirstFilter);
        Clear(ChangedFilter);
        Clear(PendingPatch);
        Clear(PatchCount);
        Clear(TagReads);
        Clear(ReadCount);
        Clear(FailureStatus);
        Clear(RejectAbove);
        Clear(FailCategoryFor);
        Clear(FailPatchFor);
        Clear(FailRead);
        Clear(ExposeTagged);
        BindSubscription(SkipToken);
        SkipToken.SetSkipTokenRequest(true);
        Account.Id := CreateGuid();
        Account."Email Address" := LowerCase(Format(Account.Id, 0, 4)) + '@example.com';
        Account.Name := 'PA test mailbox';
        Account."Outlook API Email Connector" := "Email Connector"::"Microsoft 365";
        Account.Insert();
        Clear(Mailbox);
        Mailbox.Init();
        Mailbox."Source Id" := Source.Id;
        Mailbox."Email Account Id" := Account.Id;
        Mailbox."Email Connector" := Account."Outlook API Email Connector";
        Mailbox."Monitoring Consent" := true;
        Mailbox."Inbox Folder Id" := 'default-id';
        Mailbox."Folder Id" := FolderId;
        Mailbox.Insert(true);
        Source."Start Date" := CreateDateTime(20261201D, 120000T);
        Source.Modify(true);
    end;

    local procedure AddMessage(ItemId: Text; PdfNo: Integer; IsRead: Boolean)
    var
        Mail: JsonObject;
        Attachment: JsonObject;
        Attachments: JsonArray;
    begin
        Mail.ReadFrom('{"receivedDateTime":"2026-12-01T12:00:00Z","sentDateTime":"2026-12-01T11:59:00Z","isDraft":false,"body":{"content":"Invoice"},"sender":{"emailAddress":{"name":"Supplier","address":"supplier@example.com"}},"toRecipients":[],"ccRecipients":[],"internetMessageHeaders":[{"name":"Authentication-Results","value":"compauth=pass"}]}');
        Mail.Add('id', ItemId);
        Mail.Add('isRead', IsRead);
        Mail.Add('subject', ItemId);
        Mail.Add('conversationId', ItemId);
        if PdfNo > 0 then begin
            Attachment.Add('name', 'same.pdf');
            Attachment.Add('contentType', 'application/pdf');
            Attachment.Add('contentBytes', InvoiceBytes(PdfNo));
            Attachment.Add('isInline', false);
            Attachments.Add(Attachment);
        end;
        Mail.Add('attachments', Attachments);
        GraphMail.Add(Mail);
    end;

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

    local procedure VerifyInvoiceBytes(Item: Record "Payables Agent Work Item")
    var
        Pdf: Codeunit "Temp Blob";
        Base64: Codeunit "Base64 Convert";
        Content: InStream;
    begin
        Item.GetFileContent(Pdf);
        Pdf.CreateInStream(Content);
        Assert.AreEqual(InvoiceBytes(Item."Source Item Id" = 'case-A' ? 1 : 2), Base64.ToBase64(Content), 'Correct PDF for Graph ID');
    end;

    local procedure VerifyQuery(Folder: Text)
    begin
        Assert.IsTrue(LastFolderPath.EndsWith('/mailFolders/' + Folder + '/messages'), 'Folder');
        Assert.AreEqual('receivedDateTime asc', LastOrder, 'Oldest first');
        Assert.IsTrue(LastSelect.Contains('internetMessageHeaders'), 'Headers');
        Assert.AreEqual('attachments', LastExpand, 'Attachments');
        Assert.IsTrue(LastFilter.Contains('receivedDateTime ge ' + Format(Source."Start Date", 0, 9)), 'Inclusive floor');
        Assert.IsFalse(LastFilter.Contains('isRead'), 'Include read mail');
        Assert.IsTrue(LastFilter.Contains('not(categories/any(c:c eq ''Processed by Payables Agent''))'), 'Exclude processed mail');
    end;

    [HttpClientHandler]
    procedure GraphHandler(Request: TestHttpRequestMessage; var Response: TestHttpResponseMessage): Boolean
    var
        ItemId: Text;
    begin
        Response.HttpStatusCode := 200;
        if Request.Path.EndsWith('/mailFolders/inbox') then begin
            Response.Content.WriteFrom('{"id":"default-id"}');
            exit(false);
        end;
        if Request.Path.EndsWith('/messages') then begin
            ListMail(Request, Response);
            exit(false);
        end;
        ItemId := Request.Path.Substring(Request.Path.LastIndexOf('/') + 1);
        case Request.RequestType of
            HttpRequestType::GET:
                begin
                    TagReads += 1;
                    PendingPatch := ItemId;
                    if (FailCategoryFor = '*') or (ItemId = FailCategoryFor) then
                        Response.Content.WriteFrom('{"categories":null}')
                    else
                        if Tagged.Contains(ItemId) then begin
                            Clear(PendingPatch);
                            Response.Content.WriteFrom('{"categories":["Processed by Payables Agent"]}');
                        end else
                            Response.Content.WriteFrom('{"categories":["Urgent"]}');
                end;
            HttpRequestType::PATCH:
                begin
                    if PendingPatch = ItemId then begin
                        PatchCount += 1;
                        Clear(PendingPatch);
                        if ItemId = FailPatchFor then
                            Response.HttpStatusCode := 503
                        else
                            Tagged.Add(ItemId);
                    end else begin
                        ReadCount += 1;
                        if FailRead then
                            Response.HttpStatusCode := 503;
                    end;
                    Response.Content.WriteFrom('{}');
                end;
            else
                Error('Unexpected HTTP operation.');
        end;
        exit(false);
    end;

    local procedure ListMail(Request: TestHttpRequestMessage; var Response: TestHttpResponseMessage)
    var
        Mail: JsonToken;
        Matches: JsonArray;
        Result: JsonObject;
        Limit: Integer;
        Body: Text;
    begin
        Evaluate(Limit, Request.QueryParameters.Get('$top'));
        if RequestedSizes <> '' then
            RequestedSizes += ',';
        RequestedSizes += Format(Limit);
        LastFilter := Request.QueryParameters.Get('$filter');
        if FirstFilter = '' then
            FirstFilter := LastFilter;
        ChangedFilter := ChangedFilter or (FirstFilter <> LastFilter);
        LastFolderPath := Request.Path;
        LastOrder := Request.QueryParameters.Get('$orderby');
        LastSelect := Request.QueryParameters.Get('$select');
        LastExpand := Request.QueryParameters.Get('$expand');
        if (FailureStatus <> 0) and (Limit > RejectAbove) then begin
            Response.HttpStatusCode := FailureStatus;
            Response.Content.WriteFrom('{"error":{"message":"Simulated delivery error"}}');
            exit;
        end;
        foreach Mail in GraphMail do
            if ExposeTagged or not LastFilter.Contains('not(categories/any') or not Tagged.Contains(Mail.AsObject().GetText('id')) then
                if Matches.Count() < Limit then
                    Matches.Add(Mail);
        Result.Add('@odata.count', Matches.Count());
        Result.Add('value', Matches);
        Result.WriteTo(Body);
        Response.Content.WriteFrom(Body);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    [HandlerFunctions('ReviewEmail,DeclineSavedPdf')]
    procedure ExpiredSiblingClearsPreview()
    var
        First: Record "Payables Agent Work Item";
        Second: Record "Payables Agent Work Item";
        Inbox: Record "Email Inbox";
        EmailMessage: Codeunit "Email Message";
        WorkItems: TestPage "Payables Agent Work Items";
        Original: RecordId;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 659512] VIEW-01, VIEW-03, RET-19 A supervisor moves between siblings on the same page.
        Initialize();

        // [GIVEN] Two tasks with individual documents and a shared stored email.
        Original := Fake.CreateOriginal();
        EmailMessage.Create('test@example.com', 'Shared original', 'Shared invoice body', false);
        Inbox.Get(Original);
        Inbox."Message Id" := EmailMessage.GetId();
        Inbox.Modify();
        Fake.SetOriginal('A', Original);
        Commit();
        Dispatcher.RunSource(Source, Fake);
        Stored.FindFirst();
        First := Stored;
        Stored.FindLast();
        Second := Stored;
        Assert.AreNotEqual(First."Agent Task ID", Second."Agent Task ID", 'Independent tasks');
        WorkItems.OpenView();
        WorkItems.Filter.SetFilter("Source Name", Source.Name);
        WorkItems.Filter.SetFilter("Agent Task ID", Format(First."Agent Task ID", 0, 9));
        Assert.IsTrue(WorkItems.First(), 'First invoice');
        Assert.IsTrue(WorkItems.OpenSource.Enabled(), 'Source available');
        Assert.IsTrue(WorkItems.DownloadPdf.Enabled(), 'Download available');
        WorkItems.OpenSource.Invoke();
        Assert.IsTrue(LibraryVariableStorage.DequeueText().Contains('Shared invoice body'), 'First email');

        // [WHEN] The second PDF is no longer retained, but its email is still available.
        Clear(Second."File Content");
        Second."Content Type" := "PA Content Type"::None;
        Second.Modify();
        WorkItems.RefreshWorkItems.Invoke();
        WorkItems.Filter.SetFilter("Agent Task ID", Format(Second."Agent Task ID", 0, 9));
        Assert.IsTrue(WorkItems.First(), 'Second invoice');

        // [THEN] Document access is disabled without hiding the independently retained original.
        Assert.IsFalse(WorkItems.OpenSource.Enabled(), 'No expired content');
        Assert.IsFalse(WorkItems.ViewPdf.Enabled(), 'No stale PDF');
        Assert.IsFalse(WorkItems.DownloadPdf.Enabled(), 'No stale download');
        Assert.IsFalse(WorkItems.PdfPreview.Visible(), 'Previous preview hidden');
        Assert.IsTrue(WorkItems.OpenEmail.Enabled(), 'Independent email action');
        WorkItems.OpenEmail.Invoke();
        Assert.IsTrue(LibraryVariableStorage.DequeueText().Contains('Shared invoice body'), 'Same original');

        // [WHEN] Independent Inbox cleanup removes the original.
        Inbox.Delete(true);
        WorkItems.Filter.SetFilter("Agent Task ID", Format(First."Agent Task ID", 0, 9));
        Assert.IsTrue(WorkItems.First(), 'Back to retained invoice');
        WorkItems.OpenSource.Invoke();

        // [THEN] The retained sibling offers its own PDF, never a new mailbox lookup.
        Assert.IsTrue(LibraryVariableStorage.DequeueText().Contains('saved PDF'), 'Offer retained PDF');
        LibraryVariableStorage.AssertEmpty();
        WorkItems.Close();
    end;

    [PageHandler]
    procedure ReviewEmail(var Review: TestPage "PA Email Review")
    begin
        LibraryVariableStorage.Enqueue(Review.EmailBody.Value());
        Review.Close();
    end;

    [ConfirmHandler]
    procedure DeclineSavedPdf(Question: Text[1024]; var Reply: Boolean)
    begin
        LibraryVariableStorage.Enqueue(Question);
        Reply := false;
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure TwoDocumentsAndOneRejection()
    var
        Entry: Record "PA Retention Entry";
        First: Record "Payables Agent Work Item";
        Second: Record "Payables Agent Work Item";
        Rejected: Record "Payables Agent Work Item";
        FirstTask: Record "Agent Task";
        SecondTask: Record "Agent Task";
        KpiBefore: Integer;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 659512] ADM-01, ADM-05, RET-07 Two PDFs share an original but have independent tasks and stable identities.
        Initialize();

        // [GIVEN] One email with two invoices and one without an attachment.
        Trial.ResetTrial();
        KpiBefore := ReceivedCount();
        Fake.AddItem('B', false);
        Commit();

        // [WHEN] The dispatcher handles both emails.
        Dispatcher.RunSource(Source, Fake);
        Assert.AreEqual(3, Stored.Count(), 'Two documents and one rejection');
        Stored.SetRange("Admission Status", "PA Work Item Admission Status"::Accepted);
        Assert.AreEqual(2, Stored.Count(), 'One admission per PDF');
        Stored.FindFirst();
        First := Stored;
        Stored.FindLast();
        Second := Stored;
        FirstTask.Get(First."Agent Task ID");
        SecondTask.Get(Second."Agent Task ID");
        Assert.AreEqual("Agent Task Billing Context"::Default, FirstTask."Billing Context", 'Normal billing');
        Assert.AreEqual("Agent Task Billing Context"::Default, SecondTask."Billing Context", 'Normal billing');
        Assert.AreEqual(First."Linked Record", Second."Linked Record", 'Shared email');
        Entry.SetRange("Linked Record", First."Linked Record");
        Entry.SetRange("Retention Type", "PA Retention Type"::"Stored Email");
        Assert.AreEqual(1, Entry.Count(), 'One shared email reference');
        Entry.FindFirst();
        Assert.AreEqual(0DT, Entry."Retention Starts At", 'No completion evidence');
        Entry.SetRange("Retention Type", "PA Retention Type"::"Work Item Document");
        Entry.SetRange("Linked Record", First.RecordId());
        Assert.AreEqual(1, Entry.Count(), 'First invoice reference');
        Entry.SetRange("Linked Record", Second.RecordId());
        Assert.AreEqual(1, Entry.Count(), 'Second invoice reference');
        Assert.AreNotEqual(FirstTask.ID, SecondTask.ID, 'Independent tasks');
        Assert.AreNotEqual(FirstTask."External ID", SecondTask."External ID", 'One external ID per work item');
        Stored.SetRange("Admission Status", "PA Work Item Admission Status"::Rejected);
        Stored.FindFirst();
        Rejected := Stored;
        Assert.AreEqual('No PDF attachment', Rejected."Rejection Reason", 'Whole email rejection');
        Assert.AreEqual(0, Rejected."Agent Task ID", 'No task for rejection');

        // [THEN] Repeating discovery does not replace any work item or task.
        Fake.AddItem('A', true);
        Fake.AddItem('B', false);
        Dispatcher.RunSource(Source, Fake);
        Stored.SetRange("Admission Status");
        Assert.AreEqual(3, Stored.Count(), 'No duplicate work items');
        VerifyLink(First, FirstTask);
        VerifyLink(Second, SecondTask);
        Assert.IsTrue(Stored.GetBySystemId(Rejected.SystemId), 'Same rejection');
        Assert.AreEqual(0, Trial.GetTrialInvoiceCount(), 'No trial charge');
        Assert.AreEqual(KpiBefore + 2, ReceivedCount(), 'Exactly two received tasks');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure AdmissionRestartsPerWorkItem()
    var
        First: Record "Payables Agent Work Item";
        Second: Record "Payables Agent Work Item";
        FirstTask: Record "Agent Task";
        SecondTask: Record "Agent Task";
        TempRows: Record "PA Work Item List Row" temporary;
        WorkItem: Codeunit "PA Work Item";
        Presentation: Codeunit "PA Work Item Presentation";
        KpiBefore: Integer;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] ADM-02, ADM-05, ADM-07, TXN-06 Only the failed task is retried, even if discovery fails.
        Initialize();

        // [GIVEN] Trial billing and a failure immediately after the second task is linked.
        Trial.ResetTrial();
        Trial.StartTrial();
        KpiBefore := ReceivedCount();
        Fake.AddItem('B', false);
        Fake.SetDocumentFailure('B', true);
        Fake.SetReceiptFailure('A', true);
        FailAssociationFor := 'second.pdf';
        Commit();
        BindSubscription(this);
        Dispatcher.RunSource(Source, Fake);
        UnbindSubscription(this);

        // [THEN] The first link survives. The second PDF survives without a task, charge or KPI.
        Stored.FindFirst();
        First := Stored;
        Stored.FindLast();
        Second := Stored;
        FirstTask.Get(First."Agent Task ID");
        Assert.AreEqual("Agent Task Billing Context"::Excluded, FirstTask."Billing Context", 'Trial billing excluded');
        Assert.AreEqual("PA Work Item Admission Status"::Received, Second."Admission Status", 'Retryable');
        Assert.AreEqual(0, Second."Agent Task ID", 'No partial task link');
        Assert.IsTrue(Second."File Content".HasValue(), 'Second PDF retained');
        Assert.AreEqual('Simulated association failure.', Second."Last Error", 'Failure persisted separately');
        Assert.AreEqual("PA Email Review Policy"::Unset, Second."Review Policy at Admission", 'No failed snapshot');
        Assert.AreEqual(0, CountMatchingTasks(Second), 'No orphan task');
        VerifyUsage(1, KpiBefore);
        Presentation.LoadRowsByState("PA Work Item State"::"Pending Processing", TempRows);
        TempRows.SetRange("Work Item ID", Second.SystemId);
        Assert.AreEqual(1, TempRows.Count(), 'Second invoice visible exactly once');

        // [WHEN] The dispatcher restarts and discovery fails.
        Clear(Dispatcher);
        SetManualRun();
        Fake.ResetOrder();
        Fake.SetReceiptFailure('A', false);
        Fake.SetDocumentFailure('B', false);
        Fake.SetDiscoveryFailure(true);
        Dispatcher.RunSource(Source, Fake);

        // [THEN] Only the missing task is created and even a direct replay is terminal.
        Assert.IsTrue((Fake.FirstReceiptPosition() > 0) and (Fake.FirstReceiptPosition() < Fake.FindPosition()), 'Receipt retried before discovery');
        Stored.SetRange("Item Id Prefix", 'B');
        Stored.FindFirst();
        Assert.AreEqual('No PDF attachment', Stored."Rejection Reason", 'Pending preparation also recovered');
        Stored.SetRange("Item Id Prefix");
        VerifyLink(First, FirstTask);
        Second.GetBySystemId(Second.SystemId);
        SecondTask.Get(Second."Agent Task ID");
        Assert.AreNotEqual(FirstTask.ID, SecondTask.ID, 'Independent tasks');
        Assert.AreEqual("Agent Task Billing Context"::Excluded, SecondTask."Billing Context", 'Recovered trial billing');
        Assert.AreEqual('', Second."Last Error", 'Retry cleared the error');
        Assert.AreEqual(1, CountMatchingTasks(Second), 'Exactly one recovered task');
        WorkItem.Load(Second.SystemId);
        Assert.AreEqual("PA Admission Result"::AlreadyAdmitted, Intake.AdmitForDispatch(WorkItem), 'Terminal replay');
        VerifyLink(Second, SecondTask);
        VerifyUsage(2, KpiBefore);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure FirstAdmissionFailureDoesNotBlockSibling()
    var
        Failed: Record "Payables Agent Work Item";
        Accepted: Record "Payables Agent Work Item";
        Task: Record "Agent Task";
        KpiBefore: Integer;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] ADM-07 Roll back a failed first association and continue to its sibling in the same run.
        Initialize();
        Trial.ResetTrial();
        Trial.StartTrial();
        KpiBefore := ReceivedCount();
        FailAssociationFor := 'first.pdf';
        Commit();
        BindSubscription(this);
        Dispatcher.RunSource(Source, Fake);
        UnbindSubscription(this);
        Stored.FindFirst();
        Failed := Stored;
        Stored.FindLast();
        Accepted := Stored;
        Assert.AreEqual(0, Failed."Agent Task ID", 'First task rolled back');
        Assert.AreEqual(0, CountMatchingTasks(Failed), 'No remaining task for first PDF');
        Assert.AreEqual(1, Failed."Admission Attempts", 'One failed attempt');
        Task.Get(Accepted."Agent Task ID");
        VerifyLink(Accepted, Task);
        VerifyUsage(1, KpiBefore);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure UnassociatedTaskBlocksOnlyItsOwnItem()
    var
        Conflicting: Record "Agent Task";
        Blocked: Record "Payables Agent Work Item";
        TempRows: Record "PA Work Item List Row" temporary;
        TaskBuilder: Codeunit "Agent Task Builder";
        WorkItem: Codeunit "PA Work Item";
        Presentation: Codeunit "PA Work Item Presentation";
        Setup: Codeunit "PA Setup";
        BlockedAt: DateTime;
        KpiBefore: Integer;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] ADM-06 A matching external ID without a valid link must not be adopted or retried.
        Initialize();

        // [GIVEN] A task with the correct external ID but no work item link.
        Trial.ResetTrial();
        Trial.StartTrial();
        KpiBefore := ReceivedCount();
        Commit();
        Fake.PrepareOnly(Source);
        Stored.FindFirst();
        WorkItem.Load(Stored.SystemId);
        Setup.LoadStoredOrDefaults();
        Conflicting := TaskBuilder.Initialize(Setup.GetUserSecurityId(), 'Unassociated task')
            .SetExternalId(WorkItem.GetAgentTaskExternalId()).Create(false, false);
        Commit();

        // [WHEN] Normal admission encounters the unrelated task.
        Dispatcher.RunSource(Source, Fake);
        Blocked.GetBySystemId(Stored.SystemId);
        Assert.IsTrue(Blocked."Admission Blocked", 'Conflict persisted');
        Assert.AreEqual(Conflicting.ID, Blocked."Conflicting Task ID", 'Investigation task');
        Assert.AreEqual(0, Blocked."Agent Task ID", 'No relink');
        Assert.AreNotEqual('', Blocked."Last Error", 'Investigation reason');
        Assert.AreEqual(1, CountMatchingTasks(Blocked), 'No second task');
        BlockedAt := Blocked.SystemModifiedAt;
        Presentation.LoadRowsByState("PA Work Item State"::"Needs Attention", TempRows);
        TempRows.SetRange("Work Item ID", Blocked.SystemId);
        Assert.AreEqual(1, TempRows.Count(), 'One conflict row');
        TempRows.FindFirst();
        Assert.AreEqual(Conflicting.ID, TempRows."Conflicting Task ID", 'Task ID shown separately');
        Assert.AreEqual(0, TempRows."Waiting Entry No.", 'Not a preparation retry');

        // [THEN] The sibling is admitted, and a restart never retries the conflict.
        Clear(Dispatcher);
        SetManualRun();
        Dispatcher.RunSource(Source, Fake);
        Blocked.GetBySystemId(Stored.SystemId);
        Assert.AreEqual(BlockedAt, Blocked.SystemModifiedAt, 'Blocked row not touched');
        Assert.AreEqual("PA Admission Result"::NeedsAttention, Intake.AdmitForDispatch(WorkItem), 'Replay returns conflict');
        Conflicting.Get(Conflicting.ID);
        Assert.AreEqual('Unassociated task', Conflicting.Title, 'Conflicting task unchanged');
        Assert.AreEqual(Conflicting.Status::Paused, Conflicting.Status, 'Task not started');
        VerifyUsage(1, KpiBefore);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure UnavailableAgentLeavesReceivedItem()
    var
        Setup: Record "Payables Agent Setup";
        WorkItem: Codeunit "PA Work Item";
        AgentId: Guid;
        ItemId: Guid;
        KpiBefore: Integer;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] ADM-03 Preserve the item and retry after the agent becomes available again.
        Initialize();

        // [GIVEN] The configured agent becomes unavailable after preparation.
        KpiBefore := ReceivedCount();
        Commit();
        Fake.PrepareOnly(Source);
        Stored.FindFirst();
        ItemId := Stored.SystemId;
        WorkItem.Load(ItemId);
        Setup.FindFirst();
        AgentId := Setup."User Security Id";
        Clear(Setup."User Security Id");
        Setup.Modify();

        // [WHEN] Admission cannot resolve the active agent.
        Assert.AreEqual("PA Admission Result"::RetryLater, Intake.AdmitForDispatch(WorkItem), 'Retryable inactivity');
        Stored.GetBySystemId(ItemId);
        Assert.AreEqual(0, Stored."Agent Task ID", 'No task');
        Assert.AreEqual("PA Work Item Admission Status"::Received, Stored."Admission Status", 'Still received');
        Assert.AreNotEqual('', Stored."Last Error", 'Explain pending state');
        Assert.AreEqual(KpiBefore, ReceivedCount(), 'No KPI');

        // [THEN] After recovery there is exactly one task for the item.
        Setup."User Security Id" := AgentId;
        Setup.Modify();
        Commit();
        Dispatcher.RunSource(Source, Fake);
        Stored.GetBySystemId(ItemId);
        Assert.AreEqual('', Stored."Last Error", 'Error cleared');
        Assert.AreEqual(1, CountMatchingTasks(Stored), 'One recovered task');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure AgentDeactivatedBetweenPreparationAndAdmission()
    var
        Waiting: Record "PA Waiting Item";
        TempRows: Record "PA Work Item List Row" temporary;
        AgentManagement: Codeunit Agent;
        Setup: Codeunit "PA Setup";
        Presentation: Codeunit "PA Work Item Presentation";
        WorkItemIds: List of [Guid];
        WorkItemId: Guid;
        AgentId: Guid;
        KpiBefore: Integer;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] ADM-03 Deactivation as preparation finishes preserves both invoices for the next run.
        Initialize();

        // [GIVEN] An active agent and one email with two PDFs.
        Trial.ResetTrial();
        Trial.StartTrial();
        KpiBefore := ReceivedCount();
        Setup.LoadStoredOrDefaults();
        AgentId := Setup.GetUserSecurityId();
        Assert.IsTrue(AgentManagement.IsActive(AgentId), 'Agent starts active');
        DeactivateAfterPreparationId := AgentId;
        Commit();

        // [WHEN] The waiting item reaches Done and the agent is deactivated before admission.
        BindSubscription(this);
        asserterror Dispatcher.RunSource(Source, Fake);
        Assert.ExpectedError('The source run is no longer active');
        Assert.ExpectedErrorCode('Dialog');
        UnbindSubscription(this);

        // [THEN] Preparation committed, the reservation was released and the supervisor can see both invoices.
        Assert.IsFalse(AgentManagement.IsActive(AgentId), 'Agent is inactive');
        Assert.IsTrue(Waiting.FindByItem(Source.Id, 'A'), 'Waiting item retained');
        Assert.AreEqual("PA Preparation State"::Done, Waiting."Preparation State", 'Preparation committed');
        Assert.AreEqual("PA Receipt State"::Confirmed, Waiting."Receipt State", 'Receipt confirmed');
        Source.Get(Source.Id);
        Assert.IsTrue(IsNullGuid(Source."Run ID"), 'Reservation released');
        Assert.AreEqual(2, Stored.Count(), 'Both work items retained');
        Presentation.LoadRowsByState("PA Work Item State"::"Pending Processing", TempRows);
        Stored.FindSet();
        repeat
            WorkItemIds.Add(Stored.SystemId);
            Assert.AreEqual("PA Work Item Admission Status"::Received, Stored."Admission Status", 'Awaiting admission');
            Assert.AreEqual(0, Stored."Agent Task ID", 'No task link');
            Assert.AreEqual(0, CountMatchingTasks(Stored), 'No orphan task');
            Assert.IsTrue(Stored."File Content".HasValue(), 'PDF retained');
            TempRows.SetRange("Work Item ID", Stored.SystemId);
            Assert.AreEqual(1, TempRows.Count(), 'One pending row per invoice');
            TempRows.FindFirst();
            Assert.AreEqual('The Payables Agent is not active.', TempRows."Last Error", 'Explain inactivity');
            Assert.AreEqual('Activate the Payables Agent to resume processing.', TempRows."Next Step", 'Explain recovery');
        until Stored.Next() = 0;
        VerifyUsage(0, KpiBefore);

        // [WHEN] The agent is reactivated and the dispatcher runs again with an empty inbox.
        AgentManagement.Activate(AgentId);
        Commit();
        Dispatcher.RunSource(Source, Fake);
        foreach WorkItemId in WorkItemIds do
            VerifyRecoveredInvoice(WorkItemId);
        VerifyUsage(2, KpiBefore);

        // [THEN] A further run never repeats receipt, preparation or admission.
        Dispatcher.RunSource(Source, Fake);
        Assert.AreEqual(2, Stored.Count(), 'No duplicate work items');
        foreach WorkItemId in WorkItemIds do
            VerifyRecoveredInvoice(WorkItemId);
        Assert.AreEqual(1, Fake.DocumentCount(), 'Prepared once');
        Assert.AreEqual(1, Fake.ReceiptCount(), 'Confirmed once');
        VerifyUsage(2, KpiBefore);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure SenderRejectionSurvivesReplay()
    var
        KnownSender: Record "PA Known Sender";
        WorkItem: Codeunit "PA Work Item";
        KpiBefore: Integer;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 659512] ADM-04, REV-03 A rejected sender consumes no task, trial invoice or KPI.
        Initialize();
        Trial.ResetTrial();
        Trial.StartTrial();
        KpiBefore := ReceivedCount();
        KnownSender."Source Id" := Source.Id;
        KnownSender.Email := 'supplier@example.com';
        KnownSender."Sender Policy" := "PA Sender Policy"::Reject;
        KnownSender.Insert();
        Commit();
        Dispatcher.RunSource(Source, Fake);
        Stored.FindFirst();
        Assert.AreEqual("PA Work Item Admission Status"::Rejected, Stored."Admission Status", 'Rejected by policy');
        Assert.AreNotEqual('', Stored."Rejection Reason", 'Rejection reason saved');
        KnownSender.Delete();
        WorkItem.Load(Stored.SystemId);
        Assert.AreEqual("PA Admission Result"::Rejected, Intake.AdmitForDispatch(WorkItem), 'Rejection is terminal');
        Assert.AreEqual(0, CountMatchingTasks(Stored), 'No task for rejected invoice');
        VerifyUsage(0, KpiBefore);
    end;

    local procedure Initialize()
    var
        EnvironmentInformation: Codeunit "Environment Information";
    begin
        Assert.IsFalse(EnvironmentInformation.CanStartSession(), 'Admission tests require test isolation to roll back task creation.');
        Clear(Fake);
        Fake.PrepareCompany();
        Fake.CreateSource(Source);
        Fake.AddItem('A', true);
        Fake.SetOriginal('A', Fake.CreateOriginal());
        SetManualRun();
        Stored.Reset();
        Stored.SetRange("Source Id", Source.Id);
    end;

    local procedure SetManualRun()
    var
        ActivationId: Guid;
    begin
        Dispatcher.SetRunContext(ActivationId, true);
    end;

    local procedure CountMatchingTasks(Item: Record "Payables Agent Work Item"): Integer
    var
        Task: Record "Agent Task";
        WorkItem: Codeunit "PA Work Item";
        Setup: Codeunit "PA Setup";
    begin
        Setup.LoadStoredOrDefaults();
        WorkItem.Load(Item.SystemId);
        Task.SetRange("Company Name", CompanyName());
        Task.SetRange("Agent User Security ID", Setup.GetUserSecurityId());
        Task.SetRange("External ID", WorkItem.GetAgentTaskExternalId());
        exit(Task.Count());
    end;

    local procedure ReceivedCount(): Integer
    var
        KPI: Record "Payables Agent KPI";
    begin
        exit(KPI.GetAggregateKPI("PA KPI Scenario"::"Agent Tasks Received").Count);
    end;

    local procedure VerifyUsage(Expected: Integer; KpiBefore: Integer)
    begin
        Assert.AreEqual(Expected, Trial.GetTrialInvoiceCount(), 'Trial count');
        Assert.AreEqual(KpiBefore + Expected, ReceivedCount(), 'Received-task KPI');
    end;

    local procedure VerifyRecoveredInvoice(WorkItemId: Guid)
    var
        Item: Record "Payables Agent Work Item";
        Task: Record "Agent Task";
    begin
        Item.GetBySystemId(WorkItemId);
        Assert.AreEqual("PA Work Item Admission Status"::Accepted, Item."Admission Status", 'Original invoice admitted');
        Assert.AreEqual('', Item."Last Error", 'No remaining admission error');
        Assert.AreEqual(1, CountMatchingTasks(Item), 'Exactly one task for the original invoice');
        Task.Get(Item."Agent Task ID");
        VerifyLink(Item, Task);
    end;

    local procedure VerifyLink(Previous: Record "Payables Agent Work Item"; Task: Record "Agent Task")
    var
        TaskMessage: Record "Agent Task Message";
        WorkItem: Codeunit "PA Work Item";
    begin
        Assert.IsTrue(WorkItem.Load(Previous.SystemId), 'Same work item');
        Assert.AreEqual(Task.ID, WorkItem.GetAgentTaskId(), 'Same task');
        Assert.AreEqual("PA Email Review Policy"::Always, Previous."Review Policy at Admission", 'Policy snapshot');
        Assert.AreEqual(WorkItem.GetAgentTaskExternalId(), Task."External ID", 'Task external ID');
        TaskMessage.SetRange("Task ID", Task.ID);
        TaskMessage.FindFirst();
        Assert.IsTrue(TaskMessage."Requires Review", 'Always policy');
        Assert.AreEqual(Task."External ID", TaskMessage."External ID", 'Message external ID');
    end;

    [EventSubscriber(ObjectType::Table, Database::"PA Waiting Item", 'OnAfterModifyEvent', '', false, false)]
    local procedure InterruptReceiptConfirmation(var Rec: Record "PA Waiting Item"; var xRec: Record "PA Waiting Item"; RunTrigger: Boolean)
    begin
        if InterruptConfirmation and (Rec."Source Id" = Source.Id) and (Rec."Receipt State" = "PA Receipt State"::Confirmed) then
            Error('Interrupted receipt confirmation');
    end;

    [EventSubscriber(ObjectType::Table, Database::"PA Waiting Item", 'OnAfterModifyEvent', '', false, false)]
    local procedure DeactivateAfterPreparation(var Rec: Record "PA Waiting Item"; var xRec: Record "PA Waiting Item"; RunTrigger: Boolean)
    var
        AgentManagement: Codeunit Agent;
        AgentId: Guid;
    begin
        if IsNullGuid(DeactivateAfterPreparationId) or (Rec."Source Id" <> Source.Id) then
            exit;
        if Rec."Preparation State" <> "PA Preparation State"::Done then
            exit;
        AgentId := DeactivateAfterPreparationId;
        Clear(DeactivateAfterPreparationId);
        AgentManagement.Deactivate(AgentId);
    end;

    [EventSubscriber(ObjectType::Table, Database::"Payables Agent Work Item", 'OnAfterModifyEvent', '', false, false)]
    local procedure FailAfterAssociation(var Rec: Record "Payables Agent Work Item"; var xRec: Record "Payables Agent Work Item"; RunTrigger: Boolean)
    begin
        if (Rec."Source Id" = Source.Id) and (Rec."File Name" = FailAssociationFor) and (Rec."Agent Task ID" <> 0) then
            Error('Simulated association failure.');
    end;
#endif
}
