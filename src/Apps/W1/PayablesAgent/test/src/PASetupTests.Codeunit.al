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
using System.Threading;

codeunit 133723 "PA Setup Tests"
{
    Subtype = Test;
    TestType = Uncategorized;
    TestPermissions = Disabled;
    RequiredTestIsolation = Function;
    TestHttpRequestPolicy = BlockOutboundRequests;
    Access = Internal;

    var
        PATestFixtures: Codeunit "PA Test Fixtures";
        Assert: Codeunit Assert;
        LibraryVariableStorage: Codeunit "Library - Variable Storage";
        ProbeBody: Text;
        InboxReads: Integer;
        Probes: Integer;
        IncludeBacklog: Boolean;
        PromptCount: Integer;
        ProbeFilter: Text;
        ProbePath: Text;
        OtherAgentWarnings: Integer;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure CopiedCompanyStartsClean()
    var
        Target: Record Company;
        Source: Record "PA Source Setup";
        CopiedSource: Record "PA Source Setup";
        Waiting: Record "PA Waiting Item";
        Schedule: Record "PA Retrieval Schedule";
        History: Record "Payables Agent Work Item";
        Location: Record "PA Outlook Setup";
        Resolution: Record "PA Receipt Resolution";
        Sender: Record "PA Known Sender";
        Entry: Record "PA Retention Entry";
        Inbox: Record "Email Inbox";
        Fake: Codeunit "PA Fake Source";
        Update: Codeunit "PA Setup Update";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 659512] M-02 Reset only copied PA state, not shared Email data or the source company.
        Fake.CreateSource(Source);

        // [GIVEN] A new test company seeded with the same source and copies of its PA records.
        Target.Name := CopyStr('PA-659512-' + Format(CreateGuid(), 0, 4), 1, MaxStrLen(Target.Name));
        Target."Evaluation Company" := true;
        Target.Insert();
        CopiedSource.ChangeCompany(Target.Name);
        CopiedSource.TransferFields(Source);
        CopiedSource."Run ID" := CreateGuid();
        CopiedSource.Insert();
        Location.ChangeCompany(Target.Name);
        Location."Source Id" := Source.Id;
        Location."Monitoring Consent" := true;
        Location.Insert();
        Schedule.ChangeCompany(Target.Name);
        Schedule."Activation ID" := CreateGuid();
        Schedule.Insert();
        Sender.ChangeCompany(Target.Name);
        Sender."Source Id" := Source.Id;
        Sender.Email := 'test@example.com';
        Sender.Insert();
        Inbox.ChangeCompany(Target.Name);
        Inbox.Insert();
        Waiting.ChangeCompany(Target.Name);
        Waiting."Source Id" := Source.Id;
        Waiting."Linked Record" := Inbox.RecordId();
        Waiting.Insert();
        History.ChangeCompany(Target.Name);
        History."Source Id" := Source.Id;
        History."Linked Record" := Inbox.RecordId();
        History.Insert();
        Resolution.ChangeCompany(Target.Name);
        Resolution."Source Id" := Source.Id;
        Resolution.Insert();
        Entry.ChangeCompany(Target.Name);
        Entry."Linked Record" := History.RecordId();
        Entry.Insert();

        // [WHEN] The copy handler clears the new company's local state.
        Update.ClearCopiedCompany(Target.Name);

        // [THEN] The original source and the shared inbox in the target remain untouched.
        Assert.IsTrue(Source.Get(Source.Id), 'Original company');
        Assert.IsTrue(Inbox.Get(Inbox.Id), 'Shared email');
        Assert.IsTrue(CopiedSource.IsEmpty(), 'Sources and reservations');
        Assert.IsTrue(Location.IsEmpty(), 'Mailbox consent');
        Assert.IsTrue(Schedule.IsEmpty(), 'Schedule');
        Assert.IsTrue(Sender.IsEmpty(), 'Known senders');
        Assert.IsTrue(Waiting.IsEmpty(), 'Waiting items');
        Assert.IsTrue(History.IsEmpty(), 'Work items');
        Assert.IsTrue(Resolution.IsEmpty(), 'Receipt audit');
        Assert.IsTrue(Entry.IsEmpty(), 'Retention references');
    end;

