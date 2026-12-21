// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace System.TestTools.AITestToolkit.Tests;

using System.TestLibraries.Utilities;
using System.TestTools.AITestToolkit;

codeunit 149060 "AIT Analysis Contract Tests"
{
    Subtype = Test;
    TestPermissions = Disabled;

    [Test]
    procedure DefaultsIncludeDataAndYamlFlagsCanExclude()
    var
        Configuration: JsonObject;
        Normalized: JsonObject;
    begin
        Normalized := Contract.NormalizeConfiguration(Configuration);
        Assert.IsTrue(Normalized.GetBoolean('compare_expected_actual'), 'Comparison defaults to enabled.');
        Assert.IsTrue(Normalized.GetObject('include').GetBoolean('steps'), 'Steps default to included.');
        Configuration.ReadFrom('{"compare_expected_actual":"false","include":{"expected_data":"false"}}');
        Normalized := Contract.NormalizeConfiguration(Configuration);
        Assert.IsFalse(Normalized.GetBoolean('compare_expected_actual'), 'YAML false must not become true.');
        Assert.IsFalse(Normalized.GetObject('include').GetBoolean('expected_data'), 'Honor exclusions.');
        Assert.IsTrue(Normalized.GetObject('include').GetBoolean('actual_data'), 'Other categories remain included.');
    end;

    [Test]
    procedure InvalidConfigurationIsNotSilentlyDefaulted()
    var
        Configuration: JsonObject;
    begin
        Configuration.ReadFrom('{"compare_expected_actaul":true}');
        asserterror Contract.NormalizeConfiguration(Configuration);
        Assert.ExpectedError('ai_analysis.compare_expected_actaul');
        Configuration.ReadFrom('{"include":{"steps":1}}');
        asserterror Contract.NormalizeConfiguration(Configuration);
        Assert.ExpectedError('ai_analysis.include.steps');
    end;

    [Test]
    procedure ExclusionsRemoveEmbeddedCopies()
    var
        Configuration: JsonObject;
        Evidence: JsonObject;
        Actual: JsonObject;
        Request: JsonObject;
        Serialized: Text;
    begin
        Configuration.ReadFrom('{"include":{"expected_data":false,"task_text":false,"agent_instructions":false,"steps":false}}');
        Evidence.Add('expected_data', 'PRIVATE-EXPECTED');
        Actual.Add('answer', '{"response":{"count":47},"ground_truth":"PRIVATE-EXPECTED","query":"PRIVATE-TASK","agentInstructions":"PRIVATE-INSTRUCTIONS","earlierMessages":[{"text":"PRIVATE-HISTORY"}],"relatedLogEntries":[{"pageCaption":"PRIVATE-STEPS"}],"logEntries":[{"id":7}]}');
        Evidence.Add('actual_data', Actual);
        Request := Contract.BuildRequest(Configuration, Evidence);
        Request.WriteTo(Serialized);
        Assert.IsFalse(Serialized.Contains('PRIVATE-'), 'Excluded evidence must not survive inside encoded output.');
        Assert.IsFalse(Request.Contains('expected_data'), 'Excluded expected data is absent, not null.');
        Assert.IsTrue(Serialized.Contains('"count":47'), 'Preserve the included structured actual result.');
    end;

    [Test]
    procedure OverallVerdictMustAgreeWithChecks()
    var
        Request: JsonObject;
        Response: JsonObject;
    begin
        Request := ComparisonRequest();
        Response := FailingComparison();
        Assert.AreEqual("AIT Analysis Result"::Fail, Contract.ValidateResult(Response, Request), 'Validate a failing comparison.');
        Response.Replace('result', 'pass');
        asserterror Contract.ValidateResult(Response, Request);
        Assert.ExpectedError('disagrees');
    end;

    [Test]
    procedure MissingEvidenceIsInconclusiveNotPass()
    var
        Request: JsonObject;
        Response: JsonObject;
    begin
        Request := ComparisonRequest();
        Request.Remove('actual_data');
        Response.ReadFrom('{"result":"inconclusive","reason":"Actual output was not captured.","checks":[{"name":"expected_actual","result":"inconclusive","reason":"Actual output was not captured.","evidence":[],"recommendation":null}]}');
        Assert.AreEqual("AIT Analysis Result"::Inconclusive, Contract.ValidateResult(Response, Request), 'Missing evidence remains distinct.');
        Response := FailingComparison();
        asserterror Contract.ValidateResult(Response, Request);
        Assert.ExpectedError('must be inconclusive');
    end;

    [Test]
    procedure InventedDataPathsAndDisabledComparisonsAreRejected()
    var
        Request: JsonObject;
        Response: JsonObject;
        Configuration: JsonObject;
    begin
        Request := ComparisonRequest();
        Response.ReadFrom('{"result":"fail","reason":"Mismatch.","checks":[{"name":"expected_actual","result":"fail","reason":"Mismatch.","evidence":[{"source":"actual_data","path":"$.invented"}],"recommendation":null}]}');
        asserterror Contract.ValidateResult(Response, Request);
        Assert.ExpectedError('not present');
        Response.ReadFrom('{"result":"fail","reason":"Mismatch.","checks":[{"name":"expected_actual","result":"fail","reason":"Mismatch.","evidence":[{"source":"actual_data","path":"$..count"}],"recommendation":null}]}');
        asserterror Contract.ValidateResult(Response, Request);
        Assert.ExpectedError('not present');
        Configuration := Request.GetObject('configuration');
        Configuration.Replace('compare_expected_actual', false);
        Request.Replace('configuration', Configuration);
        Response := FailingComparison();
        asserterror Contract.ValidateResult(Response, Request);
        Assert.ExpectedError('comparison was disabled');
    end;

    [Test]
    procedure ResponseMustContainChecksAndOnlyContractFields()
    var
        Request: JsonObject;
        Response: JsonObject;
    begin
        Request := ComparisonRequest();
        Response.ReadFrom('{"result":"pass","reason":"Done.","checks":[]}');
        asserterror Contract.ValidateResult(Response, Request);
        Assert.ExpectedError('at least one check');
        Response := FailingComparison();
        Response.Add('status', 'completed');
        asserterror Contract.ValidateResult(Response, Request);
        Assert.ExpectedError('result.status');
    end;

    [Test]
    procedure SeveralWritesStayInTheirTurnAndResolvedValuesAreFrozen()
    var
        Context: Codeunit "AIT Analysis Context";
        Input: JsonToken;
        Resolved: JsonToken;
        Authored: JsonToken;
        Configuration: JsonObject;
        Evidence: JsonObject;
        FirstEvidence: JsonObject;
    begin
        Input.ReadFrom('{"turns":[{"expected_data":"authored-first","ai_analysis":{}},{"expected_data":"second","ai_analysis":{}}]}');
        Context.Initialize(Input);
        Context.CaptureOutput('{"part":1}');
        Context.CaptureOutput('{"part":2}');
        Resolved.ReadFrom('"historically-resolved"');
        Authored.ReadFrom('"later-authored-copy"');
        Context.CaptureExpected(Resolved, true);
        Context.CaptureExpected(Authored, false);
        Context.GetSnapshot(Configuration, FirstEvidence);
        Context.StartTurn(2);
        Clear(Evidence);
        Clear(Configuration);
        Context.GetSnapshot(Configuration, Evidence);
        Clear(Input);
        Context.Initialize(Input);
        Assert.AreEqual(2, FirstEvidence.GetArray('actual_data').Count(), 'Do not equate array offsets with turns.');
        Assert.AreEqual('historically-resolved', FirstEvidence.GetText('expected_data'), 'Do not overwrite resolved evidence.');
        Assert.IsFalse(Evidence.Contains('actual_data'), 'Prior turn output must not leak.');
        Assert.AreEqual('second', Evidence.GetText('expected_data'), 'Use the selected turn.');
    end;

    [Test]
    procedure HistoricalMultiTurnDoesNotGuessOutputOffsets()
    var
        LogEntry: Record "AIT Log Entry" temporary;
        Management: Codeunit "AIT Turn Analysis Mgt.";
        Configuration: JsonObject;
        Evidence: JsonObject;
        ExecutionID: Guid;
    begin
        LogEntry."Entry No." := -1;
        LogEntry.Insert();
        LogEntry.SetInputBlob('{"turns":[{"expected_data":1,"query":"prior"},{"expected_data":2,"query":"current"}]}');
        LogEntry.SetOutputBlob('{"turns":[{"answer":"first write"},{"answer":"second write in first turn"},{"answer":"later"}]}');
        LogEntry.Modify();
        Management.PrepareLogAnalysis(LogEntry, 2, Configuration, Evidence, ExecutionID);
        Assert.AreEqual(2, Evidence.GetInteger('expected_data'), 'Select authored expectations from the requested turn.');
        Assert.AreEqual('current', Evidence.GetObject('task_text').GetText('query'), 'Exclude other turns.');
        Assert.IsFalse(Evidence.Contains('actual_data'), 'Output-array positions cannot establish turn identity.');
        Assert.IsFalse(Evidence.Contains('steps'), 'Do not fetch a current whole-task export as historical turn evidence.');
    end;

    [Test]
    procedure NullDataIsNotMissingAndNonMessageRolesRemainData()
    var
        Configuration: JsonObject;
        Evidence: JsonObject;
        Request: JsonObject;
        Response: JsonObject;
    begin
        Evidence.ReadFrom('{"expected_data":null,"actual_data":null}');
        Request := Contract.BuildRequest(Configuration, Evidence);
        Response.ReadFrom('{"result":"pass","reason":"Both values are null.","checks":[{"name":"expected_actual","result":"pass","reason":"Both are null.","evidence":[{"source":"actual_data","path":"$"}],"recommendation":null}]}');
        Assert.AreEqual("AIT Analysis Result"::Pass, Contract.ValidateResult(Response, Request), 'Explicit null is present evidence.');
        Configuration.ReadFrom('{"include":{"agent_instructions":false}}');
        Evidence.ReadFrom('{"actual_data":{"role":{"id":17},"content":{},"count":50}}');
        Request := Contract.BuildRequest(Configuration, Evidence);
        Assert.AreEqual(17, Request.GetObject('actual_data').GetObject('role').GetInteger('id'), 'An arbitrary business field is not a chat role.');
    end;

    [Test]
    procedure TaskSlicingExcludesPreviousAndFutureNonconsecutiveSteps()
    var
        Context: Codeunit "AIT Analysis Context";
        Exported: JsonObject;
        Snapshot: JsonObject;
        Configuration: JsonObject;
        Evidence: JsonObject;
        Request: JsonObject;
        Response: JsonObject;
        Steps: JsonArray;
        SelectedStep: JsonToken;
        SelectedMemory: JsonToken;
        Serialized: Text;
    begin
        Exported.ReadFrom('{"taskContext":{},"logEntries":[{"id":7,"memoryEntryId":1},{"id":27,"memoryEntryId":3,"relatedLogEntries":[{"id":7,"description":"PRIOR-ACTION"},{"id":105,"description":"FUTURE-ACTION"}]},{"id":105,"memoryEntryId":9}],"memoryEntries":[{"id":1},{"id":3},{"id":9}]}');
        Snapshot := Context.FilterTaskExport(Exported, 41, 7, 27);
        Snapshot.WriteTo(Serialized);
        Assert.IsFalse(Serialized.Contains('PRIOR-ACTION'), 'Related entries must respect the same turn boundary.');
        Assert.IsFalse(Serialized.Contains('FUTURE-ACTION'), 'Nested references must not leak future actions.');
        Assert.AreEqual(1, Snapshot.GetArray('logEntries').Count(), 'Select a step window, not array positions or the full task.');
        Snapshot.GetArray('logEntries').Get(0, SelectedStep);
        Assert.AreEqual(27, SelectedStep.AsObject().GetInteger('id'), 'Preserve the actual log-entry ID.');
        Assert.AreEqual(1, Snapshot.GetArray('memoryEntries').Count(), 'Do not include unrelated memory from another turn.');
        Snapshot.GetArray('memoryEntries').Get(0, SelectedMemory);
        Assert.AreEqual(3, SelectedMemory.AsObject().GetInteger('id'), 'Keep memory referenced by the selected step.');

        Steps.Add(Snapshot);
        Evidence.Add('steps', Steps);
        Configuration.Add('compare_expected_actual', false);
        Request := Contract.BuildRequest(Configuration, Evidence);
        Response.ReadFrom('{"result":"fail","reason":"Modification.","checks":[{"name":"modification","result":"fail","reason":"Modification.","evidence":[{"source":"task_steps","task_id":"41","step_id":105}],"recommendation":null}]}');
        asserterror Contract.ValidateResult(Response, Request);
        Assert.ExpectedError('not present');
    end;

    [Test]
    procedure LargeEvidenceUsesBoundedUtf8FilesWithoutLosingValues()
    var
        AnalysisFiles: Codeunit "AIT Analysis Files";
        Configuration: JsonObject;
        Evidence: JsonObject;
        Actual: JsonObject;
        Request: JsonObject;
        Document: JsonObject;
        Piece: JsonToken;
        Location: JsonToken;
        Files: Dictionary of [Text, Text];
        Reconstructed: Dictionary of [Text, Text];
        Name: Text;
        Padding: Text;
        Character: Char;
        BeforePacking: Text;
        AfterPacking: Text;
    begin
        Character := 233;
        Padding := PadStr('', 40000, Format(Character));
        Actual.Add('first', Padding + 'FIRST');
        Actual.Add('second', Padding + 'SECOND');
        Actual.Add('third', Padding + 'THIRD');
        Actual.Add('fourth', Padding + 'FOURTH');
        Evidence.Add('actual_data', Actual);
        Request := Contract.BuildRequest(Configuration, Evidence);
        Request.WriteTo(BeforePacking);
        Files := AnalysisFiles.Prepare(Request);
        Request.WriteTo(AfterPacking);
        Assert.AreEqual(BeforePacking, AfterPacking, 'Do not mutate the snapshot used to validate evidence references.');
        Assert.IsTrue(Files.Count() > 1, 'Split by UTF-8 bytes, not character count.');
        foreach Name in Files.Keys() do begin
            Assert.IsTrue(AnalysisFiles.Utf8Length(Files.Get(Name)) <= 262144, 'Respect the native per-file byte limit.');
            Document.ReadFrom(Files.Get(Name));
            if Name = 'analysis-input.json' then
                Assert.AreEqual(Files.Count() - 1, Document.GetArray('evidence_files').Count(), 'List every immutable evidence file.')
            else
                foreach Piece in Document.GetArray('pieces') do begin
                    Piece.AsObject().GetArray('location').Get(0, Location);
                    Reconstructed.Add(Location.AsValue().AsText(), Piece.AsObject().GetText('value'));
                end;
        end;
        Assert.AreEqual(Padding + 'FIRST', Reconstructed.Get('first'), 'Preserve the first complete value.');
        Assert.AreEqual(Padding + 'SECOND', Reconstructed.Get('second'), 'Preserve the second complete value.');
        Assert.AreEqual(4, Reconstructed.Count(), 'Retain every original property exactly once.');
    end;

    [Test]
    procedure OversizedScalarIsNotSilentlyTruncated()
    var
        AnalysisFiles: Codeunit "AIT Analysis Files";
        Configuration: JsonObject;
        Evidence: JsonObject;
    begin
        Evidence.Add('actual_data', PadStr('', 270000, 'x'));
        asserterror AnalysisFiles.Prepare(Contract.BuildRequest(Configuration, Evidence));
        Assert.ExpectedError('individual analysis value');
    end;

    [Test]
    procedure InclusionFlagsAcceptJsonAndYamlBooleansIndependently()
    var
        Value: JsonValue;
        Categories: Text;
        Category: Text;
    begin
        Categories := 'expected_data,actual_data,steps,agent_instructions,task_text';
        foreach Category in Categories.Split(',') do begin
            Value.SetValue(true);
            AssertInclusionFlag(Category, Value.AsToken(), true);
            Value.SetValue(false);
            AssertInclusionFlag(Category, Value.AsToken(), false);
            Value.SetValue('true');
            AssertInclusionFlag(Category, Value.AsToken(), true);
            Value.SetValue('false');
            AssertInclusionFlag(Category, Value.AsToken(), false);
        end;
    end;

    [Test]
    procedure MalformedConfigurationReportsTheOffendingPath()
    begin
        AssertInvalidConfiguration('{"instructions":null}', 'ai_analysis.instructions');
        AssertInvalidConfiguration('{"instructions":["check orders"]}', 'ai_analysis.instructions');
        AssertInvalidConfiguration('{"instructions":false}', 'ai_analysis.instructions');
        AssertInvalidConfiguration('{"include":[]}', 'ai_analysis.include');
        AssertInvalidConfiguration('{"include":null}', 'ai_analysis.include');
        AssertInvalidConfiguration('{"include":{"unknown":false}}', 'ai_analysis.include.unknown');
        AssertInvalidConfiguration('{"include":{"steps":null}}', 'ai_analysis.include.steps');
        AssertInvalidConfiguration('{"include":{"task_text":"FALSE"}}', 'ai_analysis.include.task_text');
        AssertInvalidConfiguration('{"compare_expected_actual":0}', 'ai_analysis.compare_expected_actual');
        AssertInvalidConfiguration('{"compare_expected_actual":"yes"}', 'ai_analysis.compare_expected_actual');
    end;

    [Test]
    procedure ExcludingActualDataRemovesItsEmbeddedAliases()
    var
        Configuration: JsonObject;
        Evidence: JsonObject;
        Request: JsonObject;
        Serialized: Text;
    begin
        Configuration.ReadFrom('{"include":{"actual_data":false}}');
        Evidence.ReadFrom('{"expected_data":{"count":50},"actual_data":{"count":47},"task_text":{"query":{"target":50,"actualData":"PRIVATE-ACTUAL","answer":"PRIVATE-ANSWER","response":"PRIVATE-RESPONSE","nested":{"actual_data":"PRIVATE-NESTED"}}}}');
        Request := Contract.BuildRequest(Configuration, Evidence);
        Request.WriteTo(Serialized);
        Assert.IsFalse(Request.Contains('actual_data'), 'Exclude the dedicated actual-data category.');
        Assert.IsFalse(Serialized.Contains('PRIVATE-'), 'Exclude actual-data aliases inside otherwise included evidence.');
        Assert.AreEqual(50, Request.GetObject('expected_data').GetInteger('count'), 'Keep the included expectation.');
        Assert.AreEqual(50, Request.GetObject('task_text').GetObject('query').GetInteger('target'), 'Keep unrelated structured task data.');
    end;

    [Test]
    procedure InstructionExclusionRemovesChatCommandsNotStructuredAnswers()
    var
        Configuration: JsonObject;
        Evidence: JsonObject;
        Request: JsonObject;
        Messages: JsonArray;
        Message: JsonToken;
        Serialized: Text;
    begin
        Configuration.ReadFrom('{"include":{"agent_instructions":false}}');
        Evidence.ReadFrom('{"actual_data":{"history":[{"role":"system","content":"PRIVATE-SYSTEM"},{"role":"developer","content":"PRIVATE-DEVELOPER"},{"role":"user","content":{"target":50}},{"role":"assistant","content":{"count":47}}]}}');
        Request := Contract.BuildRequest(Configuration, Evidence);
        Request.WriteTo(Serialized);
        Assert.IsFalse(Serialized.Contains('PRIVATE-'), 'System and developer messages must not bypass instruction exclusion.');
        Messages := Request.GetObject('actual_data').GetArray('history');
        Assert.AreEqual(2, Messages.Count(), 'Keep the structured user and assistant evidence.');
        Messages.Get(0, Message);
        Assert.AreEqual(50, Message.AsObject().GetObject('content').GetInteger('target'), 'Keep the user requirement.');
        Messages.Get(1, Message);
        Assert.AreEqual(47, Message.AsObject().GetObject('content').GetInteger('count'), 'Keep the actual answer.');
    end;

    [Test]
    procedure ExclusionsOmitOpaqueDiagnosticsButRetainStructuredResults()
    var
        Configuration: JsonObject;
        Evidence: JsonObject;
        Request: JsonObject;
        Serialized: Text;
    begin
        Evidence.ReadFrom('{"actual_data":{"answer":"PRIVATE-ANSWER","description":"PRIVATE-DESCRIPTION","response":{"count":47}},"execution_error":"PRIVATE-ERROR"}');
        Request := Contract.BuildRequest(Configuration, Evidence);
        Assert.AreEqual('PRIVATE-ERROR', Request.GetText('execution_error'), 'Without exclusions, retain captured diagnostics.');
        Configuration.ReadFrom('{"include":{"expected_data":false}}');
        Request := Contract.BuildRequest(Configuration, Evidence);
        Request.WriteTo(Serialized);
        Assert.IsFalse(Serialized.Contains('PRIVATE-'), 'Do not leak excluded content through opaque text.');
        Assert.IsFalse(Request.Contains('execution_error'), 'Omit an opaque diagnostic when it cannot be projected safely.');
        Assert.AreEqual(47, Request.GetObject('actual_data').GetObject('response').GetInteger('count'), 'Do not discard safely projected output.');
        Request.GetArray('omissions').WriteTo(Serialized);
        Assert.IsTrue(Serialized.Contains('execution_error'), 'Explain why captured diagnostics were omitted.');
        Assert.IsTrue(Serialized.Contains('opaque text'), 'Explain conservative omissions instead of silently dropping them.');
    end;

    [Test]
    procedure AuthoredExpectationsKeepGroundTruthLabelsAndTypes()
    var
        Configuration: JsonObject;
        Input: JsonObject;
        Evidence: JsonObject;
        Expected: JsonObject;
        Value: JsonToken;
    begin
        Configuration := Contract.NormalizeConfiguration(Configuration);
        Input.ReadFrom('{"expected_data":null,"ground_truth":[false,0,"0"]}');
        Evidence := Contract.GetAuthoredEvidence(Input, Configuration);
        Expected := Evidence.GetObject('expected_data');
        Expected.Get('expected_data', Value);
        Assert.IsTrue(Value.AsValue().IsNull(), 'An explicit null expectation is not a missing value.');
        Expected.GetArray('ground_truth').Get(0, Value);
        Assert.IsFalse(Value.AsValue().AsBoolean(), 'Keep Boolean ground truth.');
        Expected.GetArray('ground_truth').Get(1, Value);
        Assert.AreEqual(0, Value.AsValue().AsInteger(), 'Keep numeric ground truth.');
        Expected.GetArray('ground_truth').Get(2, Value);
        Assert.AreEqual('0', Contract.RequireText(Value, 'ground_truth[2]', false), 'Do not coerce a numeric string.');
        Input.Remove('expected_data');
        Evidence := Contract.GetAuthoredEvidence(Input, Configuration);
        Assert.AreEqual(3, Evidence.GetObject('expected_data').GetArray('ground_truth').Count(), 'Ground truth alone still supplies labeled expected evidence.');
    end;

    [Test]
    procedure ReservedComparisonMustAppearExactlyOnce()
    var
        Request: JsonObject;
        Response: JsonObject;
        Check: JsonObject;
        Checks: JsonArray;
    begin
        Request := ComparisonRequest();
        Response := FailingComparison();
        Check := ComparisonCheck();
        Check.Replace('name', 'another_check');
        ReplaceOnlyCheck(Response, Check);
        AssertInvalidResult(Response, Request, 'exactly one expected_actual');
        Check := ComparisonCheck();
        Checks.Add(Check);
        Checks.Add(Check.Clone());
        Response.Replace('checks', Checks);
        AssertInvalidResult(Response, Request, 'exactly one expected_actual');
    end;

    [Test]
    procedure MixedVerdictsHaveOrderIndependentPrecedence()
    begin
        AssertAggregate('pass,inconclusive,fail', 'fail', "AIT Analysis Result"::Fail);
        AssertAggregate('pass,fail,inconclusive', 'fail', "AIT Analysis Result"::Fail);
        AssertAggregate('inconclusive,pass,fail', 'fail', "AIT Analysis Result"::Fail);
        AssertAggregate('inconclusive,fail,pass', 'fail', "AIT Analysis Result"::Fail);
        AssertAggregate('fail,pass,inconclusive', 'fail', "AIT Analysis Result"::Fail);
        AssertAggregate('fail,inconclusive,pass', 'fail', "AIT Analysis Result"::Fail);
        AssertAggregate('pass,inconclusive', 'inconclusive', "AIT Analysis Result"::Inconclusive);
        AssertAggregate('inconclusive,pass', 'inconclusive', "AIT Analysis Result"::Inconclusive);
        AssertAggregate('pass,pass', 'pass', "AIT Analysis Result"::Pass);
    end;

    [Test]
    procedure MalformedJudgmentFieldsAreRejected()
    var
        Request: JsonObject;
        Response: JsonObject;
        Check: JsonObject;
        InvalidValues: JsonArray;
        Value: JsonToken;
    begin
        Request := ComparisonRequest();
        Response := FailingComparison();
        Response.Remove('reason');
        AssertInvalidResult(Response, Request, 'result.reason');
        Response := FailingComparison();
        Response.Replace('reason', '  ');
        AssertInvalidResult(Response, Request, 'cannot be empty');
        InvalidValues.ReadFrom('[null,{},true,"checks"]');
        foreach Value in InvalidValues do begin
            Response := FailingComparison();
            Response.Replace('checks', Value);
            AssertInvalidResult(Response, Request, 'result.checks');
        end;
        Response := FailingComparison();
        Check := ComparisonCheck();
        Check.Replace('result', 'skipped');
        ReplaceOnlyCheck(Response, Check);
        AssertInvalidResult(Response, Request, 'pass, fail, or inconclusive');
        Check := ComparisonCheck();
        Check.Add('score', 0);
        ReplaceOnlyCheck(Response, Check);
        AssertInvalidResult(Response, Request, 'result.checks[].score');
    end;

    [Test]
    procedure RecommendationsMustBePresentAndNullOrNonemptyText()
    var
        Request: JsonObject;
        Response: JsonObject;
        Check: JsonObject;
        InvalidValues: JsonArray;
        Value: JsonToken;
    begin
        Request := ComparisonRequest();
        Response := FailingComparison();
        Check := ComparisonCheck();
        Check.Remove('recommendation');
        ReplaceOnlyCheck(Response, Check);
        AssertInvalidResult(Response, Request, 'check.recommendation');
        InvalidValues.ReadFrom('[false,42,{},[],"","   "]');
        foreach Value in InvalidValues do begin
            Check := ComparisonCheck();
            Check.Replace('recommendation', Value);
            ReplaceOnlyCheck(Response, Check);
            AssertInvalidResult(Response, Request, 'check.recommendation');
        end;
    end;

    [Test]
    procedure PassAndFailNeedEvidenceButInconclusiveMayHaveNone()
    var
        Request: JsonObject;
        Response: JsonObject;
        Check: JsonObject;
        NoEvidence: JsonArray;
        Results: Text;
        Result: Text;
    begin
        Request := ComparisonRequest();
        Results := 'pass,fail';
        foreach Result in Results.Split(',') do begin
            Response := FailingComparison();
            Response.Replace('result', Result);
            Check := ComparisonCheck();
            Check.Replace('result', Result);
            Check.Replace('evidence', NoEvidence);
            ReplaceOnlyCheck(Response, Check);
            AssertInvalidResult(Response, Request, 'must cite supplied evidence');
        end;
        Response.Replace('result', 'inconclusive');
        Check.Replace('result', 'inconclusive');
        ReplaceOnlyCheck(Response, Check);
        Assert.AreEqual("AIT Analysis Result"::Inconclusive, Contract.ValidateResult(Response, Request), 'Insufficient evidence is a valid unscored judgment.');
    end;

    [Test]
    procedure DataReferencesAllowIndexesButNotQueriesOrMissingElements()
    var
        Configuration: JsonObject;
        Evidence: JsonObject;
        Request: JsonObject;
        Response: JsonObject;
        Reference: JsonObject;
        Paths: JsonArray;
        Path: JsonToken;
    begin
        Evidence.ReadFrom('{"expected_data":{"count":50},"actual_data":{"orders":[{"number":"SO1"},{"number":"SO2"}]}}');
        Request := Contract.BuildRequest(Configuration, Evidence);
        Reference.ReadFrom('{"source":"actual_data","path":"$.orders[1].number"}');
        Response := JudgmentWithReference('expected_actual', Reference);
        Assert.AreEqual("AIT Analysis Result"::Fail, Contract.ValidateResult(Response, Request), 'A supplied array element can be cited.');
        Paths.ReadFrom('["$.orders[*].number","$.orders[?(@.number)]","$.orders[2].number","orders[0].number"]');
        foreach Path in Paths do begin
            Reference.Replace('path', Path);
            Response := JudgmentWithReference('expected_actual', Reference);
            AssertInvalidResult(Response, Request, 'not present');
        end;
    end;

    [Test]
    procedure StepReferencesCannotBorrowAnotherTasksStep()
    var
        Request: JsonObject;
        Response: JsonObject;
        Reference: JsonObject;
    begin
        Request := TwoTaskRequest();
        Reference.ReadFrom('{"source":"task_steps","task_id":"41","step_id":27}');
        Response := JudgmentWithReference('step_check', Reference);
        Assert.AreEqual("AIT Analysis Result"::Fail, Contract.ValidateResult(Response, Request), 'Accept the actual first-task step ID.');
        Reference.Replace('task_id', '42');
        Reference.Replace('step_id', 105);
        Response := JudgmentWithReference('step_check', Reference);
        Assert.AreEqual("AIT Analysis Result"::Fail, Contract.ValidateResult(Response, Request), 'Accept the actual second-task step ID.');
        Reference.Replace('task_id', '41');
        Response := JudgmentWithReference('step_check', Reference);
        AssertInvalidResult(Response, Request, 'not present');
        Reference.Replace('task_id', '99');
        Response := JudgmentWithReference('step_check', Reference);
        AssertInvalidResult(Response, Request, 'not present');
    end;

    [Test]
    procedure StepReferencesRequireTypedCompleteIdentifiers()
    var
        Request: JsonObject;
        Response: JsonObject;
        Reference: JsonObject;
        InvalidStepIDs: JsonArray;
        Value: JsonToken;
    begin
        Request := TwoTaskRequest();
        Reference.ReadFrom('{"source":"task_steps","task_id":"41","step_id":27}');
        InvalidStepIDs.ReadFrom('["27",27.5,0,-1,null,true,{}]');
        foreach Value in InvalidStepIDs do begin
            Reference.Replace('step_id', Value);
            Response := JudgmentWithReference('step_check', Reference);
            AssertInvalidResult(Response, Request, 'not present');
        end;
        Reference.Replace('step_id', 27);
        Reference.Replace('task_id', 41);
        Response := JudgmentWithReference('step_check', Reference);
        AssertInvalidResult(Response, Request, 'evidence.task_id');
        Reference.Replace('task_id', '41');
        Reference.Remove('step_id');
        Response := JudgmentWithReference('step_check', Reference);
        AssertInvalidResult(Response, Request, 'evidence.step_id');
        Reference.Add('step_id', 27);
        Reference.Add('path', '$');
        Response := JudgmentWithReference('step_check', Reference);
        AssertInvalidResult(Response, Request, 'evidence.path');
    end;

    [Test]
    procedure ExplicitActualDataOverridesOutputAndIsFrozenUntilNextTurn()
    var
        Context: Codeunit "AIT Analysis Context";
        Input: JsonToken;
        Actual: JsonObject;
        Configuration: JsonObject;
        FirstEvidence: JsonObject;
        SecondEvidence: JsonObject;
    begin
        Input.ReadFrom('{"turns":[{"ai_analysis":{}},{"ai_analysis":{}}]}');
        Context.Initialize(Input);
        Context.CaptureOutput('{"count":1}');
        Context.CaptureOutput('{"count":2}');
        Actual.Add('count', 47);
        Context.CaptureActual(Actual.AsToken());
        Actual.Replace('count', 99);
        Context.GetSnapshot(Configuration, FirstEvidence);
        Context.StartTurn(2);
        Context.CaptureOutput('{"count":50}');
        Context.GetSnapshot(Configuration, SecondEvidence);
        Clear(Input);
        Context.Initialize(Input);
        Assert.AreEqual(47, FirstEvidence.GetObject('actual_data').GetInteger('count'), 'Use an immutable explicit result, not later caller changes or appended outputs.');
        Assert.AreEqual(50, SecondEvidence.GetObject('actual_data').GetInteger('count'), 'Reset the override before capturing the next turn.');
    end;

    [Test]
    procedure AgentInstructionsPersistAcrossTurnsButNotExecutions()
    var
        Context: Codeunit "AIT Analysis Context";
        Input: JsonToken;
        Configuration: JsonObject;
        FirstEvidence: JsonObject;
        SecondEvidence: JsonObject;
        NewExecutionEvidence: JsonObject;
    begin
        Input.ReadFrom('{"turns":[{"ai_analysis":{}},{"ai_analysis":{}}]}');
        Context.Initialize(Input);
        Context.CaptureAgentInstructions('Read-only order review.');
        Context.GetSnapshot(Configuration, FirstEvidence);
        Context.StartTurn(2);
        Context.GetSnapshot(Configuration, SecondEvidence);
        Context.Initialize(Input);
        Context.GetSnapshot(Configuration, NewExecutionEvidence);
        Clear(Input);
        Context.Initialize(Input);
        Assert.AreEqual('Read-only order review.', FirstEvidence.GetText('agent_instructions'), 'Capture the evaluated agent instructions.');
        Assert.AreEqual('Read-only order review.', SecondEvidence.GetText('agent_instructions'), 'Reuse instructions within the same execution.');
        Assert.IsFalse(NewExecutionEvidence.Contains('agent_instructions'), 'Do not attribute another execution''s instructions to this one.');
    end;

    [Test]
    procedure LateTaskRegistrationKeepsAnUnknownBoundaryWithoutExporting()
    var
        Context: Codeunit "AIT Analysis Context";
        Input: JsonToken;
        Configuration: JsonObject;
        FirstEvidence: JsonObject;
        SecondEvidence: JsonObject;
        Task: JsonToken;
    begin
        Input.ReadFrom('{"turns":[{"ai_analysis":{}},{"ai_analysis":{}}]}');
        Context.Initialize(Input);
        Context.RegisterTask(0);
        Context.RegisterTask(41);
        Context.RegisterTask(41);
        Context.GetSnapshot(Configuration, FirstEvidence);
        Context.StartTurn(2);
        Context.GetSnapshot(Configuration, SecondEvidence);
        Clear(Input);
        Context.Initialize(Input);
        Assert.AreEqual(1, FirstEvidence.GetArray('steps').Count(), 'Ignore zero and duplicate task registrations.');
        FirstEvidence.GetArray('steps').Get(0, Task);
        Assert.AreEqual('41', Task.AsObject().GetText('task_id'), 'Retain the task correlation without reading an unbounded live export.');
        Assert.IsFalse(Task.AsObject().GetBoolean('boundary_complete'), 'A late registration is not a trustworthy before-execution boundary.');
        Assert.AreEqual(0, Task.AsObject().GetArray('logEntries').Count(), 'Do not invent turn-local steps.');
        Assert.IsFalse(SecondEvidence.Contains('steps'), 'Task registration must not leak into the next turn.');
    end;

    [Test]
    procedure EmptyStepWindowDoesNotInheritTaskMemory()
    var
        Context: Codeunit "AIT Analysis Context";
        Exported: JsonObject;
        Snapshot: JsonObject;
    begin
        Exported.ReadFrom('{"taskContext":{},"logEntries":[{"id":7,"memoryEntryId":1},{"id":27,"memoryEntryId":3}],"memoryEntries":[{"id":1},{"id":3}]}');
        Snapshot := Context.FilterTaskExport(Exported, 41, 7, 7);
        Assert.IsTrue(Snapshot.GetBoolean('boundary_complete'), 'A known empty window is different from an unknown boundary.');
        Assert.AreEqual(0, Snapshot.GetArray('logEntries').Count(), 'The before-execution boundary is exclusive.');
        Assert.AreEqual(0, Snapshot.GetArray('memoryEntries').Count(), 'No selected steps means no associated memory.');
    end;

    [Test]
    procedure StepWindowPreservesSharedMemoryAndInWindowRelatedEntries()
    var
        Context: Codeunit "AIT Analysis Context";
        Exported: JsonObject;
        Snapshot: JsonObject;
        Step: JsonToken;
        Memory: JsonToken;
        Before: Text;
        After: Text;
    begin
        Exported.ReadFrom('{"taskContext":{},"logEntries":[{"id":7,"memoryEntryId":1},{"id":27,"memoryEntryId":3,"relatedLogEntries":[{"id":27},{"id":105},{"id":500}]},{"id":105,"memoryEntryId":3}],"memoryEntries":[{"id":1},{"id":3}]}');
        Exported.WriteTo(Before);
        Snapshot := Context.FilterTaskExport(Exported, 41, 7, 105);
        Exported.WriteTo(After);
        Assert.AreEqual(Before, After, 'Slicing one turn must not mutate evidence used by other turns.');
        Assert.AreEqual(2, Snapshot.GetArray('logEntries').Count(), 'Keep both selected nonconsecutive steps.');
        Snapshot.GetArray('logEntries').Get(0, Step);
        Assert.AreEqual(27, Step.AsObject().GetInteger('id'), 'Preserve export order.');
        Assert.AreEqual(2, Step.AsObject().GetArray('relatedLogEntries').Count(), 'Retain in-window related actions and remove future ones.');
        Snapshot.GetArray('logEntries').Get(1, Step);
        Assert.AreEqual(105, Step.AsObject().GetInteger('id'), 'Include the end boundary.');
        Assert.AreEqual(1, Snapshot.GetArray('memoryEntries').Count(), 'Keep shared memory once, not once per step.');
        Snapshot.GetArray('memoryEntries').Get(0, Memory);
        Assert.AreEqual(3, Memory.AsObject().GetInteger('id'), 'Do not keep unrelated task memory.');
    end;

    [Test]
    procedure MultipartArraysKeepOriginalIndexesAndScalarTypes()
    var
        AnalysisFiles: Codeunit "AIT Analysis Files";
        Configuration: JsonObject;
        Evidence: JsonObject;
        Actual: JsonObject;
        Item: JsonObject;
        Document: JsonObject;
        Items: JsonArray;
        ScalarItems: JsonArray;
        Location: JsonArray;
        Value: JsonToken;
        Piece: JsonToken;
        Expected: JsonToken;
        Files: Dictionary of [Text, Text];
        Seen: List of [Integer];
        Name: Text;
        ExpectedText: Text;
        ActualText: Text;
        Index: Integer;
    begin
        for Index := 1 to 3 do begin
            Clear(Item);
            Item.Add('number', 'SO' + Format(Index, 0, 9));
            Item.Add('padding', PadStr('', 90000, 'x'));
            Items.Add(Item);
        end;
        ScalarItems.ReadFrom('[false,null,0,"",[],{}]');
        foreach Value in ScalarItems do
            Items.Add(Value);
        Actual.Add('items', Items);
        Evidence.Add('actual_data', Actual);
        Files := AnalysisFiles.Prepare(Contract.BuildRequest(Configuration, Evidence));
        Assert.IsTrue(Files.Count() > 1, 'Exercise recursive array partitioning, not a single-file request.');
        foreach Name in Files.Keys() do
            if Name <> 'analysis-input.json' then begin
                Document.ReadFrom(Files.Get(Name));
                foreach Piece in Document.GetArray('pieces') do begin
                    Assert.AreEqual('actual_data', Piece.AsObject().GetText('source'), 'Retain the original evidence source.');
                    Location := Piece.AsObject().GetArray('location');
                    Assert.AreEqual(2, Location.Count(), 'Locations retain the object key and original array index.');
                    Location.Get(0, Value);
                    Assert.AreEqual('items', Value.AsValue().AsText(), 'Do not flatten away the containing property.');
                    Location.Get(1, Value);
                    Index := Value.AsValue().AsInteger();
                    Assert.IsFalse(Seen.Contains(Index), 'Do not duplicate an original array element.');
                    Seen.Add(Index);
                    Items.Get(Index, Expected);
                    Expected.WriteTo(ExpectedText);
                    Piece.AsObject().Get('value', Value);
                    Value.WriteTo(ActualText);
                    Assert.IsTrue(ExpectedText = ActualText, 'Preserve complete values, including null, false, zero, empty strings and containers.');
                end;
            end;
        Assert.AreEqual(Items.Count(), Seen.Count(), 'Every original element must be present in exactly one piece.');
    end;

    [Test]
    procedure AggregateEvidenceLimitRejectsOversizeAndResetsPackingState()
    var
        AnalysisFiles: Codeunit "AIT Analysis Files";
        Configuration: JsonObject;
        Evidence: JsonObject;
        Actual: JsonObject;
        Request: JsonObject;
        Files: Dictionary of [Text, Text];
        Index: Integer;
    begin
        for Index := 1 to 5 do
            Actual.Add('part' + Format(Index, 0, 9), PadStr('', 220000, 'x'));
        Evidence.Add('actual_data', Actual);
        Request := Contract.BuildRequest(Configuration, Evidence);
        asserterror AnalysisFiles.Prepare(Request);
        Assert.ExpectedError('context budget of 1 MiB');
        Evidence.ReadFrom('{"actual_data":{"count":47}}');
        Files := AnalysisFiles.Prepare(Contract.BuildRequest(Configuration, Evidence));
        Assert.AreEqual(1, Files.Count(), 'A later request must not inherit files from a failed packing attempt.');
        Request.ReadFrom(Files.Get('analysis-input.json'));
        Assert.AreEqual(47, Request.GetObject('actual_data').GetInteger('count'), 'The recovery request contains only its own evidence.');
        Assert.IsFalse(Request.Contains('evidence_files'), 'Do not retain a stale multipart manifest.');
    end;

    [Test]
    procedure OversizedInstructionsCannotBypassTheManifestLimit()
    var
        AnalysisFiles: Codeunit "AIT Analysis Files";
        Configuration: JsonObject;
        Evidence: JsonObject;
    begin
        Configuration.Add('instructions', PadStr('', 270000, 'x'));
        Evidence.ReadFrom('{"actual_data":{"count":47}}');
        asserterror AnalysisFiles.Prepare(Contract.BuildRequest(Configuration, Evidence));
        Assert.ExpectedError('configuration and omission metadata');
    end;

    local procedure AssertInclusionFlag(Category: Text; Value: JsonToken; Expected: Boolean)
    var
        Configuration: JsonObject;
        Include: JsonObject;
        Normalized: JsonObject;
        OtherCategory: Text;
    begin
        Include.Add(Category, Value);
        Configuration.Add('include', Include);
        Normalized := Contract.NormalizeConfiguration(Configuration);
        Include := Normalized.GetObject('include');
        foreach OtherCategory in Include.Keys() do
            if OtherCategory = Category then
                Assert.AreEqual(Expected, Include.GetBoolean(OtherCategory), 'Honor both native and YAML-encoded Boolean flags.')
            else
                Assert.IsTrue(Include.GetBoolean(OtherCategory), 'Changing one category must not change another category''s default.');
    end;

    local procedure AssertInvalidConfiguration(Input: Text; ExpectedError: Text)
    var
        Configuration: JsonObject;
    begin
        Configuration.ReadFrom(Input);
        asserterror Contract.NormalizeConfiguration(Configuration);
        Assert.ExpectedError(ExpectedError);
    end;

    local procedure AssertInvalidResult(Response: JsonObject; Request: JsonObject; ExpectedError: Text)
    begin
        asserterror Contract.ValidateResult(Response, Request);
        Assert.ExpectedError(ExpectedError);
    end;

    local procedure AssertAggregate(Results: Text; Overall: Text; Expected: Enum "AIT Analysis Result")
    var
        Configuration: JsonObject;
        Evidence: JsonObject;
        Request: JsonObject;
        Response: JsonObject;
        Check: JsonObject;
        Checks: JsonArray;
        Result: Text;
        Index: Integer;
    begin
        Configuration.Add('compare_expected_actual', false);
        Evidence.ReadFrom('{"expected_data":{"count":50},"actual_data":{"count":47}}');
        Request := Contract.BuildRequest(Configuration, Evidence);
        foreach Result in Results.Split(',') do begin
            Index += 1;
            Check := ComparisonCheck();
            Check.Replace('name', 'check_' + Format(Index, 0, 9));
            Check.Replace('result', Result);
            Checks.Add(Check);
        end;
        Response := FailingComparison();
        Response.Replace('result', Overall);
        Response.Replace('checks', Checks);
        Assert.AreEqual(Expected, Contract.ValidateResult(Response, Request), 'Aggregate independently of check ordering: ' + Results);
    end;

    local procedure ComparisonCheck(): JsonObject
    var
        Response: JsonObject;
        Check: JsonToken;
    begin
        Response := FailingComparison();
        Response.GetArray('checks').Get(0, Check);
        exit(Check.AsObject());
    end;

    local procedure ReplaceOnlyCheck(var Response: JsonObject; Check: JsonObject)
    var
        Checks: JsonArray;
    begin
        Checks.Add(Check);
        Response.Replace('checks', Checks);
    end;

    local procedure JudgmentWithReference(Name: Text; Reference: JsonObject) Response: JsonObject
    var
        Check: JsonObject;
        References: JsonArray;
    begin
        Response := FailingComparison();
        Check := ComparisonCheck();
        Check.Replace('name', Name);
        References.Add(Reference);
        Check.Replace('evidence', References);
        ReplaceOnlyCheck(Response, Check);
    end;

    local procedure TwoTaskRequest(): JsonObject
    var
        Configuration: JsonObject;
        Evidence: JsonObject;
    begin
        Configuration.Add('compare_expected_actual', false);
        Evidence.ReadFrom('{"steps":[{"task_id":"41","logEntries":[{"id":27}]},{"task_id":"42","logEntries":[{"id":105}]}]}');
        exit(Contract.BuildRequest(Configuration, Evidence));
    end;

    local procedure ComparisonRequest(): JsonObject
    var
        Configuration: JsonObject;
        Evidence: JsonObject;
    begin
        Evidence.ReadFrom('{"expected_data":{"count":50},"actual_data":{"count":47}}');
        exit(Contract.BuildRequest(Configuration, Evidence));
    end;

    local procedure FailingComparison() Response: JsonObject
    begin
        Response.ReadFrom('{"result":"fail","reason":"47 orders instead of 50.","checks":[{"name":"expected_actual","result":"fail","reason":"Count mismatch.","evidence":[{"source":"expected_data","path":"$.count"},{"source":"actual_data","path":"$.count"}],"recommendation":"Review the filter that omitted three orders."}]}');
    end;

    var
        Contract: Codeunit "AIT Analysis Contract";
        Assert: Codeunit "Library Assert";
}
