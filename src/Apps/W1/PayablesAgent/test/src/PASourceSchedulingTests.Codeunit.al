// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace System.Test.Agents.PayablesAgent;

using Microsoft.Agent.PayablesAgent;
using System.Environment;

codeunit 134434 "PA Source Scheduling Tests"
{
    Access = Internal;
    Subtype = Test;
    TestType = IntegrationTest;
    TestPermissions = Disabled;
    RequiredTestIsolation = Disabled;
    TestHttpRequestPolicy = BlockOutboundRequests;

    var
        Fake: Codeunit "PA Fake Source";
        Assert: Codeunit Assert;
        BackgroundSessions: Codeunit "Background Sessions Test Lib";

#if not CLEAN30
    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure StaleActivationCannotReschedule()
    var
        Schedule: Record "PA Retrieval Schedule";
        Prior: Record "PA Retrieval Schedule";
        Current: Record "PA Retrieval Schedule";
        ScheduledTask: Record "Scheduled Task";
        Scheduler: Codeunit "PA Source Scheduler";
        Recovery: Codeunit "PA Source Recovery";
        Dispatcher: Codeunit "PA Source Dispatcher";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 659512] SCH-04, SCH-05, SCH-06, SCH-07 Old callbacks cannot replace tasks after a new activation.
        Clear(Fake);
        Fake.PrepareCompany();
        Assert.IsTrue(Schedule.IsEmpty(), 'Requires no existing retrieval schedule');

        // [GIVEN] A rollback-only schedule with a dispatcher and recovery task.
        Scheduler.Activate();
        Prior.FindFirst();
        Assert.IsTrue(ScheduledTask.Get(Prior."Scheduled Task ID"), 'Dispatcher created');
        Assert.AreEqual(Prior.RecordId(), ScheduledTask.Record, 'Activation record');
        Assert.AreEqual(UserId(), ScheduledTask."User Name", 'Activating user');
        Assert.IsTrue(ScheduledTask.Get(Prior."Recovery Task ID"), 'Recovery created');
        Assert.AreEqual(Prior.RecordId(), ScheduledTask.Record, 'Recovery activation');
        Scheduler.Activate();
        Assert.AreEqual(1, Schedule.Count(), 'No duplicate schedule');
        Scheduler.Deactivate();
        Assert.IsFalse(TaskScheduler.TaskExists(Prior."Scheduled Task ID"), 'Dispatcher canceled');
        Assert.IsFalse(TaskScheduler.TaskExists(Prior."Recovery Task ID"), 'Recovery canceled');
        Recovery.Run(Prior);
        Assert.IsTrue(Schedule.IsEmpty(), 'Old recovery cannot restart an inactive schedule');

        // [WHEN] The same user reactivates and the old callbacks return.
        Scheduler.Activate();
        Current.FindFirst();
        Assert.AreNotEqual(Prior."Activation ID", Current."Activation ID", 'New activation');
        Dispatcher.Run(Prior);
        Recovery.Run(Prior);
        Scheduler.Reschedule(Prior."Activation ID");

        // [THEN] The new task identities survive untouched.
        Assert.AreEqual(1, Schedule.Count(), 'One shared schedule');
        Schedule.FindFirst();
        Assert.AreEqual(Current."Activation ID", Schedule."Activation ID", 'Same new activation');
        Assert.AreEqual(Current."Scheduled Task ID", Schedule."Scheduled Task ID", 'Current dispatcher');
        Assert.AreEqual(Current."Recovery Task ID", Schedule."Recovery Task ID", 'Current recovery');
        Scheduler.Deactivate();
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure DueTimeUsesEachSourceInterval()
    var
        Source: Record "PA Source Setup";
        AtTime: DateTime;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 659512] SCH-01 Each interval controls only automatic retrieval for its own source.
        Clear(Fake);
        Fake.CreateSource(Source);
        AtTime := CurrentDateTime();

        // [GIVEN] An enabled source whose first run is due.
        Assert.IsTrue(Source.IsDue(AtTime), 'First run');
        Source."Last Scheduled Attempt" := AtTime;

        // [WHEN] Compare the four automatic intervals at their boundaries.
        VerifyDueTime(Source, "PA Retrieval Interval"::EveryMinute, 1);
        VerifyDueTime(Source, "PA Retrieval Interval"::Every15Minutes, 15);
        VerifyDueTime(Source, "PA Retrieval Interval"::Hourly, 60);
        VerifyDueTime(Source, "PA Retrieval Interval"::Daily, 1440);

        // [THEN] Manual and disabled sources are never automatically due.
        Source."Retrieval Interval" := "PA Retrieval Interval"::Manual;
        Assert.IsFalse(Source.IsDue(AtTime + 172800000), 'Manual only');
        Source.Enabled := false;
        Source."Retrieval Interval" := "PA Retrieval Interval"::EveryMinute;
        Assert.IsFalse(Source.IsDue(AtTime + 172800000), 'Disabled');
    end;

    local procedure VerifyDueTime(Source: Record "PA Source Setup"; Interval: Enum "PA Retrieval Interval"; Minutes: Integer)
    var
        DueAt: DateTime;
    begin
        Source."Retrieval Interval" := Interval;
        DueAt := Source."Last Scheduled Attempt" + Minutes * 60000;
        Assert.IsFalse(Source.IsDue(DueAt - 1000), 'Not due yet');
        Assert.IsTrue(Source.IsDue(DueAt), 'Due at the requested interval');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure ImportAndSwitchSerialize()
    var
        Failure: Text;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 659512] UPG-07, UPG-08 Both kinds of dispatcher entry must respect the same setup lock.
        asserterror CheckImportOrders();
        Failure := Fake.CleanupScenario();
        Commit();
        Assert.AreEqual('', Failure, 'Importer and handover serialization');
    end;

    local procedure CheckImportOrders()
    begin
        Clear(Fake);
        Fake.PrepareCompany();
        RunImportRace(true, true);
        RunImportRace(false, true);
        RunImportRace(true, false);
        RunImportRace(false, false);
        Fake.CompleteScenario();
    end;

    local procedure RunImportRace(Recurring: Boolean; ImportFirst: Boolean)
    var
        Source: Record "PA Source Setup";
        Worker: Record "PA Source Session";
        Store: Codeunit "PA Draft Based Setup Store";
        SessionNo: Integer;
        Blocked: Boolean;
    begin
        // [GIVEN] A dedicated worker with a synthetic dispatcher entry. No external operation runs.
        Fake.CreateSource(Source);
        Worker."Run Id" := CreateGuid();
        Worker."Source Id" := Source.Id;
        Worker.Operation := ImportFirst ? Worker.Operation::ImportFirst : Worker.Operation::SwitchFirst;
        Worker."Recurring Import" := Recurring;
        Worker.Worker := 1;
        Worker.Insert();
        Worker.Worker := 2;
        Worker.Insert();
        Commit();
        Worker.Get(Worker."Run Id", 1);
        SessionNo := Worker.StartWorker();

        // [WHEN] The import commits first or attempts to enter while the setup lock is held.
        if ImportFirst then begin
            Worker.WaitForReady(1);
            asserterror Store.CheckImportIdle();
            Blocked := GetLastErrorText().Contains('import is running');
        end else
            Store.CheckImportIdle();
        Worker.Get(Worker."Run Id", 2);
        Worker.Ready := true;
        Worker.Modify();
        if not ImportFirst then begin
            Worker.WaitForReady(1);
            Sleep(200);
            Worker.ReadIsolation := IsolationLevel::ReadUncommitted;
            Worker.Get(Worker."Run Id", 1);
            Blocked := Worker."Startup Result" = '';
        end;
        Commit();
        BackgroundSessions.WaitEnd(SessionNo, true);
        SelectLatestVersion();
        Worker.Get(Worker."Run Id", 1);

        // [THEN] The losing side cannot pass the guard; V2 blocks the delayed start.
        Assert.IsTrue(Blocked, 'The two operations cannot pass one another');
        Assert.IsTrue(Worker."Startup Result".Contains('version 2'), 'The worker read the persisted version');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure LiveAndEndedOwnerAreDistinct()
    var
        Failure: Text;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 659512] SCH-02, SCH-03 A committed reservation is live until its actual session ends.
        asserterror CheckLiveOwner();
        Failure := Fake.CleanupScenario();
        Commit();
        Assert.AreEqual('', Failure, 'Owner session lifetime');
    end;

    local procedure CheckLiveOwner()
    var
        Source: Record "PA Source Setup";
        Worker: Record "PA Source Session";
        Schedule: Record "PA Retrieval Schedule";
        Management: Codeunit "PA Source Run Management";
        SessionNo: Integer;
        WasLive: Boolean;
        RunId: Guid;
    begin
        Clear(Fake);
        Fake.PrepareCompany();
        Fake.CreateSource(Source);

        // [GIVEN] A worker commits a claim and waits while its user remains signed in.
        Worker."Run Id" := CreateGuid();
        Worker."Source Id" := Source.Id;
        Worker.Operation := Worker.Operation::HoldReservation;
        Worker.Worker := 1;
        Worker.Insert();
        Worker.Worker := 2;
        Worker.Insert();
        Commit();
        Worker.Get(Worker."Run Id", 1);
        SessionNo := Worker.StartWorker();
        Worker.WaitForReady(1);
        Source.Get(Source.Id);
        RunId := Source."Run ID";
        WasLive := Management.IsOwnerSessionActive(Source);
        Schedule."Activation ID" := CreateGuid();
        Schedule."Scheduled Task ID" := Source.Id;
        Schedule.Insert();
        Management.RecoverEndedRun(Source.Id, RunId, Schedule."Activation ID");
        Source.Get(Source.Id);
        WasLive := WasLive and (Source."Run ID" = RunId);
        Schedule.Delete();

        // [WHEN] The worker exits without releasing the reservation.
        Worker.Get(Worker."Run Id", 2);
        Worker.Ready := true;
        Worker.Modify();
        Commit();
        BackgroundSessions.WaitEnd(SessionNo, true);
        SelectLatestVersion();
        Source.Get(Source.Id);

        // [THEN] The claim survives while its exact owning session has ended.
        Assert.IsTrue(WasLive, 'Live owner during the wait');
        Assert.IsFalse(IsNullGuid(RunId), 'Committed reservation');
        Assert.AreEqual(RunId, Source."Run ID", 'Same abandoned reservation');
        Assert.IsFalse(Management.IsOwnerSessionActive(Source), 'Ended owner');
        Schedule.Insert();
        Management.RecoverEndedRun(Source.Id, CreateGuid(), Schedule."Activation ID");
        Source.Get(Source.Id);
        Assert.AreEqual(RunId, Source."Run ID", 'Wrong token cannot release an abandoned run');
        Management.RecoverEndedRun(Source.Id, RunId, Schedule."Activation ID");
        Management.RecoverEndedRun(Source.Id, RunId, Schedule."Activation ID");
        Source.Get(Source.Id);
        Assert.IsTrue(IsNullGuid(Source."Run ID"), 'Release the ended session exactly once');
        Schedule.Delete();
        Fake.CompleteScenario();
    end;
#endif
}