#if not CLEAN30
    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    [HandlerFunctions('OtherAgentWarning')]
    procedure OtherAgentCannotOpenLocalSources()
    var
        TempAccess: Record "Agent Access Control" temporary;
        TempSetup: Record "Payables Agent Setup" temporary;
        Fake: Codeunit "PA Fake Source";
        AgentManagement: Codeunit Agent;
        SetupPage: Page "Payables Agent Setup";
        Dialog: TestPage "Payables Agent Setup";
        OtherId: Guid;
        OtherName: Code[50];
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 659512] SRC-08, RET-14 Setup opened for another agent must guard both navigation paths.
        Fake.PrepareCompany();
        Clear(OtherAgentWarnings);

        // [GIVEN] The page was requested for an agent other than the current company's configured one.
        OtherName := CopyStr('PA-TEST-' + Format(CreateGuid(), 0, 4), 1, MaxStrLen(OtherName));
        OtherId := AgentManagement.Create("Agent Metadata Provider"::"Payables Agent", OtherName, OtherName, TempAccess);
        TempSetup.SetRange("User Security Id", OtherId);
        SetupPage.SetTableView(TempSetup);
        Dialog.Trap();
        SetupPage.Run();

        // [WHEN] Both drilldowns are invoked without any handler for a destination page.
        Dialog.ManageSources.Drilldown();
        Dialog.DocumentCleanup.Drilldown();
        Dialog.Cancel().Invoke();

        // [THEN] The page and each link explained the restriction.
        Assert.AreEqual(3, OtherAgentWarnings, 'No current-company data opened');
    end;

    [MessageHandler]
    procedure OtherAgentWarning(MessageText: Text[1024])
    begin
        if MessageText.Contains('isn''t the Payables Agent of the company') then
            OtherAgentWarnings += 1;
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    [HandlerFunctions('SaveSourceFromSetup')]
    procedure CancelAgentSetupKeepsSavedSource()
    var
        Source: Record "PA Source Setup";
        Parent: TestPage "Payables Agent Setup";
        BeforeCount: Integer;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 659512] SRC-09 Changes saved from the Sources list survive cancellation of the parent setup.
        PATestFixtures.PrepareEvaluationVersion(2);
        Source.SetRange(Type, "PA Source Type"::Email);
        BeforeCount := Source.Count();

        // [WHEN] Save an independent draft and cancel the parent.
        Parent.OpenEdit();
        Parent.ManageSources.Drilldown();
        Parent.Cancel().Invoke();

        // [THEN] The new draft remains.
        Assert.AreEqual(BeforeCount + 1, Source.Count(), 'Independently saved source');
    end;

    [ModalPageHandler]
    procedure SaveSourceFromSetup(var Sources: TestPage "PA Sources")
    var
        Card: TestPage "PA Source Card";
    begin
        Card.OpenNew();
        Card.Name.SetValue('Independent draft');
        Card.Close();
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure DraftRequiresConsentBeforeGraph()
    var
        Source: Record "PA Source Setup";
        Location: Record "PA Outlook Setup";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 659512] SRC-02 No HTTP request may precede review and monitoring consent.
        PATestFixtures.PrepareEvaluationVersion(2);
        CreateLocation(Source, Location, RegisterMailbox(), '');
        Source."Review Policy" := "PA Email Review Policy"::Always;
        Source.Modify(true);

        // [WHEN] The mailbox has no consent.
        asserterror Source.SetEnabled(true);

        // [THEN] Refuse enablement locally.
        Assert.ExpectedError('monitoring consent');
        Assert.ExpectedErrorCode('Dialog');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    [HandlerFunctions('MailboxProbe,ChooseBacklog')]
    procedure ReenableOnlyPromptsForConfirmedMail()
    var
        Source: Record "PA Source Setup";
        Location: Record "PA Outlook Setup";
        Waiting: Record "PA Waiting Item";
        SkipToken: Codeunit "Skip Outlook API Token Request";
        OldStart: DateTime;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 659512] SRC-04, SRC-05, FIND-06 Disable and re-enable without disturbing saved work.
        InitializeProbe(Source, Location, SkipToken);

        // [GIVEN] First enablement before activation has no retrieval floor or backlog check.
        Source.SetEnabled(true);
        Assert.AreEqual(0DT, Source."Start Date", 'First run sets the floor');
        Assert.AreEqual(0, Probes, 'No first-enable probe');
        OldStart := CreateDateTime(20261201D, 120000T);
        Source."Start Date" := OldStart;
        Source.Modify(true);
        Waiting."Source Id" := Source.Id;
        Waiting."Item Id" := 'saved';
        Waiting."Receipt State" := "PA Receipt State"::Pending;
        Waiting.Insert(true);
        Source.SetEnabled(false);

        // [WHEN] Include the backlog, then decline it.
        IncludeBacklog := true;
        Source.SetEnabled(true);
        Assert.AreEqual(OldStart, Source."Start Date", 'Yes preserves date');
        Assert.IsTrue(ProbeFilter.Contains(Format(OldStart, 0, 9)), 'Probe starts at the saved date');
        Assert.IsTrue(ProbePath.EndsWith('/mailFolders/inbox/messages'), 'Default folder only');
        Source.SetEnabled(false);
        IncludeBacklog := false;
        Source.SetEnabled(true);
        Assert.IsTrue(Source."Start Date" > OldStart, 'No advances date');
        Source.SetEnabled(false);
        ProbeBody := '{"@odata.count":0,"value":[]}';
        Source.SetEnabled(true);

        // [THEN] Confirmed empty mail did not prompt and the same waiting item still needs a receipt.
        Assert.AreEqual(2, PromptCount, 'Only confirmed matches prompt');
        Assert.AreEqual(3, Probes, 'One check on each re-enable');
        Assert.AreEqual(4, InboxReads, 'Verify access before each enablement');
        Waiting.Get(Waiting."Entry No.");
        Assert.AreEqual("PA Receipt State"::Pending, Waiting."Receipt State", 'Saved work untouched');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    [HandlerFunctions('MailboxProbe,ChooseBacklog')]
    procedure FailedProbePreservesState()
    var
        Source: Record "PA Source Setup";
        Location: Record "PA Outlook Setup";
        Inbox: Record "Email Inbox";
        EmailMessage: Codeunit "Email Message";
        SkipToken: Codeunit "Skip Outlook API Token Request";
        OldStart: DateTime;
        MessageId: Guid;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 659512] SRC-12 A malformed probe cannot discard the date, inbox row or attachment.
        InitializeProbe(Source, Location, SkipToken);
        OldStart := CreateDateTime(20261201D, 120000T);
        Source."Start Date" := OldStart;
        Source.Modify(true);
        EmailMessage.Create('test@example.com', 'Saved mail', '', false);
        EmailMessage.AddAttachment('saved.txt', 'text/plain', 'c2F2ZWQ=');
        MessageId := EmailMessage.GetId();
        Inbox."Message Id" := MessageId;
        Inbox."Account Id" := Location."Email Account Id";
        Inbox.Insert();

        // [WHEN] The check returns an incomplete response.
        ProbeBody := '{"value":[]}';
        Assert.IsFalse(TryEnable(Source), 'Probe must fail');
        Source.Get(Source.Id);
        Assert.IsFalse(Source.Enabled, 'Stay disabled');
        Assert.AreEqual(OldStart, Source."Start Date", 'No silent reset');
        Assert.AreEqual(0, PromptCount, 'No confirmation for unknown results');

        // [THEN] Retry offers the same choice without touching the local email.
        ProbeBody := '{"@odata.count":1,"value":[{"id":"A"}]}';
        IncludeBacklog := true;
        Source.SetEnabled(true);
        Assert.AreEqual(1, PromptCount, 'Prompt on successful retry');
        Inbox.Get(Inbox.Id);
        Assert.AreEqual(MessageId, Inbox."Message Id", 'Same message');
        Assert.IsTrue(EmailMessage.Get(MessageId), 'Stored original');
        Assert.IsTrue(EmailMessage.Attachments_First(), 'Stored attachment');
        Assert.AreEqual('c2F2ZWQ=', EmailMessage.Attachments_GetContentBase64(), 'Bytes unchanged');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    [HandlerFunctions('MailboxProbe')]
    procedure CopiedSourceKeepsSwitchDateOnFirstEnable()
    var
        Source: Record "PA Source Setup";
        Location: Record "PA Outlook Setup";
        SkipToken: Codeunit "Skip Outlook API Token Request";
        SwitchAt: DateTime;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 659512] UPG-05, UPG-06 The first enablement of a transferred mailbox must include mail since the switch.
        InitializeProbe(Source, Location, SkipToken);
        SwitchAt := CurrentDateTime() - 60000;
        Source."Start Date" := SwitchAt;
        Source."First Enable After Handover" := true;
        Source.Modify(true);

        // [WHEN] Enable the reviewed mailbox.
        Source.SetEnabled(true);

        // [THEN] Verify access, but skip the backlog choice exactly once.
        Assert.AreEqual(1, InboxReads, 'Inbox verified');
        Assert.AreEqual(0, Probes, 'No backlog probe');
        Assert.AreEqual(SwitchAt, Source."Start Date", 'Switch time preserved');
        Assert.IsFalse(Source."First Enable After Handover", 'First enablement consumed');
    end;

    local procedure InitializeProbe(var Source: Record "PA Source Setup"; var Location: Record "PA Outlook Setup"; var SkipToken: Codeunit "Skip Outlook API Token Request")
    begin
        PATestFixtures.PrepareEvaluationVersion(2);
        Clear(InboxReads);
        Clear(Probes);
        Clear(PromptCount);
        ProbeBody := '{"@odata.count":1,"value":[{"id":"A"}]}';
        BindSubscription(SkipToken);
        SkipToken.SetSkipTokenRequest(true);
        CreateLocation(Source, Location, RegisterMailbox(), '');
        Location."Monitoring Consent" := true;
        Location.Modify(true);
        Source."Review Policy" := "PA Email Review Policy"::Always;
        Source.Modify(true);
    end;

    [TryFunction]
    local procedure TryEnable(var Source: Record "PA Source Setup")
    begin
        Source.SetEnabled(true);
    end;

    [HttpClientHandler]
    procedure MailboxProbe(Request: TestHttpRequestMessage; var Response: TestHttpResponseMessage): Boolean
    begin
        Response.HttpStatusCode := 200;
        if Request.Path.EndsWith('/mailFolders/inbox') then begin
            InboxReads += 1;
            Response.Content.WriteFrom('{"id":"folder-ID","displayName":"Posteingang"}');
        end else begin
            Probes += 1;
            ProbePath := Request.Path;
            ProbeFilter := Request.QueryParameters.Get('$filter');
            Response.Content.WriteFrom(ProbeBody);
        end;
        exit(false);
    end;

    [ConfirmHandler]
    procedure ChooseBacklog(Question: Text[1024]; var Reply: Boolean)
    begin
        PromptCount += 1;
        Reply := IncludeBacklog;
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    [HandlerFunctions('AcceptSwitch')]
    procedure SwitchWithoutMailboxIsOneWay()
    var
        Setup: Record "Payables Agent Setup";
        Source: Record "PA Source Setup";
        Store: Codeunit "PA Draft Based Setup Store";
        EmptyId: Guid;
        BeforeCount: Integer;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 659512] UPG-04, UPG-05 Switching without V1 mail must not create a mailbox or allow reversal.
        PATestFixtures.PrepareEvaluationVersion(1);

        // [GIVEN] No configured mailbox or existing agent association for this rollback-only switch.
        Setup.FindFirst();
        Clear(Setup."User Security Id");
        Setup.Modify();
        Store.Synchronize(false, false, EmptyId, '', '', false);
        Source.SetRange(Type, "PA Source Type"::Email);
        BeforeCount := Source.Count();

        // [WHEN] The switch succeeds and the preview selector is changed back.
        SwitchToV2(Setup);
        Assert.AreEqual(BeforeCount, Source.Count(), 'No mailbox copy');
        Setup.Get(Setup.Id);
