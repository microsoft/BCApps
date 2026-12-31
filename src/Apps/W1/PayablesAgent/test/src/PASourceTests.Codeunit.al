// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace System.Test.Agents.PayablesAgent;

using Microsoft.Agent.PayablesAgent;
using System.Agents;
using System.Text;
using System.Utilities;

codeunit 133739 "PA Source Tests"
// [FEATURE] [Payables Agent] [Sources]
{
    Subtype = Test;
    TestType = UnitTest;
    TestPermissions = Disabled;
    RequiredTestIsolation = Disabled;
    TestHttpRequestPolicy = BlockOutboundRequests;
    Access = Internal;

    var
        SourceSession: Record "PA Source Session";
        Assert: Codeunit Assert;
        Fixtures: Codeunit "PA Test Fixtures";
        BackgroundSessions: Codeunit "Background Sessions Test Lib";

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure SimultaneousFirstUploadsUseOneSource()
    var
        First: Record "Payables Agent Work Item";
        Second: Record "Payables Agent Work Item";
        Source: Record "PA Source Setup";
        FirstSessionId: Integer;
        SecondSessionId: Integer;
        SourceCount: Integer;
        BothReachedInsert: Boolean;
        FirstFound: Boolean;
        SecondFound: Boolean;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] MAN-02, MAN-04 Two first uploads reach the Manual insert before either commits.
        Initialize();

        // [GIVEN] Both workers start with no Manual source.
        SourceSession.Worker := 1;
        SourceSession.Insert();
        SourceSession.Worker := 2;
        SourceSession.Insert();
        Commit();

        // [WHEN] Each session independently saves an upload with the same name.
        SourceSession.Get(SourceSession."Run Id", 1);
        FirstSessionId := SourceSession.StartWorker();
        SourceSession.Get(SourceSession."Run Id", 2);
        SecondSessionId := SourceSession.StartWorker();
        BackgroundSessions.WaitEnd(FirstSessionId, true);
        BackgroundSessions.WaitEnd(SecondSessionId, true);
        SelectLatestVersion();
        Source.SetRange(Type, "PA Source Type"::Upload);
        SourceCount := Source.Count();
        SourceSession.Get(SourceSession."Run Id", 1);
        BothReachedInsert := SourceSession.Ready;
        FirstFound := First.GetBySystemId(SourceSession."Work Item Id");
        SourceSession.Get(SourceSession."Run Id", 2);
        BothReachedInsert := BothReachedInsert and SourceSession.Ready;
        SecondFound := Second.GetBySystemId(SourceSession."Work Item Id");
        SourceSession.RemoveRun();
        Commit();

        // [THEN] One committed Manual source owns two independently identified documents.
        Assert.IsTrue(BothReachedInsert, 'Both sessions reached the insert barrier');
        Assert.IsTrue(FirstFound and SecondFound, 'Both uploads committed');
        Assert.AreEqual(1, SourceCount, 'Exactly one Manual source');
        Assert.IsFalse(IsNullGuid(First."Source Id"), 'First source identity');
        Assert.AreEqual(First."Source Id", Second."Source Id", 'Same source identity');
        Assert.AreNotEqual(First.SystemId, Second.SystemId, 'Distinct work items');
        Assert.AreNotEqual(First."Source Item Id", Second."Source Item Id", 'Distinct upload identities');
    end;

