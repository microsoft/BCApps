codeunit 139018 "Job Queue Entry Tests"
{
    Subtype = Test;
    TestPermissions = Disabled;
    EventSubscriberInstance = Manual;

    trigger OnRun()
    begin
        // [FEATURE] [UT] [Job Queue Entry]
    end;

    var
        Assert: Codeunit Assert;
        WrongEndingDateErr: Label 'Wrong ending date and time calculated.';
        LibraryUtility: Codeunit "Library - Utility";
        LibraryVariableStorage: Codeunit "Library - Variable Storage";
        NoErrorMessageMsg: Label 'There is no error message.';
        OnlyActiveCanBeMarkedErr: Label 'Only entries with the status In Progress can be marked as errors.';

    [Test]
    [Scope('OnPrem')]
    procedure VerifyEntryCanBeRecurrent()
    var
        JobQueueEntry: Record "Job Queue Entry";
    begin
        // [FEATURE] [Job Queue Entry]
        JobQueueEntry.Init();
        JobQueueEntry.ID := CreateGuid();
        JobQueueEntry."Run in User Session" := false;
        JobQueueEntry."Object Type to Run" := JobQueueEntry."Object Type to Run"::Report;
        JobQueueEntry.Validate("Run on Mondays", true);
        JobQueueEntry.Insert();
    end;

    [Test]
    [Scope('OnPrem')]
    procedure EntryGetsRecurrentIfNextRunDateFormulaSet()
    var
        JobQueueEntry: Record "Job Queue Entry";
        DateFormula: DateFormula;
        NextRunDateTime: DateTime;
    begin
        // [FEATURE] [Date Formula]
        Assert.IsTrue(Evaluate(DateFormula, '<CM>'), '<CM> is not evaluated as DateFormula');
        NextRunDateTime := CreateDateTime(CalcDate(DateFormula, Today), 0T);
        JobQueueEntry.Init();
        JobQueueEntry.Validate("Next Run Date Formula", DateFormula);

        JobQueueEntry.TestField("Recurring Job");
        // [THEN] "Earliest Start Date/Time" is calculated as end of month
        JobQueueEntry.TestField("Earliest Start Date/Time", NextRunDateTime);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure EntryGetsNotRecurrentIfNextRunDateFormulaBlank()
    var
        JobQueueEntry: Record "Job Queue Entry";
        DateFormula: DateFormula;
    begin
        // [FEATURE] [Date Formula]
        Clear(DateFormula);
        JobQueueEntry.Init();
        JobQueueEntry."Recurring Job" := true;
        JobQueueEntry.Validate("Next Run Date Formula", DateFormula);

        JobQueueEntry.TestField("Recurring Job", false);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure EntryLostsDailyRecurringIfNextRunDateFormulaSet()
    var
        JobQueueEntry: Record "Job Queue Entry";
        DateFormula: DateFormula;
    begin
        // [FEATURE] [Date Formula]
        Assert.IsTrue(Evaluate(DateFormula, '<CM>'), '<CM> is not evaluated as DateFormula');
        JobQueueEntry.Init();
        JobQueueEntry.Validate("Run on Mondays", true);
        JobQueueEntry.Validate("Run on Tuesdays", true);
        JobQueueEntry.Validate("Run on Wednesdays", true);
        JobQueueEntry.Validate("Run on Thursdays", true);
        JobQueueEntry.Validate("Run on Fridays", true);
        JobQueueEntry.Validate("Run on Saturdays", true);
        JobQueueEntry.Validate("Run on Sundays", true);

        JobQueueEntry.Validate("Next Run Date Formula", DateFormula);

        JobQueueEntry.TestField("Recurring Job");
        JobQueueEntry.TestField("Run on Mondays", false);
        JobQueueEntry.TestField("Run on Tuesdays", false);
        JobQueueEntry.TestField("Run on Wednesdays", false);
        JobQueueEntry.TestField("Run on Thursdays", false);
        JobQueueEntry.TestField("Run on Fridays", false);
        JobQueueEntry.TestField("Run on Saturdays", false);
        JobQueueEntry.TestField("Run on Sundays", false);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure EntryLostsNextRunDateFormulaIfDailyRecurringSet()
    var
        JobQueueEntry: Record "Job Queue Entry";
        DateFormula: DateFormula;
    begin
        // [FEATURE] [Date Formula]
        Assert.IsTrue(Evaluate(DateFormula, '<CM>'), '<CM> is not evaluated as DateFormula');
        JobQueueEntry.Init();
        JobQueueEntry.Validate("Next Run Date Formula", DateFormula);
        JobQueueEntry.Validate("Run on Mondays", true);
        JobQueueEntry.TestField("Recurring Job");
        Assert.AreEqual('', Format(JobQueueEntry."Next Run Date Formula"), 'Mondays');

        JobQueueEntry.Validate("Next Run Date Formula", DateFormula);
        JobQueueEntry.Validate("Run on Tuesdays", true);
        JobQueueEntry.TestField("Recurring Job");
        Assert.AreEqual('', Format(JobQueueEntry."Next Run Date Formula"), 'Tuesdays');

        JobQueueEntry.Validate("Next Run Date Formula", DateFormula);
        JobQueueEntry.Validate("Run on Wednesdays", true);
        JobQueueEntry.TestField("Recurring Job");
        Assert.AreEqual('', Format(JobQueueEntry."Next Run Date Formula"), 'Wednesdays');

        JobQueueEntry.Validate("Next Run Date Formula", DateFormula);
        JobQueueEntry.Validate("Run on Thursdays", true);
        JobQueueEntry.TestField("Recurring Job");
        Assert.AreEqual('', Format(JobQueueEntry."Next Run Date Formula"), 'Thursdays');

        JobQueueEntry.Validate("Next Run Date Formula", DateFormula);
        JobQueueEntry.Validate("Run on Fridays", true);
        JobQueueEntry.TestField("Recurring Job");
        Assert.AreEqual('', Format(JobQueueEntry."Next Run Date Formula"), 'Fridays');

        JobQueueEntry.Validate("Next Run Date Formula", DateFormula);
        JobQueueEntry.Validate("Run on Saturdays", true);
        JobQueueEntry.TestField("Recurring Job");
        Assert.AreEqual('', Format(JobQueueEntry."Next Run Date Formula"), 'Saturdays');

        JobQueueEntry.Validate("Next Run Date Formula", DateFormula);
        JobQueueEntry.Validate("Run on Sundays", true);
        JobQueueEntry.TestField("Recurring Job");
        Assert.AreEqual('', Format(JobQueueEntry."Next Run Date Formula"), 'Sundays');
    end;

    [Test]
    [Scope('OnPrem')]
    procedure EntryKeepsEarliestStartOnNextRunDateFormulaValidate()
    var
        JobQueueEntry: Record "Job Queue Entry";
        DateFormula: DateFormula;
        ActualDateTime: DateTime;
    begin
        // [FEATURE] [Date Formula]
        Assert.IsTrue(Evaluate(DateFormula, '<CM>'), '<CM> is not evaluated as DateFormula');
        ActualDateTime := CurrentDateTime;
        JobQueueEntry.Init();
        JobQueueEntry."Earliest Start Date/Time" := ActualDateTime;
        JobQueueEntry.Validate("Next Run Date Formula", DateFormula);
        // [THEN] "Earliest Start Date/Time" is not changed
        JobQueueEntry.TestField("Earliest Start Date/Time", ActualDateTime);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure EndingDateTimeUT()
    var
        JobQueueEntry: Record "Job Queue Entry";
    begin
        // [SCENARIO 159943] If "Ending Time" specified for Job Queue Entry is earlier than "Starting Time", then calculated ending date should be the day after starting date
        JobQueueEntry.Init();
        JobQueueEntry.ID := CreateGuid();
        JobQueueEntry."Recurring Job" := true;
        JobQueueEntry."Starting Time" := 180000T;
        // 18:00:00
        JobQueueEntry."Ending Time" := 001500T; // 00:15:00
        Assert.AreEqual(
          CreateDateTime(WorkDate() + 1, JobQueueEntry."Ending Time"),
          JobQueueEntry.GetEndingDateTime(CreateDateTime(WorkDate(), 0T)),
          WrongEndingDateErr);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure JobQueueEntryCardShowsNoNotificationWhenStatusIsOnHold()
    var
        JobQueueEntry: Record "Job Queue Entry";
        JobQueueEntryCard: TestPage "Job Queue Entry Card";
    begin
        // [GIVEN] An "On-Hold" Job Queue Entry
        JobQueueEntry.ID := CreateGuid();
        JobQueueEntry."Starting Time" := DT2Time(CurrentDateTime - 1000 * 60 * 60);
        JobQueueEntry."Earliest Start Date/Time" := CurrentDateTime + 1000 * 60 * 10;
        JobQueueEntry.Status := JobQueueEntry.Status::"On Hold";
        JobQueueEntry."No. of Minutes between Runs" := 10;
        JobQueueEntry.Insert(false);

        // [WHEN] Opening the Job Queue Entry Card
        JobQueueEntryCard.Trap();
        PAGE.Run(PAGE::"Job Queue Entry Card", JobQueueEntry);

        // [THEN] Card is opened on the correct record and no notification is triggered
        JobQueueEntryCard."No. of Minutes between Runs".AssertEquals(10);
        JobQueueEntryCard.Status.AssertEquals(JobQueueEntry.Status::"On Hold");
    end;

    [Test]
    [HandlerFunctions('SendNotificationHandler,JobQueueEntryCardPageHandler')]
    [Scope('OnPrem')]
    procedure JobQueueEntryCardShowsNotificationWhenStatusIsReady()
    var
        JobQueueEntry: Record "Job Queue Entry";
        JobQueueEntryId: Guid;
    begin
        // [GIVEN] A "Ready" Job Queue Entry
        JobQueueEntryId := CreateGuid();
        JobQueueEntry.ID := JobQueueEntryId;
        JobQueueEntry."Starting Time" := DT2Time(CurrentDateTime - 1000 * 60 * 60);
        JobQueueEntry."Earliest Start Date/Time" := CurrentDateTime + 1000 * 60 * 2;
        JobQueueEntry.Status := JobQueueEntry.Status::Ready;
        JobQueueEntry."No. of Minutes between Runs" := 2;
        JobQueueEntry.Insert(false);

        // [WHEN] Opening the Job Queue Entry Card
        LibraryVariableStorage.Enqueue(JobQueueEntryId);
        PAGE.Run(PAGE::"Job Queue Entry Card", JobQueueEntry);

        // [THEN] A notification is triggered and handled in SendNotificatioNHandler
        // [THEN] The action on the notification sets the Status to "On Hold"
        JobQueueEntry.Get(JobQueueEntry.ID);
        JobQueueEntry.TestField(Status, JobQueueEntry.Status::"On Hold");
    end;

    [Test]
    [Scope('OnPrem')]
    procedure ErrorHandlerMarksActiveLogEntryAsError()
    var
        JobQueueEntry: Record "Job Queue Entry";
        JobQueueLogEntry: Record "Job Queue Log Entry";
        LibraryJobQueue: Codeunit "Library - Job Queue";
        ExpectedErrorMessage: Text;
    begin
        // [FEATURE] [Job Queue Error Handler]
        // [GIVEN] An Error "Err" happens
        BindSubscription(LibraryJobQueue);
        ExpectedErrorMessage := LibraryUtility.GenerateGUID();
        asserterror Error(ExpectedErrorMessage);
        // [GIVEN] Job Queue Entry "A", where Status "In Process"
        JobQueueEntry.Init();
        JobQueueEntry.Status := JobQueueEntry.Status::"In Process";
        JobQueueEntry.Insert(true);
        // [GIVEN] Log Entry for "A", where Status "Error"
        JobQueueLogEntry.Init();
        JobQueueLogEntry.ID := JobQueueEntry.ID;
        JobQueueLogEntry.Status := JobQueueLogEntry.Status::Error;
        JobQueueLogEntry.Insert(true);
        // [GIVEN] Log Entry "X" for "A", where Status "In Process"
        JobQueueLogEntry."Entry No." := 0;
        JobQueueLogEntry.Status := JobQueueLogEntry.Status::"In Process";
        JobQueueLogEntry.Insert(true);

        // [WHEN] Run "Job Queue Error Handler"
        CODEUNIT.Run(CODEUNIT::"Job Queue Error Handler", JobQueueEntry);

        // [THEN] Job Queue Entry "A" and Log entry "X" got Status "Error", "Error Message" is "Err"
        JobQueueLogEntry.Find();
        VerifyErrorInJobQueueEntryAndLog(JobQueueEntry, JobQueueLogEntry, ExpectedErrorMessage);
        UnbindSubscription(LibraryJobQueue);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure MarkActiveLogEntryAsError()
    var
        JobQueueEntry: Record "Job Queue Entry";
        JobQueueLogEntry: Record "Job Queue Log Entry";
        ExpectedErrorMessage: Text;
        ExpectedMarkerMessage: Text;
    begin
        // [FEATURE] [Job Queue Log Entry]
        // [GIVEN] The last error was "Err"
        ExpectedErrorMessage := LibraryUtility.GenerateGUID();
        asserterror Error(ExpectedErrorMessage);
        // [GIVEN] Job Queue Entry "A", where Status "In Process"
        JobQueueEntry.Init();
        JobQueueEntry.Status := JobQueueEntry.Status::"In Process";
        JobQueueEntry.Insert(true);
        // [GIVEN] Log Entry "X" for "A", where Status "In Process"
        JobQueueLogEntry.Init();
        JobQueueLogEntry.ID := JobQueueEntry.ID;
        JobQueueLogEntry.Status := JobQueueLogEntry.Status::"In Process";
        JobQueueLogEntry.Insert(true);

        // [WHEN] Mark the Log entry as Error
        JobQueueLogEntry.MarkAsError();

        // [THEN] Job Queue Entry "A" and Log entry "X" got Status "Error", "Error Message" is 'Marked as Error by UserID.'
        JobQueueLogEntry.Find();
        ExpectedMarkerMessage := StrSubstNo('Marked as an error by %1.', UserId);
        VerifyErrorInJobQueueEntryAndLog(JobQueueEntry, JobQueueLogEntry, ExpectedMarkerMessage);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure MarkActiveLogEntryAsErrorIfNoSourceEntry()
    var
        JobQueueLogEntry: Record "Job Queue Log Entry";
        ExpectedMarkerMessage: Text;
    begin
        // [FEATURE] [Job Queue Log Entry]
        // [GIVEN] Log Entry, where Status "In Process", ID refers to not existing parent entry
        JobQueueLogEntry.Init();
        JobQueueLogEntry.ID := CreateGuid();
        JobQueueLogEntry.Status := JobQueueLogEntry.Status::"In Process";
        JobQueueLogEntry.Insert(true);

        // [WHEN] Mark the Log entry as Error
        JobQueueLogEntry.MarkAsError();

        // [THEN] Log entry "X" got Status "Error", "Error Message" is 'Marked as Error by UserID.'
        JobQueueLogEntry.Find();
        ExpectedMarkerMessage := StrSubstNo('Marked as an error by %1.', UserId);
        JobQueueLogEntry.TestField(Status, JobQueueLogEntry.Status::Error);
        JobQueueLogEntry.TestField("Error Message", ExpectedMarkerMessage);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure MarkInactiveLogEntryAsErrorShowsError()
    var
        JobQueueLogEntry: Record "Job Queue Log Entry";
    begin
        // [FEATURE] [Job Queue Log Entry]
        // [GIVEN] Log Entry, where Status "Error"
        JobQueueLogEntry.Init();
        JobQueueLogEntry.Status := JobQueueLogEntry.Status::Error;
        JobQueueLogEntry.Insert(true);
        // [WHEN] Mark the Log entry as Error
        asserterror JobQueueLogEntry.MarkAsError();
        // [THEN] Error message: 'Only active entries can be marked as error.'
        Assert.ExpectedError(OnlyActiveCanBeMarkedErr);

        // [GIVEN] Log Entry, where Status "Success"
        JobQueueLogEntry.Status := JobQueueLogEntry.Status::Success;
        JobQueueLogEntry.Insert(true);
        // [WHEN] Mark the Log entry as Error
        asserterror JobQueueLogEntry.MarkAsError();
        // [THEN] Error message: 'Only active entries can be marked as error.'
        Assert.ExpectedError(OnlyActiveCanBeMarkedErr);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure DurationOnLogEntry()
    var
        JobQueueLogEntry: Record "Job Queue Log Entry";
        ExpectedDuration: Duration;
        Duration100: Duration;
        ZeroDuration: Duration;
    begin
        // [FEATURE] [Job Queue Log Entry]
        Clear(ZeroDuration);
        Assert.AreEqual(ZeroDuration, JobQueueLogEntry.Duration(), 'should be zero if nothing is defined');

        JobQueueLogEntry."Start Date/Time" := CurrentDateTime;
        Assert.AreEqual(ZeroDuration, JobQueueLogEntry.Duration(), 'should be zero if end is not defined');

        JobQueueLogEntry."Start Date/Time" := 0DT;
        JobQueueLogEntry."End Date/Time" := CurrentDateTime;
        Assert.AreEqual(ZeroDuration, JobQueueLogEntry.Duration(), 'should be zero if start is not defined');

        Duration100 := 100;
        ExpectedDuration := 50;
        JobQueueLogEntry."Start Date/Time" := JobQueueLogEntry."End Date/Time" - ExpectedDuration;
        Assert.AreEqual(Duration100, JobQueueLogEntry.Duration(), 'should be rounded up from 50 to 100');

        ExpectedDuration := 49;
        JobQueueLogEntry."Start Date/Time" := JobQueueLogEntry."End Date/Time" - ExpectedDuration;
        Assert.AreEqual(ZeroDuration, JobQueueLogEntry.Duration(), 'should be rounded down from 49 to 0');
    end;

    [Test]
    [HandlerFunctions('LogErrorMessageHandler')]
    [Scope('OnPrem')]
    procedure ShowNoErrorMessageIfNoErrorInLog()
    var
        JobQueueLogEntry: Record "Job Queue Log Entry";
    begin
        // [FEATURE] [Job Queue Log Entry]
        JobQueueLogEntry."Error Message" := '';
        LibraryVariableStorage.Enqueue(NoErrorMessageMsg);
        JobQueueLogEntry.ShowErrorMessage();
        // Handled by LogErrorMessageHandler
    end;

    [Test]
    [HandlerFunctions('LogErrorMessageHandler')]
    [Scope('OnPrem')]
    procedure ShowErrorMessageInLog()
    var
        JobQueueLogEntry: Record "Job Queue Log Entry";
        ExpectedErrorMessage: Text;
    begin
        // [FEATURE] [Job Queue Log Entry]
        ExpectedErrorMessage := LibraryUtility.GenerateGUID();
        JobQueueLogEntry.Status := JobQueueLogEntry.Status::Error;
        JobQueueLogEntry."Error Message" := CopyStr(ExpectedErrorMessage, 1, 2048);
        LibraryVariableStorage.Enqueue(ExpectedErrorMessage);
        JobQueueLogEntry.ShowErrorMessage();
        // Handled by LogErrorMessageHandler
    end;

    [Test]
    [HandlerFunctions('LogErrorMessageHandler')]
    [Scope('OnPrem')]
    procedure ShowErrorCallStackInLog()
    var
        JobQueueLogEntry: Record "Job Queue Log Entry";
        ExpectedErrorMessage: Text;
    begin
        // [FEATURE] [Job Queue Log Entry]
        ExpectedErrorMessage := LibraryUtility.GenerateGUID();
        JobQueueLogEntry.Status := JobQueueLogEntry.Status::Error;
        JobQueueLogEntry.SetErrorCallStack(ExpectedErrorMessage);
        JobQueueLogEntry.Insert();
        LibraryVariableStorage.Enqueue(ExpectedErrorMessage);
        JobQueueLogEntry.ShowErrorCallStack();
        // Handled by LogErrorMessageHandler
    end;

    [Test]
    [Scope('OnPrem')]
    procedure RestartClearsNoOfAttempts()
    var
        JobQueueEntry: Record "Job Queue Entry";
        LibraryJobQueue: Codeunit "Library - Job Queue";
    begin
        // [SCENARIO 222577] TAB472.Restart - cleans up "No. of Attempts to Run"
        BindSubscription(LibraryJobQueue);
        CreateJobQueueEntry(JobQueueEntry, JobQueueEntry.Status::Error);

        JobQueueEntry.Restart();

        JobQueueEntry.Find();
        JobQueueEntry.TestField("No. of Attempts to Run", 0);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure SetStatusFromErrorToReadyClearsNoOfAttempts()
    var
        JobQueueEntry: Record "Job Queue Entry";
        LibraryJobQueue: Codeunit "Library - Job Queue";
    begin
        // [SCENARIO 222577] TAB472.SetStatus(Status::Ready) - cleans up "No. of Attempts to Run" when old "Status" = "Status::Error"
        BindSubscription(LibraryJobQueue);
        CreateJobQueueEntry(JobQueueEntry, JobQueueEntry.Status::Error);

        JobQueueEntry.SetStatus(JobQueueEntry.Status::Ready);

        JobQueueEntry.Find();
        JobQueueEntry.TestField("No. of Attempts to Run", 0);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure SetStatusFromOnHoldToReadyClearsNoOfAttempts()
    var
        JobQueueEntry: Record "Job Queue Entry";
        LibraryJobQueue: Codeunit "Library - Job Queue";
    begin
        // [SCENARIO 222577] TAB472.SetStatus(Status::Ready) - cleans up "No. of Attempts to Run" when old "Status" = "Status::On Hold"
        BindSubscription(LibraryJobQueue);
        CreateJobQueueEntry(JobQueueEntry, JobQueueEntry.Status::"On Hold");

        JobQueueEntry.SetStatus(JobQueueEntry.Status::Ready);

        JobQueueEntry.Find();
        JobQueueEntry.TestField("No. of Attempts to Run", 0);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure SetStatusFromReadyToReadyDoesClearNoOfAttempts()
    var
        JobQueueEntry: Record "Job Queue Entry";
        OldNoOfAttempts: Integer;
    begin
        // [SCENARIO 222577] TAB472.SetStatus(Status::Ready) - keeps unchanged "No. of Attempts to Run" when old "Status" = "Status::Ready"
        CreateJobQueueEntry(JobQueueEntry, JobQueueEntry.Status::Ready);

        OldNoOfAttempts := JobQueueEntry."No. of Attempts to Run";
        JobQueueEntry.SetStatus(JobQueueEntry.Status::Ready);

        JobQueueEntry.Find();
        JobQueueEntry.TestField("No. of Attempts to Run", OldNoOfAttempts);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    [Scope('OnPrem')]
    procedure TestSetStatusToOnHoldIfInstanceInactiveFor()
    var
        JobQueueEntry: Record "Job Queue Entry";
        UserLoginTestLibrary: Codeunit "User Login Test Library";
        JobQueueManagement: Codeunit "Job Queue Management";
        PeriodType: Option Day,Week,Month,Quarter,Year,"Accounting Period";
    begin
        // [SCENARIO] Check if the job queue entry status can be set to Hold in case last user login was too long ago

        // [GIVEN] Create active job queue entry
        CreateJobQueueEntry(JobQueueEntry, JobQueueEntry.Status::Ready);
        JobQueueEntry."Object Type to Run" := JobQueueEntry."Object Type to Run"::Codeunit;
        JobQueueEntry."Object ID to Run" := 1234;
        JobQueueEntry.Status := JobQueueEntry.Status::Ready;
        JobQueueEntry.Modify(true);

        // [GIVEN] This user is the only user and has logged in 10 days ago
        UserLoginTestLibrary.DeleteAllLoginInformation();
        UserLoginTestLibrary.InsertUserLogin(UserSecurityId(), 0D, CreateDateTime(CalcDate('<-10D>'), 0T), 0DT);

        // [WHEN] Call the method to set job queue on hold if last login was 11 days ago
        JobQueueManagement.SetStatusToOnHoldIfInstanceInactiveFor(PeriodType::Day, 11,
          JobQueueEntry."Object Type to Run", JobQueueEntry."Object ID to Run");

        // [THEN] Job queue entry status is unchanged
        JobQueueEntry.Get(JobQueueEntry.ID);
        Assert.AreEqual(JobQueueEntry.Status::Ready, JobQueueEntry.Status, 'Job Queue entry status should have been "Ready" since the user logged in recently.');

        // [WHEN] Call the method to set job queue on hold if last login was 9 days ago
        JobQueueManagement.SetStatusToOnHoldIfInstanceInactiveFor(PeriodType::Day, 9,
          JobQueueEntry."Object Type to Run", JobQueueEntry."Object ID to Run");

        // [THEN] Job queue entry status is set to "On Hold"
        JobQueueEntry.Get(JobQueueEntry.ID);
        Assert.AreEqual(JobQueueEntry.Status::"On Hold", JobQueueEntry.Status, 'Job Queue entry status should have been "On Hold" since the user did not login recently.');
    end;

    [Test]
    procedure RunJQWithinStartAndEndTime()
    var
        JobQueueEntry: Record "Job Queue Entry";
        JobQueueLogEntry: Record "Job Queue Log Entry";
    begin
        // [SCENARIO] The job queue entry runs only if it is within the start and end time

        // [GIVEN] An existing job queue entry
        CreateJobQueueEntry(JobQueueEntry, JobQueueEntry.Status::Ready);
        JobQueueEntry."Object Type to Run" := JobQueueEntry."Object Type to Run"::Codeunit;
        JobQueueEntry."Object ID to Run" := Codeunit::"Notification Entry Dispatcher";

        // [WHEN] The job queue entry's start and end time are set to 1 minute ago
        JobQueueEntry."Starting Time" := DT2Time(CurrentDateTime - 61000);
        JobQueueEntry."Ending Time" := DT2Time(CurrentDateTime - 60000);
        JobQueueEntry.Modify(true);
        JobQueueLogEntry.DeleteAll();

        // [WHEN] The job queue entry is run
        Codeunit.Run(Codeunit::"Job Queue Dispatcher", JobQueueEntry);

        // [THEN] The job queue entry is not run
        Assert.AreEqual(0, JobQueueLogEntry.Count(), 'Job queue entry should not have been run');

        // [WHEN] The job queue is set to run within the start and end time +/- 1hr
        JobQueueEntry.Get(JobQueueEntry.ID);
        JobQueueEntry."Starting Time" := DT2Time(CurrentDateTime - 3600000);
        JobQueueEntry."Ending Time" := DT2Time(CurrentDateTime + 3600000);
        JobQueueEntry.Modify(true);

        // [WHEN] The job queue entry is run
        Codeunit.Run(Codeunit::"Job Queue Dispatcher", JobQueueEntry);

        // [THEN] The job queue entry is not run
        Assert.AreEqual(1, JobQueueLogEntry.Count(), 'Job queue entry should have been run');
    end;

    [Test]
    procedure RunJQWithinStartTimeAndEndOfDay()
    var
        JobQueueEntry: Record "Job Queue Entry";
        JobQueueLogEntry: Record "Job Queue Log Entry";
    begin
        // [SCENARIO] The job queue entry runs only if it is within the start and end of day

        // [GIVEN] An existing job queue entry
        CreateJobQueueEntry(JobQueueEntry, JobQueueEntry.Status::Ready);
        JobQueueEntry."Object Type to Run" := JobQueueEntry."Object Type to Run"::Codeunit;
        JobQueueEntry."Object ID to Run" := Codeunit::"Notification Entry Dispatcher";
        JobQueueEntry."Starting Time" := GetSafeTimeAfterCurrent();
        JobQueueEntry.Modify(true);

        JobQueueLogEntry.DeleteAll();

        // [WHEN] The job queue entry is run
        Codeunit.Run(Codeunit::"Job Queue Dispatcher", JobQueueEntry);

        // [THEN] The job queue entry is not run
        Assert.AreEqual(0, JobQueueLogEntry.Count(), 'Job queue entry should not have been run');

        JobQueueEntry.Get(JobQueueEntry.ID);
        JobQueueEntry."Starting Time" := GetSafeTimeBeforeCurrent();
        JobQueueEntry.Modify(true);

        // [WHEN] The job queue entry is run
        Codeunit.Run(Codeunit::"Job Queue Dispatcher", JobQueueEntry);

        // [THEN] The job queue entry is not run
        Assert.AreEqual(1, JobQueueLogEntry.Count(), 'Job queue entry should have been run');
    end;

    [Test]
    procedure RunJQWithinStartOfDayAndEndTime()
    var
        JobQueueEntry: Record "Job Queue Entry";
        JobQueueLogEntry: Record "Job Queue Log Entry";
    begin
        // [SCENARIO] The job queue entry runs only if it is within the start and end time

        // [GIVEN] An existing job queue entry
        CreateJobQueueEntry(JobQueueEntry, JobQueueEntry.Status::Ready);
        JobQueueEntry."Object Type to Run" := JobQueueEntry."Object Type to Run"::Codeunit;
        JobQueueEntry."Object ID to Run" := Codeunit::"Notification Entry Dispatcher";
        JobQueueEntry."Ending Time" := GetSafeTimeBeforeCurrent();
        JobQueueEntry.Modify(true);

        JobQueueLogEntry.DeleteAll();

        // [WHEN] The job queue entry is run
        Codeunit.Run(Codeunit::"Job Queue Dispatcher", JobQueueEntry);

        // [THEN] The job queue entry is not run
        Assert.AreEqual(0, JobQueueLogEntry.Count(), 'Job queue entry should not have been run');

        JobQueueEntry.Get(JobQueueEntry.ID);
        JobQueueEntry."Ending Time" := GetSafeTimeAfterCurrent();
        JobQueueEntry.Modify(true);

        // [WHEN] The job queue entry is run
        Codeunit.Run(Codeunit::"Job Queue Dispatcher", JobQueueEntry);

        // [THEN] The job queue entry is not run
        Assert.AreEqual(1, JobQueueLogEntry.Count(), 'Job queue entry should have been run');
    end;

    [Test]
    procedure EnsureOldErrorIsCleared()
    var
        JobQueueEntry: Record "Job Queue Entry";
    begin
        // [SCENARIO] The job queue entry runs only if it is within the start and end time

        // [GIVEN] An existing job queue entry
        CreateJobQueueEntry(JobQueueEntry, JobQueueEntry.Status::Error);
        JobQueueEntry."Object Type to Run" := JobQueueEntry."Object Type to Run"::Codeunit;
        JobQueueEntry."Object ID to Run" := Codeunit::"Notification Entry Dispatcher";
        JobQueueEntry.SetError('An error has occurred :-(');
        JobQueueEntry."Error Message Register Id" := CreateGuid();
        JobQueueEntry.Modify(true);

        // [WHEN] The job queue entry is restarted
        BindSubscription(this);
        JobQueueEntry.Restart();
        UnBindSubscription(this);

        // [THEN] The job queue entry error info is cleared
        Assert.AreEqual('', JobQueueEntry."Error Message", 'Job queue entry should not have an error message');
        if not IsNullGuid(JobQueueEntry."Error Message Register Id") then
            Error('Error Message Register Id must be null');
    end;

    [Test]
    [Scope('OnPrem')]
    procedure FinalizeLogEntryDeletedLogEntryReinserts()
    var
        JobQueueEntry: Record "Job Queue Entry";
        JobQueueLogEntry: Record "Job Queue Log Entry";
        EntryNo: Integer;
    begin
        // [FEATURE] [Job Queue Entry] [Job Queue Log Entry]
        // [SCENARIO 626630] FinalizeLogEntry should handle the case when the log entry was deleted
        // between InsertLogEntry and FinalizeLogEntry

        // [GIVEN] A Job Queue Entry in "In Process" status
        JobQueueEntry.Init();
        JobQueueEntry.Status := JobQueueEntry.Status::"In Process";
        JobQueueEntry."User Session Started" := CurrentDateTime();
        JobQueueEntry."Object Type to Run" := JobQueueEntry."Object Type to Run"::Codeunit;
        JobQueueEntry."Object ID to Run" := Codeunit::"Notification Entry Dispatcher";
        JobQueueEntry.Insert(true);

        // [GIVEN] A Job Queue Log Entry inserted for this entry
        JobQueueEntry.InsertLogEntry(JobQueueLogEntry);
        Commit();
        EntryNo := JobQueueLogEntry."Entry No.";

        // [GIVEN] The log entry is deleted externally (simulating another session)
        JobQueueLogEntry.Delete();
        Commit();

        // [WHEN] FinalizeLogEntry is called on the now-deleted log entry
        // [THEN] The log entry should be recreated via Insert (not error out)
        JobQueueEntry.FinalizeLogEntry(JobQueueLogEntry);

        // [THEN] The log entry exists in the database with Success status and End Date/Time set
        JobQueueLogEntry.Get(EntryNo);
        JobQueueLogEntry.TestField(Status, JobQueueLogEntry.Status::Success);
        Assert.AreNotEqual(0DT, JobQueueLogEntry."End Date/Time", 'End Date/Time should be set after finalization');
    end;

    [Test]
    [Scope('OnPrem')]
    procedure FinalizeLogEntryStaleRecordRefreshes()
    var
        JobQueueEntry: Record "Job Queue Entry";
        JobQueueLogEntry: Record "Job Queue Log Entry";
        JobQueueLogEntry2: Record "Job Queue Log Entry";
        EntryNo: Integer;
    begin
        // [FEATURE] [Job Queue Entry] [Job Queue Log Entry]
        // [SCENARIO 626630] FinalizeLogEntry should Get the latest record from the database
        // before calling Modify to avoid stale record version conflicts

        // [GIVEN] A Job Queue Entry in "In Process" status
        JobQueueEntry.Init();
        JobQueueEntry.Status := JobQueueEntry.Status::"In Process";
        JobQueueEntry."User Session Started" := CurrentDateTime();
        JobQueueEntry."Object Type to Run" := JobQueueEntry."Object Type to Run"::Codeunit;
        JobQueueEntry."Object ID to Run" := Codeunit::"Notification Entry Dispatcher";
        JobQueueEntry.Insert(true);

        // [GIVEN] A Job Queue Log Entry inserted for this entry
        JobQueueEntry.InsertLogEntry(JobQueueLogEntry);
        Commit();
        EntryNo := JobQueueLogEntry."Entry No.";

        // [GIVEN] The log entry is modified externally (simulating another session or event subscriber)
        JobQueueLogEntry2.Get(EntryNo);
        JobQueueLogEntry2.Description := 'Modified externally';
        JobQueueLogEntry2.Modify(true);
        Commit();

        // [WHEN] FinalizeLogEntry is called with the stale in-memory record
        // [THEN] No error occurs because Get refreshes the record before Modify
        JobQueueEntry.FinalizeLogEntry(JobQueueLogEntry);

        // [THEN] The log entry has Success status and End Date/Time
        JobQueueLogEntry.Get(EntryNo);
        JobQueueLogEntry.TestField(Status, JobQueueLogEntry.Status::Success);
        Assert.AreNotEqual(0DT, JobQueueLogEntry."End Date/Time", 'End Date/Time should be set after finalization');
    end;

    [Test]
    [Scope('OnPrem')]
    procedure RetryAfterInterruptedFinalizationReschedulesRecurringJobWithoutRerun()
    var
        JobQueueEntry: Record "Job Queue Entry";
        JobQueueLogEntry: Record "Job Queue Log Entry";
        ExecutedTaskId: Guid;
    begin
        // [FEATURE] [Job Queue Dispatcher]
        // [SCENARIO 660077] A retried task resumes the interrupted finalization of a recurring job without running it again
        JobQueueLogEntry.DeleteAll();

        // [GIVEN] A recurring entry whose job completed and committed Finished, but whose log entry is still In Process
        CreateFinishedJobQueueEntryWithUnfinalizedLog(JobQueueEntry, JobQueueLogEntry, true);
        ExecutedTaskId := JobQueueEntry."System Task ID";

        // [WHEN] The platform retries the scheduled task
        BindSubscription(this);
        Codeunit.Run(Codeunit::"Job Queue Dispatcher", JobQueueEntry);
        UnbindSubscription(this);

        // [THEN] The job is not run again
        JobQueueLogEntry.SetRange(ID, JobQueueEntry.ID);
        Assert.AreEqual(1, JobQueueLogEntry.Count(), 'The job must not be run again.');

        // [THEN] The log entry is finalized as Success
        JobQueueLogEntry.FindFirst();
        JobQueueLogEntry.TestField(Status, JobQueueLogEntry.Status::Success);
        Assert.AreNotEqual(0DT, JobQueueLogEntry."End Date/Time", 'End Date/Time should be set after finalization');

        // [THEN] The next run is scheduled
        JobQueueEntry.Get(JobQueueEntry.ID);
        JobQueueEntry.TestField(Status, JobQueueEntry.Status::Ready);
        JobQueueEntry.TestField("System Task ID");
        Assert.AreNotEqual(ExecutedTaskId, JobQueueEntry."System Task ID", 'A new task must be scheduled for the next run.');
    end;

    [Test]
    [Scope('OnPrem')]
    procedure RetryAfterInterruptedFinalizationDeletesNonRecurringJobWithoutRerun()
    var
        JobQueueEntry: Record "Job Queue Entry";
        JobQueueLogEntry: Record "Job Queue Log Entry";
    begin
        // [FEATURE] [Job Queue Dispatcher]
        // [SCENARIO 660077] A retried task resumes the interrupted finalization of a non-recurring job without running it again
        JobQueueLogEntry.DeleteAll();

        // [GIVEN] A non-recurring entry whose job completed and committed Finished, but whose log entry is still In Process
        CreateFinishedJobQueueEntryWithUnfinalizedLog(JobQueueEntry, JobQueueLogEntry, false);

        // [WHEN] The platform retries the scheduled task
        Codeunit.Run(Codeunit::"Job Queue Dispatcher", JobQueueEntry);

        // [THEN] The job is not run again and the log entry is finalized as Success
        JobQueueLogEntry.SetRange(ID, JobQueueEntry.ID);
        Assert.AreEqual(1, JobQueueLogEntry.Count(), 'The job must not be run again.');
        JobQueueLogEntry.FindFirst();
        JobQueueLogEntry.TestField(Status, JobQueueLogEntry.Status::Success);

        // [THEN] The completed entry is removed
        Assert.IsFalse(JobQueueEntry.Get(JobQueueEntry.ID), 'The completed non-recurring entry must be deleted.');
    end;

    [Test]
    [Scope('OnPrem')]
    procedure FinishedEntryWithoutLogForTaskIsNotRescheduled()
    var
        JobQueueEntry: Record "Job Queue Entry";
        JobQueueLogEntry: Record "Job Queue Log Entry";
        TaskId: Guid;
    begin
        // [FEATURE] [Job Queue Dispatcher]
        // [SCENARIO 660077] A recurring entry set to Finished without being run by its task is left untouched
        JobQueueLogEntry.DeleteAll();

        // [GIVEN] A recurring Finished entry with no log entry for its scheduled task
        CreateFinishedJobQueueEntryWithUnfinalizedLog(JobQueueEntry, JobQueueLogEntry, true);
        JobQueueLogEntry.Delete();
        TaskId := JobQueueEntry."System Task ID";
        Commit();

        // [WHEN] The scheduled task runs
        BindSubscription(this);
        Codeunit.Run(Codeunit::"Job Queue Dispatcher", JobQueueEntry);
        UnbindSubscription(this);

        // [THEN] The job is not run and the entry stays Finished with the same task
        JobQueueLogEntry.SetRange(ID, JobQueueEntry.ID);
        Assert.IsTrue(JobQueueLogEntry.IsEmpty(), 'The job must not be run.');
        JobQueueEntry.Get(JobQueueEntry.ID);
        JobQueueEntry.TestField(Status, JobQueueEntry.Status::Finished);
        JobQueueEntry.TestField("System Task ID", TaskId);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure RetryAfterInterruptedFinalizationRespectsManualRecurrence()
    var
        JobQueueEntry: Record "Job Queue Entry";
        JobQueueLogEntry: Record "Job Queue Log Entry";
        TaskId: Guid;
    begin
        // [FEATURE] [Job Queue Dispatcher]
        // [SCENARIO 660077] Interrupted finalization is not resumed when manual recurrence was enabled in the meantime
        JobQueueLogEntry.DeleteAll();

        // [GIVEN] A recurring Finished entry with an unfinalized log entry, switched to manual recurrence
        CreateFinishedJobQueueEntryWithUnfinalizedLog(JobQueueEntry, JobQueueLogEntry, true);
        JobQueueEntry."Manual Recurrence" := true;
        JobQueueEntry.Modify();
        TaskId := JobQueueEntry."System Task ID";
        Commit();

        // [WHEN] The platform retries the scheduled task
        BindSubscription(this);
        Codeunit.Run(Codeunit::"Job Queue Dispatcher", JobQueueEntry);
        UnbindSubscription(this);

        // [THEN] The entry is retained as Finished and no successor is scheduled
        JobQueueEntry.Get(JobQueueEntry.ID);
        JobQueueEntry.TestField(Status, JobQueueEntry.Status::Finished);
        JobQueueEntry.TestField("System Task ID", TaskId);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure DispatcherDoesNotRunEntryPutOnHoldAfterItWasRead()
    var
        JobQueueEntry: Record "Job Queue Entry";
        StaleJobQueueEntry: Record "Job Queue Entry";
        JobQueueLogEntry: Record "Job Queue Log Entry";
    begin
        // [SCENARIO] The dispatcher respects a hold placed after the caller read a Ready entry.
        CreateJobQueueEntry(JobQueueEntry, JobQueueEntry.Status::Ready);
        JobQueueEntry."Object Type to Run" := JobQueueEntry."Object Type to Run"::Codeunit;
        JobQueueEntry."Object ID to Run" := Codeunit::"Notification Entry Dispatcher";
        JobQueueEntry.Modify();
        StaleJobQueueEntry := JobQueueEntry;

        JobQueueEntry.Status := JobQueueEntry.Status::"On Hold";
        JobQueueEntry.Modify();
        Commit();

        Codeunit.Run(Codeunit::"Job Queue Dispatcher", StaleJobQueueEntry);

        JobQueueEntry.Get(JobQueueEntry.ID);
        JobQueueEntry.TestField(Status, JobQueueEntry.Status::"On Hold");
        JobQueueLogEntry.SetRange(ID, JobQueueEntry.ID);
        Assert.IsTrue(JobQueueLogEntry.IsEmpty(), 'An entry put on hold must not be run.');
    end;

    [Test]
    [Scope('OnPrem')]
    procedure DispatcherResumesFinalizationWithStaleReadyEntry()
    var
        JobQueueEntry: Record "Job Queue Entry";
        StaleJobQueueEntry: Record "Job Queue Entry";
        JobQueueLogEntry: Record "Job Queue Log Entry";
    begin
        // [SCENARIO] A stale Ready buffer must not rerun a job whose result was already committed.
        CreateFinishedJobQueueEntryWithUnfinalizedLog(JobQueueEntry, JobQueueLogEntry, false);
        StaleJobQueueEntry := JobQueueEntry;
        StaleJobQueueEntry.Status := StaleJobQueueEntry.Status::Ready;

        Codeunit.Run(Codeunit::"Job Queue Dispatcher", StaleJobQueueEntry);

        JobQueueLogEntry.SetRange(ID, JobQueueEntry.ID);
        Assert.AreEqual(1, JobQueueLogEntry.Count(), 'The completed job must not be run again.');
        JobQueueLogEntry.FindFirst();
        JobQueueLogEntry.TestField(Status, JobQueueLogEntry.Status::Success);
        Assert.IsFalse(JobQueueEntry.Get(JobQueueEntry.ID), 'The completed non-recurring entry must be deleted.');
    end;

    local procedure CreateFinishedJobQueueEntryWithUnfinalizedLog(var JobQueueEntry: Record "Job Queue Entry"; var JobQueueLogEntry: Record "Job Queue Log Entry"; Recurring: Boolean)
    begin
        JobQueueEntry.Init();
        JobQueueEntry."Object Type to Run" := JobQueueEntry."Object Type to Run"::Codeunit;
        JobQueueEntry."Object ID to Run" := Codeunit::"Notification Entry Dispatcher";
        if Recurring then begin
            JobQueueEntry.Validate("Run on Mondays", true);
            JobQueueEntry.Validate("Run on Tuesdays", true);
            JobQueueEntry.Validate("Run on Wednesdays", true);
            JobQueueEntry.Validate("Run on Thursdays", true);
            JobQueueEntry.Validate("Run on Fridays", true);
            JobQueueEntry.Validate("Run on Saturdays", true);
            JobQueueEntry.Validate("Run on Sundays", true);
            JobQueueEntry."No. of Minutes between Runs" := 1;
        end;
        JobQueueEntry."System Task ID" := CreateGuid();
        JobQueueEntry."User Session Started" := CurrentDateTime();
        JobQueueEntry.Status := JobQueueEntry.Status::"In Process";
        JobQueueEntry.Insert(true);
        JobQueueEntry.InsertLogEntry(JobQueueLogEntry);

        JobQueueEntry.Status := JobQueueEntry.Status::Finished;
        JobQueueEntry.Modify();
        Commit();
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    [Scope('OnPrem')]
    procedure RetentionContinuationPreservesWaitingJob()
    var
        JobQueueEntry: Record "Job Queue Entry";
        RunningJobQueueEntry: Record "Job Queue Entry";
        WaitingJobQueueEntry: Record "Job Queue Entry";
        ExpectedJobQueueEntry: Record "Job Queue Entry";
        RetentionPolicyJQ: Codeunit "Retention Policy JQ";
    begin
        // [SCENARIO 649571] Repeated continuation requests preserve an existing Waiting job and its scheduled task.
        InitializeRetentionPolicyJobQueue(JobQueueEntry);
        CreateRetentionPolicyJobQueueEntry(RunningJobQueueEntry, RunningJobQueueEntry.Status::"In Process");
        CreateRetentionPolicyJobQueueEntry(WaitingJobQueueEntry, WaitingJobQueueEntry.Status::Waiting);
        ExpectedJobQueueEntry := WaitingJobQueueEntry;

        BindSubscription(this);
        Assert.IsFalse(RetentionPolicyJQ.ScheduleContinuation(), 'Preserving a Waiting job must not report scheduling.');
        Assert.IsFalse(RetentionPolicyJQ.ScheduleContinuation(), 'Preserving a Waiting job must not report scheduling.');
        UnbindSubscription(this);

        Assert.AreEqual(2, JobQueueEntry.Count(), 'A Waiting continuation must prevent duplicate retention jobs.');
        WaitingJobQueueEntry.Get(ExpectedJobQueueEntry.ID);
        WaitingJobQueueEntry.TestField(Status, WaitingJobQueueEntry.Status::Waiting);
        WaitingJobQueueEntry.TestField("System Task ID", ExpectedJobQueueEntry."System Task ID");
        WaitingJobQueueEntry.TestField("Earliest Start Date/Time", ExpectedJobQueueEntry."Earliest Start Date/Time");
        WaitingJobQueueEntry.TestField("No. of Attempts to Run", ExpectedJobQueueEntry."No. of Attempts to Run");
        RunningJobQueueEntry.Get(RunningJobQueueEntry.ID);
        RunningJobQueueEntry.TestField(Status, RunningJobQueueEntry.Status::"In Process");
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    [Scope('OnPrem')]
    procedure RetentionContinuationPrefersWaitingOverReadyJob()
    var
        JobQueueEntry: Record "Job Queue Entry";
    begin
        // [SCENARIO 649571] A Waiting continuation takes priority over a Ready job that sorts before it.
        VerifyRetentionContinuationPrefersWaitingJob(JobQueueEntry.Status::Ready);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    [Scope('OnPrem')]
    procedure RetentionContinuationPrefersWaitingOverOnHoldJob()
    var
        JobQueueEntry: Record "Job Queue Entry";
    begin
        // [SCENARIO 649571] A Waiting continuation takes priority over an On Hold job that sorts before it.
        VerifyRetentionContinuationPrefersWaitingJob(JobQueueEntry.Status::"On Hold");
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    [Scope('OnPrem')]
    procedure RetentionContinuationRestartsReadyJob()
    var
        JobQueueEntry: Record "Job Queue Entry";
    begin
        // [SCENARIO 649571] A Ready retention job is still restarted rather than duplicated.
        VerifyRetentionContinuationRestartsJob(JobQueueEntry.Status::Ready);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    [Scope('OnPrem')]
    procedure RetentionContinuationRestartsOnHoldJob()
    var
        JobQueueEntry: Record "Job Queue Entry";
    begin
        // [SCENARIO 649571] An On Hold retention job is still restarted rather than duplicated.
        VerifyRetentionContinuationRestartsJob(JobQueueEntry.Status::"On Hold");
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    [Scope('OnPrem')]
    procedure RetentionContinuationCreatedWithoutPendingJob()
    var
        JobQueueEntry: Record "Job Queue Entry";
        RunningJobQueueEntry: Record "Job Queue Entry";
        UnrelatedWaitingJobQueueEntry: Record "Job Queue Entry";
        RetentionPolicyJQ: Codeunit "Retention Policy JQ";
    begin
        // [SCENARIO 649571] Running retention jobs and Waiting jobs for another object do not prevent a continuation.
        InitializeRetentionPolicyJobQueue(JobQueueEntry);
        CreateRetentionPolicyJobQueueEntry(RunningJobQueueEntry, RunningJobQueueEntry.Status::"In Process");
        CreateRetentionPolicyJobQueueEntry(UnrelatedWaitingJobQueueEntry, UnrelatedWaitingJobQueueEntry.Status::Waiting);
        UnrelatedWaitingJobQueueEntry."Object ID to Run" := Codeunit::"Job Queue - Enqueue";
        UnrelatedWaitingJobQueueEntry.Modify();

        BindSubscription(this);
        Assert.IsTrue(RetentionPolicyJQ.ScheduleContinuation(), 'Creating a retention continuation must report scheduling.');
        UnbindSubscription(this);

        Assert.AreEqual(2, JobQueueEntry.Count(), 'A continuation must be created when no retention job is pending.');
        JobQueueEntry.SetRange(Status, JobQueueEntry.Status::Ready);
        JobQueueEntry.FindFirst();
        JobQueueEntry.TestField("Job Queue Category Code", 'RETENTION');
        JobQueueEntry.TestField("Recurring Job", false);
        JobQueueEntry.TestField("System Task ID");
        RunningJobQueueEntry.Get(RunningJobQueueEntry.ID);
        RunningJobQueueEntry.TestField(Status, RunningJobQueueEntry.Status::"In Process");
        UnrelatedWaitingJobQueueEntry.Get(UnrelatedWaitingJobQueueEntry.ID);
        UnrelatedWaitingJobQueueEntry.TestField(Status, UnrelatedWaitingJobQueueEntry.Status::Waiting);
    end;

    local procedure InitializeRetentionPolicyJobQueue(var JobQueueEntry: Record "Job Queue Entry")
    begin
        JobQueueEntry.SetRange("Object Type to Run", JobQueueEntry."Object Type to Run"::Codeunit);
        JobQueueEntry.SetRange("Object ID to Run", Codeunit::"Retention Policy JQ");
        JobQueueEntry.DeleteAll();
    end;

    local procedure CreateRetentionPolicyJobQueueEntry(var JobQueueEntry: Record "Job Queue Entry"; InitialStatus: Option)
    begin
        Clear(JobQueueEntry);
        CreateJobQueueEntry(JobQueueEntry, InitialStatus);
        JobQueueEntry."No. of Attempts to Run" := 3;
        JobQueueEntry."Object Type to Run" := JobQueueEntry."Object Type to Run"::Codeunit;
        JobQueueEntry."Object ID to Run" := Codeunit::"Retention Policy JQ";
        JobQueueEntry."Job Queue Category Code" := 'RETENTION';
        JobQueueEntry."System Task ID" := CreateGuid();
        JobQueueEntry."Earliest Start Date/Time" := CurrentDateTime() + 60000;
        JobQueueEntry.Modify();
        // Capture the persisted DateTime precision before checking that scheduling preserves it.
        JobQueueEntry.Get(JobQueueEntry.ID);
    end;

    local procedure VerifyRetentionContinuationPrefersWaitingJob(InitialStatus: Option)
    var
        JobQueueEntry: Record "Job Queue Entry";
        RestartableJobQueueEntry: Record "Job Queue Entry";
        WaitingJobQueueEntry: Record "Job Queue Entry";
        ExpectedRestartableJobQueueEntry: Record "Job Queue Entry";
        ExpectedWaitingJobQueueEntry: Record "Job Queue Entry";
        RetentionPolicyJQ: Codeunit "Retention Policy JQ";
    begin
        InitializeRetentionPolicyJobQueue(JobQueueEntry);
        CreateRetentionPolicyJobQueueEntry(RestartableJobQueueEntry, InitialStatus);
        CreateRetentionPolicyJobQueueEntry(WaitingJobQueueEntry, InitialStatus);

        // Assign Waiting to the last persisted ID so the original mixed-status lookup finds the restartable job first.
        JobQueueEntry.SetCurrentKey(ID);
        JobQueueEntry.FindLast();
        WaitingJobQueueEntry := JobQueueEntry;
        WaitingJobQueueEntry.Status := WaitingJobQueueEntry.Status::Waiting;
        WaitingJobQueueEntry.Modify();
        WaitingJobQueueEntry.Get(WaitingJobQueueEntry.ID);
        ExpectedWaitingJobQueueEntry := WaitingJobQueueEntry;

        JobQueueEntry.SetFilter(Status, '%1|%2|%3', JobQueueEntry.Status::Ready, JobQueueEntry.Status::"On Hold", JobQueueEntry.Status::Waiting);
        JobQueueEntry.FindFirst();
        Assert.IsTrue(JobQueueEntry.Status = InitialStatus, 'The mixed-status lookup must return the restartable job first.');
        RestartableJobQueueEntry := JobQueueEntry;
        ExpectedRestartableJobQueueEntry := RestartableJobQueueEntry;
        JobQueueEntry.SetRange(Status);
        Assert.AreEqual(2, JobQueueEntry.Count(), 'The fixture must contain both pending retention jobs.');
        WaitingJobQueueEntry.TestField("System Task ID");
        RestartableJobQueueEntry.TestField("System Task ID");
        WaitingJobQueueEntry.TestField("No. of Attempts to Run");
        RestartableJobQueueEntry.TestField("No. of Attempts to Run");

        BindSubscription(this);
        Assert.IsFalse(RetentionPolicyJQ.ScheduleContinuation(), 'A Waiting job must prevent scheduling a restartable job.');
        Assert.IsFalse(RetentionPolicyJQ.ScheduleContinuation(), 'A Waiting job must prevent scheduling a restartable job.');
        UnbindSubscription(this);

        Assert.AreEqual(2, JobQueueEntry.Count(), 'Both pending retention jobs must be preserved without duplicates.');
        WaitingJobQueueEntry.Get(ExpectedWaitingJobQueueEntry.ID);
        WaitingJobQueueEntry.TestField(Status, ExpectedWaitingJobQueueEntry.Status);
        WaitingJobQueueEntry.TestField("System Task ID", ExpectedWaitingJobQueueEntry."System Task ID");
        WaitingJobQueueEntry.TestField("Earliest Start Date/Time", ExpectedWaitingJobQueueEntry."Earliest Start Date/Time");
        WaitingJobQueueEntry.TestField("No. of Attempts to Run", ExpectedWaitingJobQueueEntry."No. of Attempts to Run");
        RestartableJobQueueEntry.Get(ExpectedRestartableJobQueueEntry.ID);
        RestartableJobQueueEntry.TestField(Status, ExpectedRestartableJobQueueEntry.Status);
        RestartableJobQueueEntry.TestField("System Task ID", ExpectedRestartableJobQueueEntry."System Task ID");
        RestartableJobQueueEntry.TestField("Earliest Start Date/Time", ExpectedRestartableJobQueueEntry."Earliest Start Date/Time");
        RestartableJobQueueEntry.TestField("No. of Attempts to Run", ExpectedRestartableJobQueueEntry."No. of Attempts to Run");
    end;

    local procedure VerifyRetentionContinuationRestartsJob(InitialStatus: Option)
    var
        JobQueueEntry: Record "Job Queue Entry";
        ExistingJobQueueEntry: Record "Job Queue Entry";
        RetentionPolicyJQ: Codeunit "Retention Policy JQ";
        SystemTaskId: Guid;
    begin
        InitializeRetentionPolicyJobQueue(JobQueueEntry);
        CreateRetentionPolicyJobQueueEntry(ExistingJobQueueEntry, InitialStatus);
        SystemTaskId := ExistingJobQueueEntry."System Task ID";

        BindSubscription(this);
        Assert.IsTrue(RetentionPolicyJQ.ScheduleContinuation(), 'Restarting an existing retention job must report scheduling.');
        UnbindSubscription(this);

        Assert.AreEqual(1, JobQueueEntry.Count(), 'The existing retention job must be reused.');
        ExistingJobQueueEntry.Get(ExistingJobQueueEntry.ID);
        ExistingJobQueueEntry.TestField(Status, ExistingJobQueueEntry.Status::Ready);
        ExistingJobQueueEntry.TestField("No. of Attempts to Run", 0);
        Assert.AreNotEqual(SystemTaskId, ExistingJobQueueEntry."System Task ID", 'The existing retention job must be restarted.');
    end;

    local procedure CreateJobQueueEntry(var JobQueueEntry: Record "Job Queue Entry"; InitialStatus: Option)
    begin
        JobQueueEntry.Init();
        JobQueueEntry."No. of Attempts to Run" := 3;
        JobQueueEntry.Status := InitialStatus;
        JobQueueEntry.Insert(true);
    end;

    local procedure VerifyErrorInJobQueueEntryAndLog(JobQueueEntry: Record "Job Queue Entry"; JobQueueLogEntry: Record "Job Queue Log Entry"; ExpectedErrorMessage: Text)
    begin
        JobQueueLogEntry.TestField(Status, JobQueueLogEntry.Status::Error);
        JobQueueLogEntry.TestField("Error Message", ExpectedErrorMessage);
        JobQueueEntry.Find();
        JobQueueEntry.TestField(Status, JobQueueEntry.Status::Error);
        JobQueueEntry.TestField("Error Message", ExpectedErrorMessage);
    end;

    local procedure GetSafeTimeAfterCurrent(): Time
    begin
        if DT2Time(CurrentDateTime) >= 230000T then
            exit(235959T);
        exit(DT2Time(CurrentDateTime + 3600000));
    end;

    local procedure GetSafeTimeBeforeCurrent(): Time
    begin
        if DT2Time(CurrentDateTime) <= 010000T then
            exit(000001T);
        exit(DT2Time(CurrentDateTime - 3600000));
    end;

    [PageHandler]
    [Scope('OnPrem')]
    procedure JobQueueEntryCardPageHandler(var JobQueueEntryCard: TestPage "Job Queue Entry Card")
    begin
    end;

    [MessageHandler]
    [Scope('OnPrem')]
    procedure LogErrorMessageHandler(Message: Text)
    begin
        Assert.ExpectedMessage(LibraryVariableStorage.DequeueText(), Message);
    end;

    [MessageHandler]
    [Scope('OnPrem')]
    procedure NeutralMessageHandler(Message: Text)
    begin
    end;

    [ConfirmHandler]
    [Scope('OnPrem')]
    procedure ConfirmationHandlerYes(Question: Text[1024]; var Answer: Boolean);
    begin
        Answer := true;
    end;

    [SendNotificationHandler]
    [Scope('OnPrem')]
    procedure SendNotificationHandler(var Notification: Notification): Boolean
    var
        JobQueueEntry: Record "Job Queue Entry";
        JobQueueSendNotification: Codeunit "Job Queue - Send Notification";
        JobQueueEntryCard: Page "Job Queue Entry Card";
    begin
        Assert.AreEqual(LibraryVariableStorage.DequeueText(), Notification.GetData(JobQueueEntry.FieldName(ID)),
          'Notification contained wrong job queue entry ID');
        Assert.AreEqual(JobQueueEntryCard.GetChooseSetOnHoldMsg(), Notification.Message, 'Notification contained wrong message');
        JobQueueSendNotification.SetJobQueueEntryStatusToOnHold(Notification);
    end;

    [MessageHandler]
    procedure ApprovalRequestSentHandler(Message: Text[1024])
    begin
        Assert.IsSubstring('An approval request has been sent.', Message);
    end;

    [EventSubscriber(ObjectType::Table, Database::"Job Queue Entry", 'OnBeforeScheduleTask', '', false, false)]
    local procedure OnBeforeScheduleTask(var JobQueueEntry: Record "Job Queue Entry"; var TaskGUID: Guid; var IsHandled: Boolean)
    begin
        TaskGUID := CreateGuid();
        IsHandled := true;
    end;
}