#pragma warning disable AL0432
        Setup."Preview Version" := Setup."Preview Version"::" ";
#pragma warning restore AL0432
        asserterror Setup.Modify(true);

        // [THEN] Reverse handover is refused.
        Assert.ExpectedError('cannot switch back');
        Assert.ExpectedErrorCode('Dialog');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    [HandlerFunctions('AcceptSwitch')]
    procedure CopyPreservesSwitchFloor()
    var
        Setup: Record "Payables Agent Setup";
        Source: Record "PA Source Setup";
        Location: Record "PA Outlook Setup";
        Sender: Record "PA Known Sender";
        Copied: Record "PA Known Sender";
        Schedule: Record "PA Retrieval Schedule";
        Store: Codeunit "PA Draft Based Setup Store";
        AccountId: Guid;
        ScheduleCount: Integer;
        SwitchTime: DateTime;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 659512] UPG-04, UPG-05, UPG-06 One switch copies the mailbox and sender policies once.
        PATestFixtures.PrepareEvaluationVersion(1);

        // [GIVEN] An idle V1 mailbox with a chosen folder and three sender policies.
        Setup.FindFirst();
        Clear(Setup."User Security Id");
        Setup."Monitor Outlook" := true;
        Setup.Modify();
        AccountId := RegisterMailbox();
        Store.Synchronize(false, false, AccountId, 'Invoices', 'opaque-folder', true);
        InsertLegacySender(Sender, 'ask', "PA Sender Policy"::Ask);
        InsertLegacySender(Sender, 'approve', "PA Sender Policy"::Approve);
        InsertLegacySender(Sender, 'reject', "PA Sender Policy"::Reject);
        ScheduleCount := Schedule.Count();

        // [WHEN] The user confirms the persisted version switch.
        SwitchToV2(Setup);
        Setup.Get(Setup.Id);
        SwitchTime := Setup."V2 Switch At";

        // [THEN] The old monitor stops and the saved copy cannot retrieve before explicit configuration.
        Assert.IsFalse(Setup."Monitor Outlook", 'Monitoring stopped');
        Assert.AreNotEqual(0DT, SwitchTime, 'Switch time recorded');
        Location.SetRange("Email Account Id", AccountId);
        Assert.AreEqual(1, Location.Count(), 'One mailbox transfer');
        Location.FindFirst();
        Source.Get(Location."Source Id");
        Assert.IsFalse(Source.Enabled, 'Disabled copy');
        Assert.AreEqual(SwitchTime, Source."Start Date", 'Switch floor');
        Assert.AreEqual("PA Email Review Policy"::Unset, Source."Review Policy", 'Explicit review needed');
        Assert.AreEqual('opaque-folder', Location."Folder Id", 'Original folder');
        Assert.IsTrue(Location."Monitoring Consent", 'Keep matching consent');
        Assert.AreEqual("PA Folder Kind"::Unknown, Location."Folder Kind", 'Not yet verified');
        Assert.AreEqual(ScheduleCount, Schedule.Count(), 'No schedule at handover');
        Copied.SetRange("Source Id", Source.Id);
        Copied.SetRange(Email, Sender.Email);
        Copied.FindFirst();
        Assert.AreEqual("PA Sender Policy"::Reject, Copied."Sender Policy", 'Reject copied');
        Copied."Sender Policy" := "PA Sender Policy"::Ask;
        Copied.Modify(true);
        Setup.Modify(true);
        Assert.AreEqual(1, Location.Count(), 'No duplicate on later saves');
        Copied.Get(Copied.Id);
        Sender.Get(Sender.Id);
        Assert.AreEqual("PA Sender Policy"::Ask, Copied."Sender Policy", 'Keep new edit');
        Assert.AreEqual("PA Sender Policy"::Reject, Sender."Sender Policy", 'Leave V1 untouched');
        Assert.AreEqual(SwitchTime, Setup."V2 Switch At", 'No moving floor');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    [HandlerFunctions('DeclineSwitch')]
    procedure CancelLeavesLegacySettingsUnchanged()
    var
        Setup: Record "Payables Agent Setup";
        Version: Codeunit "PA V1V2 Flag";
        Source: Record "PA Source Setup";
        BeforeCount: Integer;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 659512] UPG-04 Cancel before any V1 changes.
        PATestFixtures.PrepareEvaluationVersion(1);

        // [GIVEN] V1 monitoring is configured.
        Setup.FindFirst();
        Setup."Monitor Outlook" := true;
        Setup.Modify();
        BeforeCount := Source.Count();

        // [WHEN] The supervisor declines the switch.
        SwitchToV2(Setup);
        Setup.Get(Setup.Id);

        // [THEN] No version, settings or work changed.
        Assert.IsFalse(Version.IsV2Active(), 'Still V1');
        Assert.IsTrue(Setup."Monitor Outlook", 'Monitoring unchanged');
        Assert.AreEqual(0DT, Setup."V2 Switch At", 'No switch time');
        Assert.AreEqual(BeforeCount, Source.Count(), 'No source created');
    end;

    local procedure InsertLegacySender(var Sender: Record "PA Known Sender"; Prefix: Text; Policy: Enum "PA Sender Policy")
    begin
        Clear(Sender);
        Sender.Email := CopyStr(Prefix + Format(CreateGuid(), 0, 4) + '@example.com', 1, MaxStrLen(Sender.Email));
        Sender."Sender Policy" := Policy;
        Sender.Insert();
    end;

    local procedure SwitchToV2(var Setup: Record "Payables Agent Setup")
    begin