#if not CLEAN30
    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure ManualIgnoresRolledBackReviewChange()
    var
        Source: Record "PA Source Setup";
        EditorId: Integer;
        RequiresReview: Boolean;
        SavedPolicy: Enum "PA Email Review Policy";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] MAN-03 A normal upload must not use another session's uncommitted Never policy.
        Initialize();

        // [GIVEN] Manual requires review; the second session edits that policy without committing.
        Source.Get(Source.EnsureManual());
        Source.Name := CopyStr(Format(SourceSession."Run Id"), 1, MaxStrLen(Source.Name));
        Source."Review Policy" := "PA Email Review Policy"::Always;
        Source.Modify(true);
        SourceSession."Source Id" := Source.Id;
        SourceSession.Operation := SourceSession.Operation::EditPolicy;
        SourceSession.Worker := 1;
        SourceSession.Insert();
        SourceSession.Worker := 2;
        SourceSession.Insert();
        Commit();

        // [WHEN] Admit the upload while the change is pending and roll back the test task.
        asserterror AdmitDuringEdit(EditorId, RequiresReview);
        Assert.ExpectedError('Roll back test admission');
        Assert.ExpectedErrorCode('Dialog');
        BackgroundSessions.WaitEnd(EditorId, true);
        SelectLatestVersion();
        Source.Get(SourceSession."Source Id");
        SavedPolicy := Source."Review Policy";
        SourceSession.RemoveRun();
        Commit();

        // [THEN] Both the stored policy and the actual message require review.
        Assert.AreEqual("PA Email Review Policy"::Always, SavedPolicy, 'Editor rolled back');
        Assert.IsTrue(RequiresReview, 'Admission must ignore uncommitted Never');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure ManualPreservesCallerTransaction()
    var
        Stored: Record "Payables Agent Work Item";
        Source: Record "PA Source Setup";
        Intake: Codeunit "PA Work Item Intake";
        WorkItem: Codeunit "PA Work Item";
        TempBlob: Codeunit "Temp Blob";
        Fake: Codeunit "PA Fake Source";
        Content: InStream;
        FileName: Text;
        InitialItemCount: Integer;
        InitialSourceCount: Integer;
    begin
        // [SCENARIO] MAN-05 With no active agent, only the Boolean caller keeps the received item.
        Fixtures.Reset();
        Fixtures.PrepareEvaluationVersion(2);
        Source.SetRange(Type, "PA Source Type"::Upload);
        InitialSourceCount := Source.Count();
        InitialItemCount := Stored.Count();
        FileName := Format(CreateGuid()) + '.pdf';
        Fake.CreatePdf(TempBlob, 1);
        TempBlob.CreateInStream(Content);
        Assert.IsFalse(Intake.ReceivePdf(FileName, Content, WorkItem), 'Inactive agent');
        Stored.GetBySystemId(WorkItem.GetId());
        Stored.TestField("Admission Status", "PA Work Item Admission Status"::Received);
        Stored.TestField("Agent Task ID", 0);
        Assert.AreEqual(1, Source.Count(), 'One Manual source exists before admission');
        Source.Get(WorkItem.GetSourceId());
        Source.TestField(Enabled, true);

        TempBlob.CreateInStream(Content);
        asserterror Intake.ReceivePdf(FileName, Content);
        Assert.ExpectedError('The Payables Agent is not active.');
        Assert.IsFalse(Stored.GetBySystemId(WorkItem.GetId()), 'The caller transaction rolls back the first upload');
        Assert.AreEqual(InitialItemCount, Stored.Count(), 'Neither upload survives rollback');
        Assert.AreEqual(InitialSourceCount, Source.Count(), 'Creating Manual does not commit independently');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure RepeatedManualUploadsAreIndependent()
    var
        KnownSender: Record "PA Known Sender";
        WaitingItem: Record "PA Waiting Item";
        Source: Record "PA Source Setup";
        First: Record "Payables Agent Work Item";
        Second: Record "Payables Agent Work Item";
        WorkItem: Codeunit "PA Work Item";
        Intake: Codeunit "PA Work Item Intake";
        SetupUpdate: Codeunit "PA Setup Update";
        Fake: Codeunit "PA Fake Source";
        TempBlob: Codeunit "Temp Blob";
        Content: InStream;
        FirstId: Guid;
        FirstTaskId: BigInteger;
        SenderCount: Integer;
        AlreadyActivated: Boolean;
    begin
        // [SCENARIO] MAN-01, MAN-02 Both callers receive independent tasks and PDFs for the same filename.
        Fixtures.PrepareEvaluationVersion(2);
        SetupUpdate.EnsureActivated(AlreadyActivated);
        SenderCount := KnownSender.Count();
        Fake.CreatePdf(TempBlob, 1);
        TempBlob.CreateInStream(Content);
        FirstId := Intake.ReceivePdf('invoice.pdf', Content);
        Assert.IsTrue(WorkItem.Load(FirstId), 'GUID caller can load the item immediately');
        FirstTaskId := WorkItem.GetAgentTaskId();
        Assert.IsTrue(WorkItem.HasAgentTask(), 'First task');
        Fake.CreatePdf(TempBlob, 2);
        TempBlob.CreateInStream(Content);
        Assert.IsTrue(Intake.ReceivePdf('invoice.pdf', Content, WorkItem), 'Boolean caller immediately admitted');
        Assert.AreNotEqual(FirstId, WorkItem.GetId(), 'Intentional repeat');
        Assert.AreNotEqual(FirstTaskId, WorkItem.GetAgentTaskId(), 'Separate tasks');
        Assert.AreEqual(SenderCount, KnownSender.Count(), 'No known sender added');
        Source.SetRange(Type, "PA Source Type"::Upload);
        Assert.AreEqual(1, Source.Count(), 'Both uploads use the same Manual source');
        Source.Get(WorkItem.GetSourceId());
        WaitingItem.SetRange("Source Id", Source.Id);
        Assert.IsTrue(WaitingItem.IsEmpty(), 'MAN-01 Manual never creates waiting items or receipts');
        First.GetBySystemId(FirstId);
        Second.GetBySystemId(WorkItem.GetId());
        First.TestField("Source Id", Source.Id);
        First.TestField("Source Item Id");
        Second.TestField("Source Item Id");
        Assert.AreNotEqual(First."Source Item Id", Second."Source Item Id", 'Independent upload identities');
        First.TestField("Source Type", "PA Source Type"::Upload);
        First.TestField("Source Name", Source.Name);
        First.TestField("Work Kind", "PA Work Kind"::Create);
        First.TestField("Content Type", "PA Content Type"::PDF);
        First.TestField("Review Policy at Admission", "PA Email Review Policy"::Unset);
        Assert.AreEqual(0, WorkItem.GetLinkedRecord().TableNo(), 'No mailbox original');
        Assert.IsTrue(WorkItem.HasSourceContent(), 'Stored PDF is available');
        AssertStoredPdf(WorkItem, 2);
        Source.Name := 'Renamed';
        Source.Modify(true);
        First.GetBySystemId(FirstId);
        Assert.AreNotEqual(Source.Name, First."Source Name", 'History keeps the intake name');
        WorkItem.Load(FirstId);
        AssertStoredPdf(WorkItem, 1);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure ManualReviewAndDeveloperOverrides()
    var
        Source: Record "PA Source Setup";
        Intake: Codeunit "PA Work Item Intake";
        WorkItem: Codeunit "PA Work Item";
        TempBlob: Codeunit "Temp Blob";
        Fake: Codeunit "PA Fake Source";
        Content: InStream;
    begin
        // [SCENARIO] MAN-03 Normal uploads use Manual policy. Only the developer entry point overrides it.
        Fixtures.PrepareEvaluationVersion(2);
        Source.SetRange(Type, "PA Source Type"::Upload);
        if Source.FindFirst() then begin
            Source."Review Policy" := "PA Email Review Policy"::Never;
            Source.Modify(true);
        end;
        Fake.CreatePdf(TempBlob, 1);
        TempBlob.CreateInStream(Content);
        Assert.IsTrue(Fixtures.EnsureActivatedAndReceivePdf('default.pdf', Content, WorkItem), 'Default upload');
        AssertTaskReview(WorkItem, false);
        Assert.IsTrue(Source.FindFirst(), 'The upload must create its Manual policy');
        Source.TestField("Review Policy", "PA Email Review Policy"::Never);
        TempBlob.CreateInStream(Content);
        Assert.IsTrue(Fixtures.EnsureActivatedAndAdmitPdf('force.pdf', Content, true, WorkItem), 'Require review');
        AssertTaskReview(WorkItem, true);
        Source."Review Policy" := "PA Email Review Policy"::Always;
        Source.Modify(true);
        TempBlob.CreateInStream(Content);
        Assert.IsTrue(Intake.ReceivePdf('always.pdf', Content, WorkItem), 'Normal upload with Always');
        AssertTaskReview(WorkItem, true);
        TempBlob.CreateInStream(Content);
        Assert.IsTrue(Fixtures.EnsureActivatedAndAdmitPdf('skip.pdf', Content, false, WorkItem), 'Skip review');
        AssertTaskReview(WorkItem, false);
        Fixtures.ReceiveEmail('vendor@example.com', 'invoice', WorkItem);
        Assert.IsFalse(Intake.AdmitUploadedPdf(WorkItem, false), 'Cannot override email review');
        Assert.IsFalse(WorkItem.HasAgentTask(), 'No email task created');
    end;

    local procedure AssertTaskReview(WorkItem: Codeunit "PA Work Item"; Expected: Boolean)
    var
        TaskMessage: Record "Agent Task Message";
    begin
        TaskMessage.SetRange("Task ID", WorkItem.GetAgentTaskId());
        TaskMessage.FindFirst();
        TaskMessage.TestField("Requires Review", Expected);
    end;

    local procedure AssertStoredPdf(WorkItem: Codeunit "PA Work Item"; PdfNo: Integer)
    var
        TempBlob: Codeunit "Temp Blob";
        FileName: Text;
        Content: InStream;
    begin
        Assert.IsTrue(WorkItem.GetSourcePdf(TempBlob, FileName), 'Retained upload');
        Assert.AreEqual('invoice.pdf', FileName, 'Display name');
        TempBlob.CreateInStream(Content);
        AssertPdfBytes(Content, PdfNo);
    end;
