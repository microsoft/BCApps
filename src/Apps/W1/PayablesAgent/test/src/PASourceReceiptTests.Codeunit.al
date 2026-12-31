// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace System.Test.Agents.PayablesAgent;

using Microsoft.Agent.PayablesAgent;
using System.Agents;
using System.Email;

codeunit 134432 "PA Source Receipt Tests"
{
    Subtype = Test;
    TestType = IntegrationTest;
    RequiredTestIsolation = Disabled;
    TestPermissions = Disabled;
    TestHttpRequestPolicy = BlockOutboundRequests;
    Access = Internal;

    var
        Source: Record "PA Source Setup";
        Assert: Codeunit Assert;
        Fake: Codeunit "PA Fake Source";
        Trial: Codeunit "PA Trial";
        ActivationId: Guid;
        TrialBefore: Integer;
        KpiBefore: Integer;
        FirstTaskId: BigInteger;
        SecondTaskId: BigInteger;

#if not CLEAN30
    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    [HandlerFunctions('ConfirmStopRetrying')]
    procedure RediscoveryAfterManualResolution()
    var
        Resolution: Record "PA Receipt Resolution";
        Failure: Text;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 659512] ACK-10 Resolve, rediscover, fail again and retry without duplicating work or losing the audit.
        asserterror CheckResolutionReplay();
        Failure := Fake.CleanupScenario();
        Resolution.SetRange("Source Id", Source.Id);
        Resolution.SetRange("Resolved By", UserSecurityId());
        Resolution.SetRange(Reason, Format(Source.Id));
        Resolution.DeleteAll();
        Commit();
        Assert.AreEqual('', Failure, 'Manual resolution replay');
    end;

    local procedure CheckResolutionReplay()
    var
        Receipts: Codeunit "PA Source Receipts";
        Waiting: Record "PA Waiting Item";
        Resolution: Record "PA Receipt Resolution";
        History: Record "Payables Agent Work Item";
        FirstId: Guid;
        SecondId: Guid;
        IntakeTime: DateTime;
    begin
        Initialize();

        // [GIVEN] An operator resolves a failed tag after both PDFs have been saved.
        Fake.AddItem('A', true);
        Fake.SetOriginal('A', Fake.CreateOriginal());
        Fake.SetReceiptFailure('A', true);
        Commit();
        Fake.PrepareOnly(Source);
        Assert.IsTrue(Waiting.FindByItem(Source.Id, 'A'), 'First intake');
        IntakeTime := Waiting."First Intake At";
        History.SetRange("Source Id", Source.Id);
        History.FindFirst();
        FirstId := History.SystemId;
        History.FindLast();
        SecondId := History.SystemId;
        Receipts.ResolveReceipt(Waiting."Entry No.", Format(Source.Id));
        Commit();

        // [WHEN] The same ID returns without a tag and tagging fails once more.
        Fake.PrepareOnly(Source);
        Waiting.Get(Waiting."Entry No.");
        Assert.AreEqual("PA Receipt State"::Pending, Waiting."Receipt State", 'New pending receipt');
        Fake.SetReceiptFailure('A', false);
        Fake.PrepareOnly(Source);

        // [THEN] Only the receipt changes. History, quota and the original audit remain.
        Waiting.Get(Waiting."Entry No.");
        Assert.AreEqual("PA Receipt State"::Confirmed, Waiting."Receipt State", 'Confirmed on retry');
        Assert.AreEqual(IntakeTime, Waiting."First Intake At", 'No new quota usage');
        Assert.AreEqual(1, Fake.DocumentCount(), 'Prepared once');
        Assert.AreEqual(2, History.Count(), 'Two PDFs only');
        Assert.IsTrue(History.GetBySystemId(FirstId), 'First invoice');
        Assert.IsTrue(History.GetBySystemId(SecondId), 'Second invoice');
        Resolution.SetRange("Source Id", Source.Id);
        Assert.AreEqual(1, Resolution.Count(), 'Resolution survives replay');
        Fake.CompleteScenario();
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure OldPendingRejectionAtQuota()
    var
        Failure: Text;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 659512] RET-03, RET-04, RET-05 Retries keep a rejected original until a successful tag even at quota.
        asserterror CheckOldPendingRejection();
        Failure := Fake.CleanupScenario();
        Commit();
        Assert.AreEqual('', Failure, 'Pending rejection at quota');
    end;

    local procedure CheckOldPendingRejection()
    var
        Waiting: Record "PA Waiting Item";
        History: Record "Payables Agent Work Item";
        Inbox: Record "Email Inbox";
        Dispatcher: Codeunit "PA Source Dispatcher";
        Link: RecordId;
        RejectionId: Guid;
        FindPosition: Integer;
    begin
        Initialize();

        // [GIVEN] Two tagging attempts fail with the same rejected email still in the inbox.
        Link := Fake.CreateOriginal();
        Fake.AddItem('A', false);
        Fake.SetOriginal('A', Link);
        Fake.SetReceiptFailure('A', true);
        Commit();
        Fake.PrepareOnly(Source);
        History.SetRange("Source Id", Source.Id);
        History.FindFirst();
        RejectionId := History.SystemId;
        Fake.PrepareOnly(Source);
        Assert.IsTrue(Inbox.Get(Link), 'Keep the original');
        Assert.IsTrue(Waiting.FindByItem(Source.Id, 'A'), 'Keep the receipt');
        Waiting."Completed At" := CurrentDateTime() - 691200000;
        Waiting."First Intake At" := Waiting."Completed At";
        Waiting.Modify();
        Clear(Waiting);
        Waiting."Source Id" := Source.Id;
        Waiting."Item Id" := 'quota';
        Waiting."First Intake At" := CurrentDateTime();
        Waiting."Attachment Count" := 500;
        Waiting."Preparation State" := "PA Preparation State"::Done;
        Waiting."Completed At" := CurrentDateTime();
        Waiting.Insert(true);
        Commit();

        // [WHEN] A new dispatcher run succeeds in tagging while discovery is suppressed.
        FindPosition := Fake.FindPosition();
        Fake.SetReceiptFailure('A', false);
        Dispatcher.SetRunContext(ActivationId, true);
        Dispatcher.RunSource(Source, Fake);

        // [THEN] The original and old waiting entry are removed, but the rejection remains.
        Assert.AreEqual(FindPosition, Fake.FindPosition(), 'No retrieval at quota');
        Assert.AreEqual(3, Fake.ReceiptCount(), 'Retry pending before discovery');
        Assert.IsFalse(Inbox.Get(Link), 'Released after tagging');
        Assert.IsFalse(Waiting.FindByItem(Source.Id, 'A'), 'Old resolved receipt expired');
        Assert.AreEqual(1, History.Count(), 'One rejection');
        Assert.IsTrue(History.GetBySystemId(RejectionId), 'Same rejection');
        Fake.CompleteScenario();
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure ConsecutiveReceiptErrorsWarnOnce()
    var
        Failure: Text;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 659512] ACK-03 Warn on the second run, not the second item. Preserve unrelated errors.
        asserterror CheckReceiptWarning();
        Failure := Fake.CleanupScenario();
        Commit();
        Assert.AreEqual('', Failure, 'Receipt warning');
    end;

    local procedure CheckReceiptWarning()
    begin
        Initialize();

        // [GIVEN] Two failed receipts in one partial batch.
        Fake.AddItem('A', false);
        Fake.AddItem('B', false);
        Fake.SetReceiptFailure('A', true);
        Fake.SetReceiptFailure('B', true);
        Commit();
        Fake.PrepareOnly(Source);
        Source.Get(Source.Id);
        Assert.IsFalse(Source."Receipt Warning", 'First partial failure');
        Assert.AreNotEqual('', Source."Last Receipt Error", 'Record first failure');
        Assert.AreEqual(2, Source.PendingReceiptCount(), 'Pending count');

        // [WHEN] The next run also fails.
        Fake.PrepareOnly(Source);
        Source.Get(Source.Id);
        Assert.IsTrue(Source."Receipt Warning", 'Consecutive failures');
        Fake.SetReceiptFailure('A', false);
        Fake.SetReceiptFailure('B', false);
        Fake.SetDiscoveryFailure(true);
        Fake.PrepareOnly(Source);

        // [THEN] Only the receipt warning clears.
        Source.Get(Source.Id);
        Assert.IsFalse(Source."Receipt Warning", 'Resolved');
        Assert.AreEqual('', Source."Last Receipt Error", 'No outstanding tagging error');
        Assert.AreEqual(0, Source.PendingReceiptCount(), 'No pending receipts');
        Assert.AreNotEqual('', Source."Last Retrieval Error", 'Keep retrieval error');
        Fake.CompleteScenario();
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure OnlySettledItemsExpireAfterSevenDays()
    var
        Failure: Text;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 659512] TXN-09 Waiting cleanup at quota preserves pending receipts, paused work and history.
        asserterror CheckWaitingCleanup();
        Failure := Fake.CleanupScenario();
        Commit();
        Assert.AreEqual('', Failure, 'Waiting cleanup');
    end;

    local procedure CheckWaitingCleanup()
    var
        Waiting: Record "PA Waiting Item";
        History: Record "Payables Agent Work Item";
        Inbox: Record "Email Inbox";
        RunManagement: Codeunit "PA Source Run Management";
        Cleanup: Codeunit "PA Waiting List Cleanup";
        AtTime: DateTime;
    begin
        Initialize();

        // [GIVEN] A full attachment allowance and four different waiting states.
        AtTime := CreateDateTime(WorkDate(), 120000T);
        Waiting."Source Id" := Source.Id;
        Waiting."Linked Record" := Fake.CreateOriginal();
        Waiting."Preparation State" := "PA Preparation State"::Done;
        Waiting."Completed At" := AtTime - 604800000;
        Waiting."Receipt State" := "PA Receipt State"::Confirmed;
        Waiting."Item Id" := 'confirmed';
        Waiting.Insert(true);
        History."Source Id" := Source.Id;
        History."Source Item Id" := Waiting."Item Id";
        History."Linked Record" := Waiting."Linked Record";
        History.Insert(true);
        Waiting."Entry No." := 0;
        Waiting."Item Id" := 'resolved';
        Waiting."Receipt State" := "PA Receipt State"::ManuallyResolved;
        Waiting.Insert(true);
        Waiting."Entry No." := 0;
        Waiting."Item Id" := 'pending';
        Waiting."Receipt State" := "PA Receipt State"::Pending;
        Waiting.Insert(true);
        Waiting."Entry No." := 0;
        Waiting."Item Id" := 'paused';
        Waiting."Receipt State" := "PA Receipt State"::Confirmed;
        Waiting."Preparation State" := "PA Preparation State"::NeedsAttention;
        Waiting."First Intake At" := AtTime;
        Waiting."Attachment Count" := 500;
        Waiting."Completed At" := 0DT;
        Waiting.Insert(true);
        Commit();

        // [WHEN] Cleanup runs just before and exactly at the seven-day boundary.
        Assert.IsTrue(RunManagement.TryAcquireRun(Source.Id, ActivationId, true), 'Run acquired');
        Cleanup.RemoveCompleted(RunManagement, AtTime - 1000);
        Waiting.SetRange("Source Id", Source.Id);
        Assert.AreEqual(4, Waiting.Count(), 'Not yet seven days old');
        Cleanup.RemoveCompleted(RunManagement, AtTime);
        RunManagement.ReleaseRun();

        // [THEN] Only the two settled rows expire. No provider cleanup is performed.
        Assert.AreEqual(2, Waiting.Count(), 'Two rows retained');
        Assert.IsTrue(Waiting.FindByItem(Source.Id, 'pending'), 'Receipt outstanding');
        Assert.IsTrue(Waiting.FindByItem(Source.Id, 'paused'), 'Preparation outstanding');
        Assert.IsTrue(History.Get(History."Entry No."), 'Work history retained');
        Assert.IsTrue(Inbox.Get(History."Linked Record"), 'Original retained');
        Fake.CompleteScenario();
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure AdmissionSurvivesSessionRestart()
    var
        Task: Record "Agent Task";
        Stored: Record "Payables Agent Work Item";
        Worker: Record "PA Source Session";
        Failure: Text;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 659512] ADM-02, ADM-05, SND-05 Resume admission and exercise the sender writer from two independent sessions.
        asserterror CheckAdmissionRestart();
        Failure := Fake.CleanupScenario();
        Commit();
        Assert.AreEqual('', Failure, 'Independent admission restart');
        SelectLatestVersion();
        VerifyUsage(0);
        Stored.SetRange("Source Id", Source.Id);
        Assert.IsTrue(Stored.IsEmpty(), 'The test work items were removed');
        Worker.SetRange("Run Id", Source.Id);
        Assert.IsTrue(Worker.IsEmpty(), 'The test sessions and usage markers were removed');
        Task.Get(FirstTaskId);
        Assert.AreEqual(Task.Status::"Stopped by User", Task.Status, 'First test task stopped');
        Task.Get(SecondTaskId);
        Assert.AreEqual(Task.Status::"Stopped by User", Task.Status, 'Second test task stopped');
    end;

    local procedure CheckAdmissionRestart()
    var
        Worker: Record "PA Source Session";
        First: Record "Payables Agent Work Item";
        Second: Record "Payables Agent Work Item";
        Waiting: Record "PA Waiting Item";
        TempPending: Record "PA Work Item List Row" temporary;
        Collection: Codeunit "PA Work Item Collection";
        Presentation: Codeunit "PA Work Item Presentation";
        Counts: Dictionary of [Enum "PA Work Item State", Integer];
        Original: RecordId;
        FirstSessionId: Integer;
        RecoverySessionId: Integer;
        ReplaySessionId: Integer;
    begin
        Initialize();
        Fake.PrepareRestart(Source);
        Original := Fake.CreateOriginal();
        TrialBefore := Trial.GetTrialInvoiceCount();
        KpiBefore := ReceivedCount();

        // [GIVEN] Session 1 commits both PDFs, admits just the first, releases its claim and exits.
        FirstSessionId := Worker.RunAdmissionWorker(Source.Id, Original, 1);
        Assert.AreNotEqual(SessionId(), FirstSessionId, 'Observer is independent of the first worker');
        First.SetRange("Source Id", Source.Id);
        Assert.AreEqual(2, First.Count(), 'Two prepared PDFs');
        First.FindFirst();
        Second.Copy(First);
        Second.FindLast();
        FirstTaskId := First."Agent Task ID";
        VerifyTask(First, FirstTaskId);
        Assert.AreEqual(Original, First."Linked Record", 'First PDF belongs to the email');
        Assert.AreEqual(Original, Second."Linked Record", 'Second PDF belongs to the email');
        Assert.AreEqual("PA Work Item Admission Status"::Received, Second."Admission Status", 'Second PDF still pending');
        Assert.AreEqual(0, Second."Admission Attempts", 'The second admission never started');
        Assert.AreEqual(0, Second."Agent Task ID", 'No second link');
        VerifyTaskCount(Second, 0);
        Assert.IsTrue(Waiting.FindByItem(Source.Id, 'A'), 'Original saved');
        Assert.AreEqual("PA Receipt State"::Confirmed, Waiting."Receipt State", 'Email already tagged');
        Assert.AreEqual("PA Preparation State"::Done, Waiting."Preparation State", 'Preparation already committed');
        VerifyUsage(1);
        Collection.GetCountsByState(Counts);
        Presentation.LoadRowsByState("PA Work Item State"::"Pending Processing", TempPending);
        Assert.AreEqual(Counts.Get("PA Work Item State"::"Pending Processing"), TempPending.Count(), 'Pending cue matches the list');
        TempPending.SetRange("Work Item ID", Second.SystemId);
        Assert.AreEqual(1, TempPending.Count(), 'The supervisor sees the unadmitted invoice once');

        // [WHEN] A new session runs the dispatcher with an empty inbox.
        RecoverySessionId := Worker.RunAdmissionWorker(Source.Id, Original, 2);
        Assert.AreNotEqual(FirstSessionId, RecoverySessionId, 'Recovery runs in a different session');
        Second.GetBySystemId(Second.SystemId);
        SecondTaskId := Second."Agent Task ID";
        Assert.AreNotEqual(FirstTaskId, SecondTaskId, 'Each PDF has its own task');
        VerifyBothAdmissions(First, Second);

        // [THEN] A further independent run keeps both links and adds no charge or KPI.
        ReplaySessionId := Worker.RunAdmissionWorker(Source.Id, Original, 3);
        Assert.AreNotEqual(RecoverySessionId, ReplaySessionId, 'Replay ran independently');
        VerifyBothAdmissions(First, Second);
        CheckConcurrentSenderWrites(First, Second);
        Fake.CompleteScenario();
    end;

    local procedure CheckConcurrentSenderWrites(First: Record "Payables Agent Work Item"; Second: Record "Payables Agent Work Item")
    var
        Worker: Record "PA Source Session";
        Sender: Record "PA Known Sender";
        BackgroundSessions: Codeunit "Background Sessions Test Lib";
        FirstSession: Integer;
        SecondSession: Integer;
    begin
        // Test the writer only. The tasks remain awaiting review; no execution event is fabricated.
        Worker."Run Id" := CreateGuid();
        Worker."Source Id" := Source.Id;
        Worker.Operation := Worker.Operation::RegisterSender;
        Worker.Worker := 1;
        Worker."Work Item Id" := First.SystemId;
        Worker.Insert();
        Worker.Worker := 2;
        Worker."Work Item Id" := Second.SystemId;
        Worker.Insert();
        Commit();
        Worker.Get(Worker."Run Id", 1);
        FirstSession := Worker.StartWorker();
        Worker.Get(Worker."Run Id", 2);
        SecondSession := Worker.StartWorker();
        BackgroundSessions.WaitEnd(FirstSession, true);
        BackgroundSessions.WaitEnd(SecondSession, true);
        SelectLatestVersion();
        Worker.Get(Worker."Run Id", 1);
        Assert.AreEqual(FirstSession, Worker."Owner Session Id", 'First writer finished');
        Worker.Get(Worker."Run Id", 2);
        Assert.AreEqual(SecondSession, Worker."Owner Session Id", 'Second writer finished');
        Sender.SetRange("Source Id", Source.Id);
        Assert.AreEqual(1, Sender.Count(), 'One sender for both tasks');
        Sender.FindFirst();
        Assert.AreEqual("PA Sender Policy"::Ask, Sender."Sender Policy", 'Admitted under Always');
    end;

    local procedure VerifyBothAdmissions(First: Record "Payables Agent Work Item"; Second: Record "Payables Agent Work Item")
    begin
        First.SetRange("Source Id", Source.Id);
        Assert.AreEqual(2, First.Count(), 'Still two work items');
        First.GetBySystemId(First.SystemId);
        Second.GetBySystemId(Second.SystemId);
        VerifyTask(First, FirstTaskId);
        VerifyTask(Second, SecondTaskId);
        VerifyUsage(2);
    end;

    local procedure VerifyTask(Item: Record "Payables Agent Work Item"; ExpectedTaskId: BigInteger)
    var
        Task: Record "Agent Task";
        TaskMessage: Record "Agent Task Message";
        WorkItem: Codeunit "PA Work Item";
    begin
        Assert.AreNotEqual(0, ExpectedTaskId, 'Nonzero task ID');
        Assert.AreEqual("PA Work Item Admission Status"::Accepted, Item."Admission Status", 'Admitted PDF');
        Assert.AreEqual(ExpectedTaskId, Item."Agent Task ID", 'Original task ID retained');
        Task.Get(ExpectedTaskId);
        WorkItem.Load(Item.SystemId);
        Assert.AreEqual(WorkItem.GetAgentTaskExternalId(), Task."External ID", 'Task matches the PDF');
        Assert.AreEqual("Agent Task Billing Context"::Excluded, Task."Billing Context", 'Trial usage only');
        TaskMessage.SetRange("Task ID", Task.ID);
        TaskMessage.FindFirst();
        Assert.IsTrue(TaskMessage."Requires Review", 'No automatic processing');
        VerifyTaskCount(Item, 1);
    end;

    local procedure VerifyTaskCount(Item: Record "Payables Agent Work Item"; Expected: Integer)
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
        Assert.AreEqual(Expected, Task.Count(), 'Exact task count for the invoice');
    end;

    local procedure ReceivedCount(): Integer
    var
        KPI: Record "Payables Agent KPI";
    begin
        exit(KPI.GetAggregateKPI("PA KPI Scenario"::"Agent Tasks Received").Count);
    end;

    local procedure VerifyUsage(Expected: Integer)
    begin
        Assert.AreEqual(TrialBefore + Expected, Trial.GetTrialInvoiceCount(), 'Trial usage');
        Assert.AreEqual(KpiBefore + Expected, ReceivedCount(), 'Received-task KPI');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure RediscoveredSuccessfulRetryIsConfirmed()
    var
        Failure: Text;
    begin
        asserterror CheckRediscoveredRetry();
        Failure := Fake.CleanupScenario();
        Commit();
        Assert.AreEqual('', Failure, 'Rediscovery after retry');
    end;

    local procedure CheckRediscoveredRetry()
    var
        Waiting: Record "PA Waiting Item";
        OriginalId: Guid;
        AttemptsAfterFailure: Integer;
        RowCount: Integer;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] TXN-03 Rediscovery after a successful retry must not strand a pending receipt.
        Initialize();

        // [GIVEN] The same untagged ID is found again after a failed retry.
        Fake.AddItem('A', true);
        Fake.SetReceiptFailure('A', true);
        Commit();
        Fake.PrepareOnly(Source);
        Waiting.SetRange("Source Id", Source.Id);
        Waiting.FindFirst();
        OriginalId := Waiting.SystemId;
        Fake.PrepareOnly(Source);
        AttemptsAfterFailure := Fake.ReceiptCount();

        // [WHEN] The next retry succeeds, but the provider returns the ID again in this batch.
        Fake.SetReceiptFailure('A', false);
        Fake.ReturnConfirmedItems();
        Fake.PrepareOnly(Source);
        RowCount := Waiting.Count();
        Waiting.FindFirst();

        // [THEN] Only the failed retry was deferred. The rediscovered receipt is confirmed.
        Assert.AreEqual(2, AttemptsAfterFailure, 'Failed retry attempted only once per run');
        Assert.AreEqual(1, RowCount, 'No duplicate intake');
        Assert.AreEqual(OriginalId, Waiting.SystemId, 'Same waiting item');
        Assert.AreEqual("PA Receipt State"::Confirmed, Waiting."Receipt State", 'No stranded pending receipt');
        Assert.AreEqual(4, Fake.ReceiptCount(), 'Retag after rediscovery');
        Fake.CompleteScenario();
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure RestartAroundReceipt()
    var
        Failure: Text;
    begin
        asserterror CheckRestartAroundReceipt();
        Failure := Fake.CleanupScenario();
        Commit();
        Assert.AreEqual('', Failure, 'Receipt restart');
    end;

    local procedure CheckRestartAroundReceipt()
    var
        Before: Record "PA Source Session";
        After: Record "PA Source Session";
        Restarted: Record "PA Source Session";
        Stored: Record "Payables Agent Work Item";
        Discovery: Codeunit "PA Source Discovery";
        Receipts: Codeunit "PA Source Receipts";
        RunManagement: Codeunit "PA Source Run Management";
        ReceiptPosition: Integer;
        FindPosition: Integer;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] TXN-03, TXN-04 Restart on each side of the receipt transaction.
        Initialize();

        // [GIVEN] Stop after committing the discovered item but before tagging.
        Fake.AddItem('A', true);
        Commit();
        Assert.IsTrue(RunManagement.TryAcquireRun(Source.Id, ActivationId, true), 'Claim source');
        Discovery.FindItems(RunManagement, Fake);
        RunManagement.ReleaseRun();
        Before.Observe(Source.Id);

        // [WHEN] Resume only through tagging. Interrupt before preparation, then run the whole pipeline.
        Fake.ResetOrder();
        Assert.IsTrue(RunManagement.TryAcquireRun(Source.Id, ActivationId, true), 'Claim for receipt retry');
        Receipts.RetryPending(RunManagement, Fake);
        Discovery.FindItems(RunManagement, Fake);
        Receipts.ConfirmNew(RunManagement, Fake);
        RunManagement.ReleaseRun();
        ReceiptPosition := Fake.FirstReceiptPosition();
        FindPosition := Fake.FindPosition();
        After.Observe(Source.Id);
        Stored.SetRange("Source Id", Source.Id);
        Assert.IsTrue(Stored.IsEmpty(), 'No preparation before restart');
        Fake.PrepareOnly(Source);
        Restarted.Observe(Source.Id);

        // [THEN] A second session sees the same item pending, confirmed and finally prepared.
        Assert.AreEqual(1, Before."Waiting Count", 'Committed before receipt');
        Assert.AreEqual("PA Receipt State"::Pending, Before."Receipt State", 'Pending on interruption');
        Assert.IsTrue((ReceiptPosition > 0) and (ReceiptPosition < FindPosition), 'Retry before discovery');
        Assert.AreEqual("PA Receipt State"::Confirmed, After."Receipt State", 'Receipt persisted');
        Assert.AreEqual(Before."Waiting Id", After."Waiting Id", 'Same waiting item');
        Assert.AreEqual(After."Waiting Id", Restarted."Waiting Id", 'Same item on restart');
        Assert.AreEqual("PA Preparation State"::New, After."Preparation State", 'Pending at interruption');
        Assert.AreEqual("PA Preparation State"::Done, Restarted."Preparation State", 'Saved mail prepared');
        Assert.AreEqual(2, Stored.Count(), 'Both retained PDFs recovered');
        Assert.AreEqual(1, Fake.DocumentCount(), 'Prepared exactly once');
        Assert.AreEqual(1, Fake.ReceiptCount(), 'No repeated confirmed receipt');
        Fake.CompleteScenario();
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure FailedReceiptDoesNotBlockOtherItems()
    var
        Failure: Text;
    begin
        asserterror CheckFailedReceipt();
        Failure := Fake.CleanupScenario();
        Commit();
        Assert.AreEqual('', Failure, 'Receipt isolation');
    end;

    local procedure CheckFailedReceipt()
    var
        Waiting: Record "PA Waiting Item";
        Pending: Record "PA Waiting Item";
        Confirmed: Record "PA Waiting Item";
        Recovered: Record "PA Source Session";
        InitialAttempts: Integer;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] TXN-03 Each tagged item is durable; retry one failed receipt without rediscovery.
        Initialize();

        // [GIVEN] A fails while B succeeds.
        Fake.AddItem('A', true);
        Fake.AddItem('B', false);
        Fake.SetReceiptFailure('A', true);
        Fake.ObserveReceipts();
        Commit();

        // [WHEN] Recover on a later run.
        Fake.PrepareOnly(Source);
        InitialAttempts := Fake.ReceiptCount();
        Waiting.SetRange("Source Id", Source.Id);
        Waiting.SetRange("Receipt State", "PA Receipt State"::Pending);
        Waiting.FindFirst();
        Pending := Waiting;
        Waiting.SetRange("Receipt State", "PA Receipt State"::Confirmed);
        Waiting.FindFirst();
        Confirmed := Waiting;
        Fake.SetReceiptFailure('A', false);
        Fake.PrepareOnly(Source);
        Recovered.Observe(Source.Id);

        // [THEN] The durable pending receipt was attempted once per run.
        Assert.AreEqual('A', Pending."Item Id", 'Only A failed');
        Assert.AreNotEqual('', Pending."Last Receipt Error", 'Persist receipt error');
        Assert.AreEqual('B', Confirmed."Item Id", 'B continued');
        Assert.AreEqual(2, InitialAttempts, 'One attempt per item');
        Assert.AreEqual(3, Fake.ReceiptCount(), 'Only A retried');
        Assert.AreEqual(2, Recovered."Waiting Count", 'No new waiting rows');
        Assert.AreEqual(0, Recovered."Pending Count", 'All confirmed');
        Assert.AreEqual(0, Fake.PrematureReceipts(), 'No receipt before durable storage');
        Fake.CompleteScenario();
    end;

    local procedure Initialize()
    begin
        Clear(Fake);
        Fake.PrepareCompany();
        Fake.CreateSource(Source);
    end;

    [ConfirmHandler]
    procedure ConfirmStopRetrying(Question: Text[1024]; var Reply: Boolean)
    begin
        Reply := true;
    end;
#endif
}