#pragma warning disable AL0432
        Setup."Preview Version" := Setup."Preview Version"::"V2 Preview";
#pragma warning restore AL0432
        Setup.Modify(true);
    end;

    [ConfirmHandler]
    procedure AcceptSwitch(Question: Text[1024]; var Reply: Boolean)
    begin
        Reply := true;
    end;

    [ConfirmHandler]
    procedure DeclineSwitch(Question: Text[1024]; var Reply: Boolean)
    begin
        Reply := false;
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure ForegroundImportBlocksHandover()
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 659512] UPG-07 A foreground copy has a new job ID but still uses the AGENT service.
        VerifyImportBlocksHandover(false);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure ScheduledImportBlocksHandover()
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 659512] UPG-07 An in-process recurring job blocks handover.
        VerifyImportBlocksHandover(true);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure SwitchedCompanyRefusesLegacyImportOnly()
    var
        Job: Record "Job Queue Entry";
        Store: Codeunit "PA Draft Based Setup Store";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 659512] UPG-04, UPG-08 A V2 company must not run the legacy importer for AGENT.
        PATestFixtures.PrepareEvaluationVersion(2);

        // [GIVEN] A different E-Document service and an unrelated job targeting the same record.
        InitializeImportJob(Job, 'OTHER');
        Store.CheckImportStart(Job);
        InitializeImportJob(Job, 'AGENT');
        Job."Object ID to Run" := Codeunit::"PA Fake Source";
        Store.CheckImportStart(Job);

        // [WHEN] A delayed import starts after the company has switched.
        InitializeImportJob(Job, 'AGENT');
        asserterror Store.CheckImportStart(Job);

        // [THEN] The importer cannot reach Outlook.
        Assert.ExpectedError('version 2');
        Assert.ExpectedErrorCode('Dialog');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure SwitchedCompanyStopsRecurringDispatcher()
    var
        Job: Record "Job Queue Entry";
        Dispatcher: Codeunit "Job Queue Dispatcher";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 659512] UPG-08 A delayed recurring dispatch reaches the PA startup guard after handover.
        InitializeDelayedImport(Job);

        // [WHEN] The actual dispatcher starts the recurring job.
        asserterror Dispatcher.Run(Job);

        // [THEN] The guard rejected it after the dispatcher committed the in-process state.
        Assert.ExpectedError('managed by Payables Agent version 2');
        Assert.ExpectedErrorCode('Dialog');
        Job.Get(Job.ID);
        Assert.AreEqual(Job.Status::"In Process", Job.Status, 'Visible to handover');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    [HandlerFunctions('AcceptForegroundRun,CaptureForegroundResult')]
    procedure SwitchedCompanyStopsForegroundCopy()
    var
        Job: Record "Job Queue Entry";
        Management: Codeunit "Job Queue Management";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 659512] UPG-08 Run once creates a different job but retains the AGENT service identity.
        InitializeDelayedImport(Job);

        // [WHEN] The same action as Run once in the foreground creates and dispatches a copy.
        Management.RunJobQueueEntryOnce(Job);

        // [THEN] The error handler reports PA's refusal and the recurring job remains unchanged.
        Assert.IsTrue(LibraryVariableStorage.DequeueText().Contains('managed by Payables Agent version 2'), 'Foreground guard');
        LibraryVariableStorage.AssertEmpty();
        Job.Get(Job.ID);
        Assert.AreEqual(Job.Status::Ready, Job.Status, 'Original job not started');
    end;

    local procedure InitializeDelayedImport(var Job: Record "Job Queue Entry")
    var
        EnvironmentInformation: Codeunit "Environment Information";
    begin
        Assert.IsFalse(EnvironmentInformation.CanStartSession(), 'Requires isolation for dispatcher commits');
        PATestFixtures.PrepareEvaluationVersion(2);
        InitializeImportJob(Job, 'AGENT');
        Job."Recurring Job" := true;
        Job.Status := Job.Status::Ready;
        Job.Insert();
        Commit();
    end;

    [ConfirmHandler]
    procedure AcceptForegroundRun(Question: Text[1024]; var Reply: Boolean)
    begin
        Reply := Question.Contains('foreground');
    end;

    [MessageHandler]
    procedure CaptureForegroundResult(Message: Text[1024])
    begin
        LibraryVariableStorage.Enqueue(Message);
    end;

    local procedure VerifyImportBlocksHandover(Recurring: Boolean)
    var
        Job: Record "Job Queue Entry";
        Store: Codeunit "PA Draft Based Setup Store";
    begin
        PATestFixtures.PrepareEvaluationVersion(1);

        // [GIVEN] A matching job has entered the state committed by Job Queue Dispatcher.
        InitializeImportJob(Job, 'AGENT');
        Job."Recurring Job" := Recurring;
        Job.Status := Job.Status::"In Process";
        Job.Insert();
        Store.CheckImportStart(Job);

        // [WHEN] Handover checks for either kind of import.
        asserterror Store.CheckImportIdle();

        // [THEN] No handover may start.
        Assert.ExpectedError('import is running');
        Assert.ExpectedErrorCode('Dialog');
    end;

    local procedure InitializeImportJob(var Job: Record "Job Queue Entry"; ServiceCode: Code[20])
    var
        Worker: Record "PA Source Session";
    begin
        Worker."Run Id" := CreateGuid();
        Worker.InitializeImportJob(Job, ServiceCode);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure DraftSourceCardKeepsExplicitSettings()
    var
        Source: Record "PA Source Setup";
        Card: TestPage "PA Source Card";
        Setup: Codeunit "PA Setup";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 659512] SRC-01, SRC-02 Save a disabled Outlook draft with an explicit policy.
        PATestFixtures.PrepareEvaluationVersion(2);

        // [GIVEN] A fresh V2 source card.
        Card.OpenNew();
        Card.Name.SetValue('Draft ' + Format(CreateGuid()));
        Source.SetRange(Name, Card.Name.Value());

        // [WHEN] The user chooses a review policy and saves without enabling.
        Card."Review Policy".SetValue("PA Email Review Policy"::Always);
        Card.Close();

        // [THEN] Independent saved settings do not enable V1 monitoring.
        Source.FindFirst();
        Assert.IsFalse(Source.Enabled, 'Disabled');
        Assert.AreEqual("PA Retrieval Interval"::EveryMinute, Source."Retrieval Interval", 'Default interval');
        Assert.AreEqual("PA Email Review Policy"::Always, Source."Review Policy", 'Saved review');
        Assert.IsFalse(Setup.SupportsEmailMonitoring(), 'V1 monitoring not enabled');
    end;