#endif

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure ManualCannotBeDisabledOrScheduled()
    var
        Source: Record "PA Source Setup";
        ManualId: Guid;
    begin
        // [SCENARIO] MAN-04 Manual is a single enabled, upload-only source.
        ManualId := Source.EnsureManual();
        Assert.AreEqual(ManualId, Source.EnsureManual(), 'One Manual identity per company');
        Source.Get(ManualId);
        Source.TestField(Enabled, true);
        Source.TestField("Retrieval Interval", "PA Retrieval Interval"::Manual);
        Source.Enabled := false;
        asserterror Source.Modify(true);
        Assert.ExpectedError('Manual');
        Source.Get(Source.EnsureManual());
        Source."Retrieval Interval" := "PA Retrieval Interval"::Hourly;
        asserterror Source.Modify(true);
        Assert.ExpectedError('Manual');
        Source.Get(Source.EnsureManual());
        Source."Review Policy" := "PA Email Review Policy"::OnlyIfUntrusted;
        asserterror Source.Modify(true);
        Assert.ExpectedError('Manual');
        Source.Get(Source.EnsureManual());
        asserterror Source.Delete(true);
        Assert.ExpectedError('Manual');
        Source.Get(Source.EnsureManual());
        Source.Id := CreateGuid();
        asserterror Source.Insert(true);
        Assert.ExpectedError('Manual');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure ManualNeedsNoOptionalCapabilities()
    var
        TempResult: Record "PA Source Result" temporary;
        Manual: Codeunit "PA Work Item Upload";
        Context: Codeunit "PA Get Documents Context";
        Fake: Codeunit "PA Fake Source";
        TempBlob: Codeunit "Temp Blob";
        LinkedRecord: RecordId;
        Provider: Interface "PA Source";
        Content: InStream;
        FileName: Text;
    begin
        // [SCENARIO] SRC-10 Manual returns the uploaded PDF without a mailbox or any optional capability.
        Provider := Manual;
        Assert.IsFalse(Provider is "PA Source Retrieval", 'Manual cannot retrieve');
        Assert.IsFalse(Provider is "PA Source Configuration", 'Manual has no additional configuration');
        Assert.IsFalse(Provider is "PA Source Receipt", 'Manual has no receipts');
        Assert.IsFalse(Provider is "PA Sender Review", 'Manual has no sender');
        Assert.IsFalse(Provider is "PA Source Stored Data", 'Manual has no separate original');

        Context.Initialize(CreateGuid(), Format(CreateGuid()), LinkedRecord);
        Fake.CreatePdf(TempBlob, 1);
        TempBlob.CreateInStream(Content);
        Context.SetUpload('upload.pdf', Content);
        Context.GetUpload(FileName, Content);
        Assert.AreEqual('upload.pdf', FileName, 'Upload name');
        AssertPdfBytes(Content, 1);
        Clear(TempBlob);

        Provider.GetDocuments(Context);
        Context.CopyResults(TempResult);
        Assert.AreEqual(1, TempResult.Count(), 'One upload');
        AssertPdf(TempResult, 1, 'upload.pdf', 1);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure ContextsOwnStreamsAndState()
    begin
        // [SCENARIO] DOC-01 Page inspection and reuse of one buffer must not change either PDF.
        CheckProviderPdfs(false);
        CheckProviderPdfs(true);
    end;

    local procedure CheckProviderPdfs(SameName: Boolean)
    var
        TempResult: Record "PA Source Result" temporary;
        Source: Record "PA Source Setup";
        Documents: Codeunit "PA Get Documents Context";
        Fake: Codeunit "PA Fake Source";
        Provider: Interface "PA Source";
    begin
        Source.Id := CreateGuid();
        Fake.AddItem('A', true);
        Fake.UseSameFileName(SameName);
        Provider := Fake;
        Documents.Initialize(Source.Id, 'A', Source.RecordId());
        Provider.GetDocuments(Documents);
        Clear(Provider);
        Clear(Fake);
        Documents.CopyResults(TempResult);
        Documents.Initialize(CreateGuid(), 'B', Source.RecordId());
        Assert.AreEqual(2, TempResult.Count(), 'Each PDF has its own result');
        AssertPdf(TempResult, 1, 'first.pdf', 1);
        if SameName then
            AssertPdf(TempResult, 2, 'first.pdf', 2)
        else
            AssertPdf(TempResult, 2, 'second.pdf', 2);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure ManualAndScheduledContextsAreIndependent()
    var
        FirstSource: Record "PA Source Setup";
        SecondSource: Record "PA Source Setup";
        TempResult: Record "PA Source Result" temporary;
        First: Codeunit "PA Find Items Context";
        Second: Codeunit "PA Find Items Context";
        FirstDocuments: Codeunit "PA Get Documents Context";
        SecondDocuments: Codeunit "PA Get Documents Context";
        FirstStart: DateTime;
        SecondStart: DateTime;
        LongId: Text[2048];
    begin
        // [SCENARIO] SRC-11 A manual run and a scheduled run own their inputs, item metadata and documents.
        FirstSource.Id := CreateGuid();
        SecondSource.Id := CreateGuid();
        FirstStart := CreateDateTime(20261201D, 090000T);
        SecondStart := CreateDateTime(20261202D, 100000T);
        LongId := PadStr('A', MaxStrLen(LongId), 'x');
        First.Initialize(FirstSource.Id, FirstStart, 17, true);
        First.AddItem(LongId, FirstSource.RecordId());
        First.SetMetadata('a@example.com', 'A', 'First', FirstStart, 2);
        First.AddItem('B', SecondSource.RecordId());
        First.SetMetadata('b@example.com', 'B', 'Second', SecondStart, 0);
        FirstDocuments.Initialize(FirstSource.Id, LongId, FirstSource.RecordId());
        FirstDocuments.Reject('First rejection');

        Second.Initialize(SecondSource.Id, SecondStart, 1, false);
        Second.CopyResults(TempResult);
        Assert.AreEqual(0, TempResult.Count(), 'Fresh context');
        Second.AddItem('C', SecondSource.RecordId());
        SecondDocuments.Initialize(SecondSource.Id, 'C', SecondSource.RecordId());
        SecondDocuments.Reject('Second rejection');

        AssertFindInputs(First, FirstSource.Id, FirstStart, 17, true);
        AssertFindInputs(Second, SecondSource.Id, SecondStart, 1, false);
        First.CopyResults(TempResult);
        Assert.AreEqual(2, TempResult.Count(), 'First run only');
        TempResult.Get(1);
        TempResult.TestField("Item Id", LongId);
        TempResult.TestField("Linked Record", FirstSource.RecordId());
        TempResult.TestField("Sender Address", 'a@example.com');
        TempResult.TestField("Sender Name", 'A');
        TempResult.TestField(Subject, 'First');
        TempResult.TestField("Received At", FirstStart);
        TempResult.TestField("Attachment Count", 2);
        TempResult.Get(2);
        TempResult.TestField(Subject, 'Second');
        Second.CopyResults(TempResult);
        Assert.AreEqual(1, TempResult.Count(), 'Second run only');
        TempResult.Get(1);
        TempResult.TestField("Item Id", 'C');
        TempResult.TestField("Sender Address", '');
        AssertDocumentContext(FirstDocuments, FirstSource, LongId, 'First rejection');
        AssertDocumentContext(SecondDocuments, SecondSource, 'C', 'Second rejection');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure InvalidResultIsAtomic()
    var
        TempResult: Record "PA Source Result" temporary;
        Documents: Codeunit "PA Get Documents Context";
        LinkedRecord: RecordId;
    begin
        // [SCENARIO] DOC-02 Nothing, or a whole rejection mixed with any file result, exposes no rows.
        Documents.Initialize(CreateGuid(), 'Previous', LinkedRecord);
        AddPdf(Documents);
        Documents.CopyResults(TempResult);
        TempResult.Get(1);

        Documents.Initialize(CreateGuid(), 'A', LinkedRecord);
        asserterror Documents.CopyResults(TempResult);
        Assert.ExpectedError('The source returned no documents or rejection');
        Assert.IsTrue(TempResult.IsEmpty(), 'No results from the previous item');
        Assert.IsFalse(TempResult.Content.HasValue(), 'No previous PDF in the record buffer');

        AddPdf(Documents);
        Documents.Reject('Whole item');
        AssertInvalidMix(Documents);
        Documents.Initialize(CreateGuid(), 'B', LinkedRecord);
        Documents.Reject('Whole item');
        Documents.RejectFile('bad.pdf', 'Damaged');
        AssertInvalidMix(Documents);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure UsablePdfCanAccompanyFileRejection()
    var
        TempResult: Record "PA Source Result" temporary;
        Documents: Codeunit "PA Get Documents Context";
        LinkedRecord: RecordId;
    begin
        // [SCENARIO] DOC-02 A file rejection is not a whole-item rejection.
        Documents.Initialize(CreateGuid(), 'A', LinkedRecord);
        Documents.RejectFile('bad.pdf', 'Damaged');
        AddPdf(Documents);
        Documents.CopyResults(TempResult);
        Assert.AreEqual(2, TempResult.Count(), 'Both results');
        TempResult.Get(1);
        TempResult.TestField("File Name", 'bad.pdf');
        TempResult.TestField("Rejection Reason", 'Damaged');
        TempResult.TestField("Whole Item Rejected", false);
        Assert.IsFalse(TempResult.Content.HasValue(), 'No PDF for a rejected file');
        AssertPdf(TempResult, 2, 'good.pdf', 1);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure ReceiptDoesNotRemoveStoredDocuments()
    var
        Source: Record "PA Source Setup";
        TempResult: Record "PA Source Result" temporary;
        Fake: Codeunit "PA Fake Source";
        FindItems: Codeunit "PA Find Items Context";
        Documents: Codeunit "PA Get Documents Context";
        Provider: Interface "PA Source";
        Receipt: Interface "PA Source Receipt";
        Retrieval: Interface "PA Source Retrieval";
    begin
        // [SCENARIO] SRC-11 Discovery is repeatable and failures affect only the selected item.
        Source.Id := CreateGuid();
        Fake.AddItem('A', true);
        Fake.AddItem('B', false);
        Provider := Fake;
        Assert.IsTrue(Provider is "PA Source Retrieval", 'Retrieval supported');
        Assert.IsTrue(Provider is "PA Source Receipt", 'Receipt supported');
        Retrieval := Provider as "PA Source Retrieval";
        Receipt := Provider as "PA Source Receipt";
        FindItems.Initialize(Source.Id, 0DT, 2, true);
        Retrieval.FindItems(FindItems);
        FindItems.CopyResults(TempResult);
        Assert.AreEqual(2, TempResult.Count(), 'Both items found');
        Fake.SetReceiptFailure('A', true);
        asserterror Receipt.MarkReceived(Source, 'A');
        Assert.ExpectedError('Receipt failed for A');
        Receipt.MarkReceived(Source, 'B');
        Receipt.MarkReceived(Source, 'B');
        FindItems.Initialize(Source.Id, 0DT, 2, false);
        Retrieval.FindItems(FindItems);
        FindItems.CopyResults(TempResult);
        Assert.AreEqual(1, TempResult.Count(), 'Only unconfirmed A returns');
        TempResult.Get(1);
        TempResult.TestField("Item Id", 'A');

        Fake.SetDocumentFailure('A', true);
        Documents.Initialize(Source.Id, 'A', Source.RecordId());
        asserterror Provider.GetDocuments(Documents);
        Assert.ExpectedError('Preparation failed for A');
        Documents.Initialize(Source.Id, 'B', Source.RecordId());
        Provider.GetDocuments(Documents);
        AssertDocumentContext(Documents, Source, 'B', 'No PDF attachment');
        Fake.SetReceiptFailure('A', false);
        Fake.SetDocumentFailure('A', false);
        Receipt.MarkReceived(Source, 'A');
        Documents.Initialize(Source.Id, 'A', Source.RecordId());
        Provider.GetDocuments(Documents);
        Documents.CopyResults(TempResult);
        Assert.AreEqual(2, TempResult.Count(), 'Both PDFs remain after confirmation');
    end;

    local procedure Initialize()
    var
        Source: Record "PA Source Setup";
    begin
        Clear(SourceSession);
        SourceSession.CheckHttpBlocked();
        Source.SetRange(Type, "PA Source Type"::Upload);
        Assert.IsTrue(Source.IsEmpty(), 'Run first-upload races in an isolated company without a configured Manual source.');
        SourceSession."Run Id" := CreateGuid();
    end;

