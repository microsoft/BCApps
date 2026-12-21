// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace System.TestTools.AITestToolkit;

codeunit 149033 "AIT Analysis Contract"
{
    Access = Internal;

    procedure NormalizeConfiguration(Configuration: JsonObject): JsonObject
    var
        Normalized: JsonObject;
        Include: JsonObject;
        NormalizedInclude: JsonObject;
        Value: JsonToken;
        Name: Text;
    begin
        CheckKeys(Configuration, 'instructions,compare_expected_actual,include', 'ai_analysis');
        if Configuration.Get('instructions', Value) then
            Normalized.Add('instructions', RequireText(Value, 'ai_analysis.instructions', true))
        else
            Normalized.Add('instructions', '');
        Normalized.Add('compare_expected_actual', GetFlag(Configuration, 'compare_expected_actual', 'ai_analysis'));
        if Configuration.Get('include', Value) then begin
            RequireObject(Value, 'ai_analysis.include');
            Include := Value.AsObject();
        end;
        CheckKeys(Include, 'expected_data,actual_data,steps,agent_instructions,task_text', 'ai_analysis.include');
        foreach Name in GetCategories() do
            NormalizedInclude.Add(Name, GetFlag(Include, Name, 'ai_analysis.include'));
        Normalized.Add('include', NormalizedInclude);
        exit(Normalized);
    end;

    procedure Includes(Configuration: JsonObject; Category: Text): Boolean
    begin
        exit(Configuration.GetObject('include').GetBoolean(Category));
    end;

    procedure GetAuthoredEvidence(Input: JsonObject; Configuration: JsonObject) Evidence: JsonObject
    var
        Value: JsonToken;
        GroundTruth: JsonObject;
        TaskText: JsonObject;
        Name: Text;
        Names: List of [Text];
    begin
        if Includes(Configuration, 'expected_data') then
            if Input.Get('expected_data', Value) then
                AddExpectedData(Input, Value, Evidence)
            else
                if Input.Get('ground_truth', Value) then begin
                    GroundTruth.Add('ground_truth', Value);
                    Evidence.Add('expected_data', GroundTruth);
                end;
        if Includes(Configuration, 'task_text') then begin
            Names.Add('query');
            Names.Add('question');
            Names.Add('context');
            foreach Name in Names do
                if Input.Get(Name, Value) then
                    TaskText.Add(Name, Value);
            if TaskText.Keys().Count() > 0 then
                Evidence.Add('task_text', TaskText);
        end;
    end;

    procedure AddExpectedData(Input: JsonObject; Value: JsonToken; var Evidence: JsonObject)
    var
        GroundTruth: JsonToken;
        Combined: JsonObject;
    begin
        if Input.Contains('expected_data') and Input.Get('ground_truth', GroundTruth) then begin
            Combined.Add('expected_data', Value);
            Combined.Add('ground_truth', GroundTruth);
            Value := Combined.AsToken();
        end;
        if Evidence.Contains('expected_data') then
            Evidence.Remove('expected_data');
        Evidence.Add('expected_data', Value);
    end;

    procedure BuildRequest(Configuration: JsonObject; Evidence: JsonObject) Request: JsonObject
    var
        Value: JsonToken;
        Projected: JsonToken;
        Omissions: JsonArray;
        Categories: List of [Text];
        Category: Text;
    begin
        Configuration := NormalizeConfiguration(Configuration);
        Request.Add('configuration', Configuration);
        Request.Add('scope', 'observed_turn_steps');
        Categories := GetCategories();
        foreach Category in Categories do
            if Includes(Configuration, Category) then begin
                if Evidence.Get(Category, Value) then begin
                    if Project(Value, Category, Configuration, Projected, Omissions) then
                        Request.Add(Category, Projected);
                end else
                    Omissions.Add(Category + ': not captured');
            end else
                Omissions.Add(Category + ': excluded by configuration');
        if Evidence.Get('limitations', Value) then
            Request.Add('capture_limitations', Value);
        if Evidence.Get('execution_error', Value) then
            if not HasExclusions(Configuration) then
                Request.Add('execution_error', Value)
            else
                Omissions.Add('execution_error: opaque diagnostic omitted to honor exclusions');
        Request.Add('omissions', Omissions);
        exit(Request);
    end;

    local procedure Project(Value: JsonToken; Name: Text; Configuration: JsonObject; var Projected: JsonToken; var Omissions: JsonArray): Boolean
    var
        Object: JsonObject;
        OutputObject: JsonObject;
        OutputArray: JsonArray;
        Child: JsonToken;
        OutputChild: JsonToken;
        Decoded: JsonToken;
        Key: Text;
        Serialized: Text;
    begin
        if IsExcludedKey(Name, Configuration) then begin
            Omissions.Add(Name + ': embedded excluded category');
            exit(false);
        end;
        if Value.IsObject() then begin
            Object := Value.AsObject();
            if Object.Contains('content') and Object.Get('role', Child) then
                if Child.IsValue() then begin
                    Child.WriteTo(Serialized);
                    if Serialized.StartsWith('"') then begin
                        if not Includes(Configuration, 'task_text') then
                            if Child.AsValue().AsText() = 'user' then begin
                                Omissions.Add('user message: task text excluded');
                                exit(false);
                            end;
                        if not Includes(Configuration, 'agent_instructions') then
                            if Child.AsValue().AsText() in ['system', 'developer'] then begin
                                Omissions.Add('instruction message: agent instructions excluded');
                                exit(false);
                            end;
                    end;
                end;
            foreach Key in Object.Keys() do begin
                Object.Get(Key, Child);
                if Project(Child, Key, Configuration, OutputChild, Omissions) then
                    OutputObject.Add(Key, OutputChild);
            end;
            if (Object.Keys().Count() > 0) and (OutputObject.Keys().Count() = 0) then
                exit(false);
            Projected := OutputObject.AsToken();
            exit(true);
        end;
        if Value.IsArray() then begin
            foreach Child in Value.AsArray() do
                if Project(Child, Name, Configuration, OutputChild, Omissions) then
                    OutputArray.Add(OutputChild);
            Projected := OutputArray.AsToken();
            exit(true);
        end;

        Value.WriteTo(Serialized);
        if Serialized.StartsWith('"') then begin
            if Name in ['answer', 'response', 'details', 'context'] then
                if Decoded.ReadFrom(Value.AsValue().AsText()) then
                    if Decoded.IsObject() or Decoded.IsArray() then
                        exit(Project(Decoded, Name, Configuration, Projected, Omissions));
            if HasExclusions(Configuration) and
               (Name in ['answer', 'response', 'details', 'context', 'content', 'reason', 'description', 'memorizedData', 'serializedPage'])
            then begin
                Omissions.Add(Name + ': opaque text omitted to honor exclusions');
                exit(false);
            end;
        end;
        Projected := Value.Clone();
        exit(true);
    end;

    local procedure HasExclusions(Configuration: JsonObject): Boolean
    var
        Include: JsonObject;
        Name: Text;
    begin
        Include := Configuration.GetObject('include');
        foreach Name in Include.Keys() do
            if not Include.GetBoolean(Name) then
                exit(true);
    end;

    local procedure GetCategories(): List of [Text]
    var
        Names: Text;
    begin
        Names := 'expected_data,actual_data,steps,agent_instructions,task_text';
        exit(Names.Split(','));
    end;

    local procedure IsExcludedKey(Name: Text; Configuration: JsonObject): Boolean
    begin
        case Name of
            'expected_data', 'ground_truth', 'expectedData', 'groundTruth':
                exit(not Includes(Configuration, 'expected_data'));
            'actual_data', 'actualData', 'answer', 'response':
                exit(not Includes(Configuration, 'actual_data'));
            'steps', 'taskSteps', 'logEntries', 'memoryEntries', 'relatedLogEntries':
                exit(not Includes(Configuration, 'steps'));
            'agent_instructions', 'agentInstructions':
                exit(not Includes(Configuration, 'agent_instructions'));
            'instruction', 'instructions', 'prompt':
                exit(not Includes(Configuration, 'agent_instructions') or not Includes(Configuration, 'task_text'));
            'task_text', 'taskText', 'query', 'question', 'messages', 'inputMessages', 'outputMessages', 'earlierMessages', 'taskContext':
                exit(not Includes(Configuration, 'task_text'));
        end;
    end;

    procedure ValidateResult(Response: JsonObject; Request: JsonObject): Enum "AIT Analysis Result"
    var
        Configuration: JsonObject;
        Check: JsonObject;
        CheckToken: JsonToken;
        Value: JsonToken;
        Checks: JsonArray;
        Overall: Enum "AIT Analysis Result";
        CheckResult: Enum "AIT Analysis Result";
        ComparisonCount: Integer;
        Name: Text;
    begin
        CheckKeys(Response, 'result,reason,checks', 'result');
        RequireText(GetRequired(Response, 'reason', 'result'), 'result.reason', false);
        Value := GetRequired(Response, 'checks', 'result');
        if not Value.IsArray() then
            Error(InvalidTypeErr, 'result.checks', 'array');
        Checks := Value.AsArray();
        if Checks.Count() = 0 then
            Error(EmptyChecksErr);

        Configuration := Request.GetObject('configuration');
        Overall := Overall::Pass;
        foreach CheckToken in Checks do begin
            RequireObject(CheckToken, 'result.checks[]');
            Check := CheckToken.AsObject();
            CheckKeys(Check, 'name,result,reason,evidence,recommendation', 'result.checks[]');
            Name := RequireText(GetRequired(Check, 'name', 'check'), 'check.name', false);
            RequireText(GetRequired(Check, 'reason', 'check'), 'check.reason', false);
            CheckResult := ParseResult(GetRequired(Check, 'result', 'check'));
            if Name = 'expected_actual' then begin
                ComparisonCount += 1;
                if (not Request.Contains('expected_data') or not Request.Contains('actual_data')) and
                   (CheckResult <> CheckResult::Inconclusive)
                then
                    Error(MissingComparisonErr);
            end;
            if CheckResult = CheckResult::Fail then
                Overall := Overall::Fail
            else
                if (CheckResult = CheckResult::Inconclusive) and (Overall <> Overall::Fail) then
                    Overall := Overall::Inconclusive;
            ValidateEvidence(GetRequired(Check, 'evidence', 'check'), Request, CheckResult);
            Value := GetRequired(Check, 'recommendation', 'check');
            if not Value.IsValue() then
                Error(InvalidTypeErr, 'check.recommendation', 'string or null');
            if not Value.AsValue().IsNull() then
                RequireText(Value, 'check.recommendation', false);
        end;

        if Configuration.GetBoolean('compare_expected_actual') then begin
            if ComparisonCount <> 1 then
                Error(ComparisonCountErr);
        end else
            if ComparisonCount <> 0 then
                Error(DisabledComparisonErr);
        if ParseResult(GetRequired(Response, 'result', 'result')) <> Overall then
            Error(InconsistentResultErr);
        exit(Overall);
    end;

    procedure ParseResult(Value: JsonToken): Enum "AIT Analysis Result"
    begin
        case RequireText(Value, 'result', false) of
            'pass':
                exit("AIT Analysis Result"::Pass);
            'fail':
                exit("AIT Analysis Result"::Fail);
            'inconclusive':
                exit("AIT Analysis Result"::Inconclusive);
        end;
        Error(InvalidResultErr);
    end;

    procedure GetRequired(Parent: JsonObject; Name: Text; Path: Text) Value: JsonToken
    begin
        if not Parent.Get(Name, Value) then
            Error(MissingPropertyErr, Path + '.' + Name);
    end;

    procedure RequireText(Value: JsonToken; Path: Text; AllowEmpty: Boolean): Text
    var
        Serialized: Text;
        TextValue: Text;
    begin
        Value.WriteTo(Serialized);
        if not Value.IsValue() or not Serialized.StartsWith('"') then
            Error(InvalidTypeErr, Path, 'string');
        TextValue := Value.AsValue().AsText();
        if (not AllowEmpty) and (TextValue.Trim() = '') then
            Error(EmptyTextErr, Path);
        exit(TextValue);
    end;

    procedure RequireObject(Value: JsonToken; Path: Text)
    begin
        if not Value.IsObject() then
            Error(InvalidTypeErr, Path, 'object');
    end;

    local procedure CheckKeys(Object: JsonObject; Allowed: Text; Path: Text)
    var
        Keys: List of [Text];
        Name: Text;
    begin
        Keys := Allowed.Split(',');
        foreach Name in Object.Keys() do
            if not Keys.Contains(Name) then
                Error(UnknownPropertyErr, Path + '.' + Name);
    end;

    local procedure GetFlag(Object: JsonObject; Name: Text; Path: Text): Boolean
    var
        Value: JsonToken;
        Serialized: Text;
    begin
        if not Object.Get(Name, Value) then
            exit(true);
        Value.WriteTo(Serialized);
        // ReadFromYaml preserves scalar flags as strings.
        case Serialized of
            'true', '"true"':
                exit(true);
            'false', '"false"':
                exit(false);
        end;
        Error(InvalidTypeErr, Path + '.' + Name, 'boolean');
    end;

    local procedure ValidateEvidence(Value: JsonToken; Request: JsonObject; Result: Enum "AIT Analysis Result")
    var
        References: JsonArray;
        Reference: JsonObject;
        ReferenceToken: JsonToken;
        SourceToken: JsonToken;
        SelectedToken: JsonToken;
        Source: Text;
        Path: Text;
    begin
        if not Value.IsArray() then
            Error(InvalidTypeErr, 'check.evidence', 'array');
        References := Value.AsArray();
        if (References.Count() = 0) and (Result <> Result::Inconclusive) then
            Error(MissingEvidenceErr);
        foreach ReferenceToken in References do begin
            RequireObject(ReferenceToken, 'check.evidence[]');
            Reference := ReferenceToken.AsObject();
            Source := RequireText(GetRequired(Reference, 'source', 'evidence'), 'evidence.source', false);
            if Source = 'task_steps' then begin
                CheckKeys(Reference, 'source,task_id,step_id', 'evidence');
                ValidateStepReference(Reference, Request);
            end else begin
                CheckKeys(Reference, 'source,path', 'evidence');
                if not (Source in ['expected_data', 'actual_data', 'task_text', 'agent_instructions', 'execution_error']) then
                    Error(InvalidEvidenceErr);
                if not Request.Get(Source, SourceToken) then
                    Error(InvalidEvidenceErr);
                Path := RequireText(GetRequired(Reference, 'path', 'evidence'), 'evidence.path', false);
                if not Path.StartsWith('$') or Path.Contains('..') or Path.Contains('*') or
                   Path.Contains('?') or Path.Contains('(') or Path.Contains(')')
                then
                    Error(InvalidEvidenceErr);
                if not SourceToken.SelectToken(Path, SelectedToken) then
                    Error(InvalidEvidenceErr);
            end;
        end;
    end;

    local procedure ValidateStepReference(Reference: JsonObject; Request: JsonObject)
    var
        TasksToken: JsonToken;
        TaskToken: JsonToken;
        StepToken: JsonToken;
        Task: JsonObject;
        Step: JsonObject;
        TaskID: Text;
        StepID: Integer;
        Serialized: Text;
    begin
        TaskID := RequireText(GetRequired(Reference, 'task_id', 'evidence'), 'evidence.task_id', false);
        StepToken := GetRequired(Reference, 'step_id', 'evidence');
        StepToken.WriteTo(Serialized);
        if not StepToken.IsValue() or Serialized.StartsWith('"') then
            Error(InvalidEvidenceErr);
        if not Evaluate(StepID, Serialized, 9) or (StepID <= 0) then
            Error(InvalidEvidenceErr);
        if Request.Get('steps', TasksToken) then
            foreach TaskToken in TasksToken.AsArray() do begin
                Task := TaskToken.AsObject();
                if Task.GetText('task_id') = TaskID then
                    foreach StepToken in Task.GetArray('logEntries') do begin
                        Step := StepToken.AsObject();
                        if Step.GetInteger('id') = StepID then
                            exit;
                    end;
            end;
        Error(InvalidEvidenceErr);
    end;

    var
        InvalidTypeErr: Label '%1 must be a %2.', Comment = '%1 = JSON path, %2 = required type';
        MissingPropertyErr: Label 'Required analysis property %1 is missing.', Comment = '%1 = JSON path';
        UnknownPropertyErr: Label 'Unknown analysis property %1.', Comment = '%1 = JSON path';
        EmptyTextErr: Label 'Analysis property %1 cannot be empty.', Comment = '%1 = JSON path';
        EmptyChecksErr: Label 'Analysis must contain at least one check.';
        InvalidResultErr: Label 'Analysis result must be pass, fail, or inconclusive.';
        InconsistentResultErr: Label 'The overall analysis result disagrees with its checks.';
        MissingComparisonErr: Label 'A comparison without expected or actual data must be inconclusive.';
        ComparisonCountErr: Label 'Analysis must contain exactly one expected_actual check.';
        DisabledComparisonErr: Label 'Analysis returned an expected_actual check although comparison was disabled.';
        MissingEvidenceErr: Label 'A passing or failing check must cite supplied evidence.';
        InvalidEvidenceErr: Label 'Analysis cites evidence that is not present in the supplied turn.';
}