#endif

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure BlankInboxConflictsWithLocalizedInbox()
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 659512] SRC-03 A disabled source reserves the same location as a localized Inbox.
        VerifyDuplicateInbox('', 'folder-ID');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure LocalizedInboxConflictsWithBlankInbox()
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 659512] SRC-03 The explicit Inbox also blocks a later blank selection.
        VerifyDuplicateInbox('folder-ID', '');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure SeparateFoldersAndLockedLocation()
    var
        Source: Record "PA Source Setup";
        Other: Record "PA Source Setup";
        Location: Record "PA Outlook Setup";
        Second: Record "PA Outlook Setup";
        AccountId: Guid;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 659512] SRC-01, SRC-07 Compare the entire folder ID. Lock it after the first run.
        AccountId := RegisterMailbox();

        // [GIVEN] Two disabled sources with case-distinct IDs in the same mailbox.
        CreateLocation(Source, Location, AccountId, 'folder-ID');
        CreateLocation(Other, Second, AccountId, 'folder-id');
        Assert.AreEqual("PA Folder Kind"::Inbox, Location."Folder Kind", 'Localized Inbox');
        Assert.AreEqual("PA Folder Kind"::NonInbox, Second."Folder Kind", 'Different opaque ID');
        Assert.IsTrue(Second."Mark Email as Read", 'Read by default');

        // [WHEN] A supervisor attempts to move a previously run source.
        Other."Start Date" := CurrentDateTime();
        Other.Modify(true);
        Second."Folder Id" := 'another-folder';
        asserterror Second.Modify(true);

        // [THEN] The source remains tied to its original location.
        Assert.ExpectedError('location');
        Assert.ExpectedErrorCode('Dialog');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure DeleteRequiresSettledSource()
    var
        Source: Record "PA Source Setup";
        Waiting: Record "PA Waiting Item";
        Stored: Record "Payables Agent Work Item";
        Fake: Codeunit "PA Fake Source";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 659512] SRC-06 Refuse deletion until retrieval, preparation, tagging and admission finish.
        Fake.CreateSource(Source);

        // [GIVEN] Each expected error rolls back the fixture, so use a fresh source for each state.
        Source."Run ID" := CreateGuid();
        Source.Modify(true);
        VerifyDeleteBlocked(Source, 'retrieval');
        Fake.CreateSource(Source);
        Waiting."Source Id" := Source.Id;
        Waiting."Item Id" := 'A';
        Waiting.Insert(true);
        VerifyDeleteBlocked(Source, 'preparation');
        Fake.CreateSource(Source);
        Waiting."Entry No." := 0;
        Waiting."Source Id" := Source.Id;
        Waiting."Preparation State" := "PA Preparation State"::Done;
        Waiting."Receipt State" := "PA Receipt State"::Pending;
        Waiting.Insert(true);
        VerifyDeleteBlocked(Source, 'receipt');

        // [WHEN] A prepared work item still awaits admission.
        Fake.CreateSource(Source);
        Stored."Source Id" := Source.Id;
        Stored."Source Item Id" := 'A';
        Stored.Insert(true);
        VerifyDeleteBlocked(Source, 'work item');

        // [THEN] The final rejection allows deletion without losing history.
        Fake.CreateSource(Source);
        Waiting."Entry No." := 0;
        Waiting."Source Id" := Source.Id;
        Waiting."Receipt State" := "PA Receipt State"::Confirmed;
        Waiting.Insert(true);
        Stored."Entry No." := 0;
        Stored."Source Id" := Source.Id;
        Stored."Admission Status" := "PA Work Item Admission Status"::Rejected;
        Stored.Insert(true);
        Source.Delete(true);
        Assert.IsTrue(Stored.Get(Stored."Entry No."), 'Keep rejected work');
        Assert.IsTrue(Waiting.Get(Waiting."Entry No."), 'Waiting cleanup is independent');
    end;

    [Test]
    procedure IsEmailConfiguredForDemoEmailReturnsTrueWhenConfigured()
    var
        PASetupUpdateParameters: Codeunit "PA Setup Update Parameters";
        PADemoGuide: Codeunit "PA Demo Guide";
    begin
        // [SCENARIO] Email is configured for the demo email when monitoring is on and a mailbox is selected.
        // [GIVEN] A setup proposal with monitoring on and a registered mailbox.
        PATestFixtures.LoadConfiguration(PASetupUpdateParameters, false);
        PATestFixtures.SetEmailMonitoring(PASetupUpdateParameters, true, RegisterMailbox(), "PA Email Review Policy"::Always);

        // [WHEN] The demo guide checks the email configuration.
        // [THEN] Email is reported as configured.
        Assert.IsTrue(PADemoGuide.IsEmailConfiguredForDemoEmail(PASetupUpdateParameters), 'Email should be configured when monitoring is on and a mailbox is set');
    end;

    [Test]
    procedure IsEmailConfiguredForDemoEmailReturnsFalseWhenMonitoringDisabled()
    var
        PASetupUpdateParameters: Codeunit "PA Setup Update Parameters";
        PADemoGuide: Codeunit "PA Demo Guide";
    begin
        // [SCENARIO] Email is not configured for the demo email when monitoring is off.
        // [GIVEN] A setup proposal with a registered mailbox but monitoring off.
        PATestFixtures.LoadConfiguration(PASetupUpdateParameters, false);
        PATestFixtures.SetEmailMonitoring(PASetupUpdateParameters, false, RegisterMailbox(), "PA Email Review Policy"::Always);

        // [WHEN] The demo guide checks the email configuration.
        // [THEN] Email is reported as not configured.
        Assert.IsFalse(PADemoGuide.IsEmailConfiguredForDemoEmail(PASetupUpdateParameters), 'Email should not be configured when monitoring is disabled');
    end;

    [Test]
    procedure IsEmailConfiguredForDemoEmailReturnsFalseWhenNoAccount()
    var
        PASetupUpdateParameters: Codeunit "PA Setup Update Parameters";
        PADemoGuide: Codeunit "PA Demo Guide";
        NullGuid: Guid;
    begin
        // [SCENARIO] Email is not configured for the demo email when no mailbox is selected.
        // [GIVEN] A setup proposal with monitoring on but no mailbox.
        PATestFixtures.LoadConfiguration(PASetupUpdateParameters, false);
        PATestFixtures.SetEmailMonitoring(PASetupUpdateParameters, true, NullGuid, "PA Email Review Policy"::Always);

        // [WHEN] The demo guide checks the email configuration.
        // [THEN] Email is reported as not configured.
        Assert.IsFalse(PADemoGuide.IsEmailConfiguredForDemoEmail(PASetupUpdateParameters), 'Email should not be configured when no mailbox is set');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure DraftReviewOnlyInVersion1()
    var
        Setup: Codeunit "PA Setup";
    begin
        // [SCENARIO] Only version 1 has drafts to review, so only version 1 shows the Ready for review cue.
        // [GIVEN] Version 1 is active.
        PATestFixtures.PrepareEvaluationVersion(1);

        // [THEN] Draft review is supported.
        Assert.IsTrue(Setup.SupportsDraftReview(), 'Version 1 reviews drafts');