#if not CLEAN30
    local procedure AdmitDuringEdit(var EditorId: Integer; var RequiresReview: Boolean)
    var
        TaskMessage: Record "Agent Task Message";
        Probe: Record "PA Source Setup";
        SetupUpdate: Codeunit "PA Setup Update";
        Intake: Codeunit "PA Work Item Intake";
        WorkItem: Codeunit "PA Work Item";
        Fake: Codeunit "PA Fake Source";
        TempBlob: Codeunit "Temp Blob";
        Content: InStream;
        AlreadyActivated: Boolean;
    begin
        Fixtures.PrepareEvaluationVersion(2);
        SetupUpdate.EnsureActivated(AlreadyActivated);
        Fake.CreatePdf(TempBlob, 1);
        TempBlob.CreateInStream(Content);
        Assert.IsTrue(WorkItem.CreateFromPdf('policy.pdf', Content), 'Upload saved');
        SourceSession.Get(SourceSession."Run Id", 1);
        EditorId := SourceSession.StartWorker();
        SourceSession.WaitForReady(1);
        Probe.ReadIsolation := IsolationLevel::ReadUncommitted;
        Probe.Get(SourceSession."Source Id");
        Assert.AreEqual("PA Email Review Policy"::Never, Probe."Review Policy", 'Editor is still active');
        SourceSession.Get(SourceSession."Run Id", 2);
        SourceSession.Ready := true;
        SourceSession.Modify();
        Assert.IsTrue(Intake.Admit(WorkItem), 'Upload admitted');
        TaskMessage.SetRange("Task ID", WorkItem.GetAgentTaskId());
        TaskMessage.FindFirst();
        RequiresReview := TaskMessage."Requires Review";
        Error('Roll back test admission');
    end;
