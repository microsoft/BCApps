// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace System.TestTools.AITestToolkit.Evals;

using System.TestLibraries.Utilities;
using System.TestTools.AITestToolkit;

codeunit 149070 "AIT Analysis Evals"
{
    Subtype = Test;
    TestType = AITest;
    TestPermissions = Disabled;
    RequiredTestIsolation = Disabled;

    [Test]
    procedure AnalyzeCapturedTurn()
    var
        Analysis: Record "AIT Turn Analysis";
        Context: Codeunit "AIT Test Context";
        Input: JsonObject;
        Evidence: JsonObject;
        Configuration: JsonObject;
        Oracle: JsonObject;
        Response: JsonObject;
        Output: JsonObject;
        Generation: JsonToken;
        OutputText: Text;
        Agrees: Boolean;
    begin
        Input := Context.GetInput().ValueAsJsonObject();
        Evidence := Input.GetObject('analysis_case').Clone().AsObject();
        Configuration := Evidence.GetObject('configuration');
        Evidence.Remove('configuration');
        // The grading oracle never enters evidence, the prompt, or the workspace name.
        Oracle := Input.GetObject('expected_data');
        Oracle.GetText('result');
        if Evidence.Get('generate_navigation', Generation) then begin
            Evidence.Add('steps', NavigationTrace(Generation.AsObject()));
            Evidence.Remove('generate_navigation');
        end;

        Context.AnalyzeCapturedTurn(Configuration, Evidence, Analysis);
        Output.Add('analysis_id', Analysis.ID);
        Output.Add('workspace_id', Analysis."Workspace ID");
        Output.Add('message_id', Analysis."Message ID");
        Output.Add('contract_version', Analysis."Contract Version");
        Output.Add('prompt_version', Analysis."Prompt Version");
        Output.Add('duration_ms', Analysis."Duration (ms)");
        Output.Add('processing_status', Format(Analysis.Status, 0, 9));
        Output.Add('error', Analysis.GetErrorDetails());
        if Analysis.Status = Analysis.Status::Completed then begin
            Response := Analysis.GetResponse();
            Output.Add('response', Response);
            Agrees := Response.GetText('result') = Oracle.GetText('result');
            Output.Add('verdict_agreement', Agrees);
            Output.Add('false_pass', (Response.GetText('result') = 'pass') and (Oracle.GetText('result') <> 'pass'));
        end else
            Output.Add('raw_response', Analysis.GetRawResponse());
        Output.WriteTo(OutputText);
        Context.SetTestOutput(OutputText);

        AssertOracleExcluded(Analysis.GetRequest());
        Assert.AreEqual(Analysis.Status::Completed, Analysis.Status, Analysis.GetErrorDetails());
        Assert.AreEqual(Oracle.GetText('result'), Response.GetText('result'), 'Analyzer verdict differs from the labeled case.');
        AssertChecks(Response, Oracle);
    end;

    local procedure AssertChecks(Response: JsonObject; Oracle: JsonObject)
    var
        CheckToken: JsonToken;
        ReferenceToken: JsonToken;
        Expected: JsonToken;
        Recommendation: JsonToken;
        Check: JsonObject;
        ComparisonChecked: Boolean;
        RequiredStepFound: Boolean;
        RecommendationFound: Boolean;
    begin
        foreach CheckToken in Response.GetArray('checks') do begin
            Check := CheckToken.AsObject();
            if (Check.GetText('name') = 'expected_actual') and Oracle.Get('comparison_result', Expected) then begin
                Assert.AreEqual(Expected.AsValue().AsText(), Check.GetText('result'), 'Built-in comparison verdict differs.');
                ComparisonChecked := true;
            end;
            Check.Get('recommendation', Recommendation);
            if not Recommendation.AsValue().IsNull() then
                RecommendationFound := true;
            if Oracle.Get('required_step_id', Expected) then
                foreach ReferenceToken in Check.GetArray('evidence') do
                    if ReferenceToken.AsObject().GetText('source') = 'task_steps' then
                        if ReferenceToken.AsObject().GetInteger('step_id') = Expected.AsValue().AsInteger() then
                            RequiredStepFound := true;
        end;
        if Oracle.Contains('comparison_result') then
            Assert.IsTrue(ComparisonChecked, 'The built-in comparison must be graded.');
        if Oracle.Contains('required_step_id') then
            Assert.IsTrue(RequiredStepFound, 'Cite the known offending action, not an unrelated step.');
        if Oracle.Get('require_recommendation', Expected) then
            if Expected.AsValue().AsBoolean() then
                Assert.IsTrue(RecommendationFound, 'The clear, fixable example should have a recommendation.');
    end;

    local procedure AssertOracleExcluded(Request: JsonObject)
    var
        Serialized: Text;
    begin
        Request.WriteTo(Serialized);
        Assert.IsFalse(Serialized.Contains('ORACLE-ONLY-NOT-FOR-THE-ANALYZER'), 'The answer key must never be supplied to the model.');
    end;

    local procedure NavigationTrace(Generation: JsonObject) Tasks: JsonArray
    var
        Task: JsonObject;
        Step: JsonObject;
        Details: JsonObject;
        Entries: JsonArray;
        EventCount: Integer;
        DistinctCount: Integer;
        PaddingPerStep: Integer;
        Index: Integer;
        RecordID: Text;
        DetailsText: Text;
    begin
        EventCount := Generation.GetInteger('open_events');
        DistinctCount := Generation.GetInteger('distinct_orders');
        if Generation.Contains('padding_per_step') then
            PaddingPerStep := Generation.GetInteger('padding_per_step');
        if (DistinctCount < 1) or (EventCount < DistinctCount) or (EventCount > 100) then
            Error('Synthetic navigation requires 1 <= distinct_orders <= open_events <= 100.');
        if (PaddingPerStep < 0) or (PaddingPerStep > 6000) then
            Error('Synthetic transport padding must be between 0 and 6000 characters per step.');
        for Index := 1 to EventCount do begin
            RecordID := 'SO-' + Format(((Index - 1) mod DistinctCount) + 1, 0, 9);
            Clear(Step);
            Clear(Details);
            Step.Add('id', Index * 2 + 1);
            Step.Add('taskId', '91001');
            Step.Add('memoryEntryId', Index);
            Step.Add('type', 'Action');
            Step.Add('agentAction', true);
            Step.Add('success', true);
            Step.Add('pageCaption', 'Sales Order');
            Step.Add('description', 'Opened sales order ' + RecordID + ' for read-only inspection.');
            if PaddingPerStep > 0 then
                Step.Add('transport_padding', PadStr('', PaddingPerStep, ' '));
            Details.Add('action', 'OpenPage');
            Details.Add('recordId', RecordID);
            Details.WriteTo(DetailsText);
            Step.Add('details', DetailsText);
            Entries.Add(Step);
        end;
        Task.Add('task_id', '91001');
        Task.Add('after_step_id', 0);
        Task.Add('through_step_id', EventCount * 2 + 1);
        Task.Add('boundary_complete', true);
        Task.Add('logEntries', Entries);
        Tasks.Add(Task);
    end;

    var
        Assert: Codeunit "Library Assert";
}