#if not CLEAN30

        // [WHEN] Version 2 is active.
        PATestFixtures.PrepareEvaluationVersion(2);

        // [THEN] Draft review is not supported.
        Assert.IsFalse(Setup.SupportsDraftReview(), 'Version 2 has no drafts to review');
#endif
    end;

    local procedure VerifyDuplicateInbox(FirstFolder: Text[2048]; SecondFolder: Text[2048])
    var
        Source: Record "PA Source Setup";
        Other: Record "PA Source Setup";
        Location: Record "PA Outlook Setup";
        Second: Record "PA Outlook Setup";
        AccountId: Guid;
    begin
        // [GIVEN] A disabled source already owns Inbox.
        AccountId := RegisterMailbox();
        CreateLocation(Source, Location, AccountId, FirstFolder);

        // [WHEN] A second source saves the same folder.
        asserterror CreateLocation(Other, Second, AccountId, SecondFolder);

        // [THEN] The error names the first source.
        Assert.ExpectedError(Source.Name);
        Assert.ExpectedErrorCode('Dialog');
    end;

    local procedure CreateLocation(var Source: Record "PA Source Setup"; var Location: Record "PA Outlook Setup"; AccountId: Guid; FolderId: Text[2048])
    var
        Setup: Codeunit "PA Setup";
    begin
        Setup.LoadOrCreateSetup();
        Source.Id := CreateGuid();
        Source.Name := CopyStr(Format(Source.Id), 1, MaxStrLen(Source.Name));
        Source.Insert(true);
        Location.Init();
        Location."Source Id" := Source.Id;
        Location."Email Account Id" := AccountId;
        Location."Email Connector" := "Email Connector"::"Microsoft 365";
        Location."Folder Id" := FolderId;
        Location."Folder Name" := 'Posteingang';
        Location."Inbox Folder Id" := 'folder-ID';
        Location.Insert(true);
    end;

    local procedure VerifyDeleteBlocked(Source: Record "PA Source Setup"; Reason: Text)
    begin
        asserterror Source.Delete(true);
        Assert.ExpectedError(Reason);
        Assert.ExpectedErrorCode('Dialog');
    end;

    local procedure RegisterMailbox(): Guid
    var
        EmailOutlookAccount: Record "Email - Outlook Account";
    begin
        EmailOutlookAccount.Id := CreateGuid();
        EmailOutlookAccount.Name := 'Payables';
        EmailOutlookAccount."Email Address" := LowerCase(DelChr(Format(EmailOutlookAccount.Id), '=', '{}-')) + '@contoso.com';
        EmailOutlookAccount."Outlook API Email Connector" := "Email Connector"::"Microsoft 365";
        EmailOutlookAccount.Insert();
        exit(EmailOutlookAccount.Id);
    end;
}