#endif

    local procedure AssertFindInputs(Context: Codeunit "PA Find Items Context"; SourceId: Guid; StartDate: DateTime; Remaining: Integer; Manual: Boolean)
    begin
        Assert.AreEqual(SourceId, Context.GetSourceId(), 'Source');
        Assert.AreEqual(StartDate, Context.GetStartDate(), 'Start date');
        Assert.AreEqual(Remaining, Context.GetRemainingItemLimit(), 'Allowance');
        Assert.AreEqual(Manual, Context.IsManualRun(), 'Run type');
    end;

    local procedure AssertDocumentContext(Context: Codeunit "PA Get Documents Context"; Source: Record "PA Source Setup"; ItemId: Text[2048]; Reason: Text)
    var
        TempResult: Record "PA Source Result" temporary;
    begin
        Assert.AreEqual(Source.Id, Context.GetSourceId(), 'Source');
        Assert.AreEqual(ItemId, Context.GetItemId(), 'Item');
        Assert.AreEqual(Source.RecordId(), Context.GetLinkedRecord(), 'Original');
        Context.CopyResults(TempResult);
        Assert.AreEqual(1, TempResult.Count(), 'One rejection');
        TempResult.Get(1);
        TempResult.TestField("Whole Item Rejected", true);
        TempResult.TestField("Rejection Reason", Reason);
    end;

    local procedure AssertInvalidMix(Context: Codeunit "PA Get Documents Context")
    var
        TempResult: Record "PA Source Result" temporary;
    begin
        asserterror Context.CopyResults(TempResult);
        Assert.ExpectedError('A whole-item rejection must be the only result');
        Assert.IsTrue(TempResult.IsEmpty(), 'No partial results');
    end;

    local procedure AddPdf(Context: Codeunit "PA Get Documents Context")
    var
        Fake: Codeunit "PA Fake Source";
        TempBlob: Codeunit "Temp Blob";
        Content: InStream;
    begin
        Fake.CreatePdf(TempBlob, 1);
        TempBlob.CreateInStream(Content);
        Context.AddPdf('good.pdf', Content);
    end;

    local procedure AssertPdf(var TempResult: Record "PA Source Result" temporary; Ordinal: Integer; FileName: Text; PdfNo: Integer)
    var
        Content: InStream;
    begin
        TempResult.Get(Ordinal);
        TempResult.TestField("File Name", FileName);
        TempResult.TestField("Rejection Reason", '');
        TempResult.GetPdfStream(Content);
        AssertPdfBytes(Content, PdfNo);
    end;

    local procedure AssertPdfBytes(Content: InStream; PdfNo: Integer)
    var
        Fake: Codeunit "PA Fake Source";
        TempBlob: Codeunit "Temp Blob";
        Base64Convert: Codeunit "Base64 Convert";
        Expected: InStream;
    begin
        Fake.CreatePdf(TempBlob, PdfNo);
        TempBlob.CreateInStream(Expected);
        Assert.AreEqual(Base64Convert.ToBase64(Expected), Base64Convert.ToBase64(Content), 'All PDF bytes in order');
    end;
}
