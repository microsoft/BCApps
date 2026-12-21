// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace System.TestTools.AITestToolkit;

/// <summary>
/// Collects the scores, metrics, tags and other values an eval reports through AIT Eval Scores, and logs them with the eval's log entry.
/// AIT Test Context Impl. holds one instance per eval.
/// </summary>
codeunit 149040 "AIT Eval Scores Impl."
{
    Access = Internal;

    var
        GlobalEvaluationScores: JsonObject;
        ScoreRangeErr: Label 'The score %1 must be between 0 and 1. The value was %2.', Comment = '%1 = score name, %2 = value';
        EvalNameErr: Label 'The name of a score, metric, tag or group must not be empty.';
        ReservedGroupErr: Label 'The group %1 is set with SetScore, SetCoreScore, SetMetric or SetTag.', Comment = '%1 = group name';
        EvalValueTypeErr: Label 'The value %1 must be text, a number or a boolean.', Comment = '%1 = value name';
        ScoresTok: Label 'scores', Locked = true;
        CoreScoreTok: Label 'coreScore', Locked = true;
        MetricsTok: Label 'metrics', Locked = true;
        TagsTok: Label 'tags', Locked = true;

    procedure SetScore(Name: Text; ScoreValue: Decimal; IsCoreScore: Boolean)
    begin
        if (ScoreValue < 0) or (ScoreValue > 1) then
            Error(ScoreRangeErr, Name, ScoreValue);
        SetGroupValue(ScoresTok, Name, ScoreValue);
        if IsCoreScore then
            SetJsonValue(GlobalEvaluationScores, CoreScoreTok, Name);
    end;

    procedure SetMetric(Name: Text; MetricValue: Decimal)
    begin
        SetGroupValue(MetricsTok, Name, MetricValue);
    end;

    procedure SetTag(Name: Text; TagValue: Text)
    begin
        SetGroupValue(TagsTok, Name, TagValue);
    end;

    procedure SetValue(GroupName: Text; Name: Text; NewValue: Variant)
    begin
        if GroupName in [ScoresTok, CoreScoreTok, MetricsTok, TagsTok] then
            Error(ReservedGroupErr, GroupName);
        SetGroupValue(GroupName, Name, NewValue);
    end;

    procedure GetJson(): JsonObject
    begin
        exit(GlobalEvaluationScores.Clone().AsObject());
    end;

    /// <summary>
    /// Saves what the eval reported to its log entry, after the log entry is inserted, and starts over for the next eval.
    /// </summary>
    /// <param name="AITLogEntry">The inserted log entry of the eval.</param>
    procedure LogEvaluationScores(var AITLogEntry: Record "AIT Log Entry")
    var
        GroupName: Text;
    begin
        if GlobalEvaluationScores.Keys().Count() = 0 then
            exit;

        AITLogEntry.SetEvaluationScores(GlobalEvaluationScores);
        AITLogEntry.Modify();

        foreach GroupName in GlobalEvaluationScores.Keys() do
            GlobalEvaluationScores.Remove(GroupName);
    end;

    local procedure SetGroupValue(GroupName: Text; Name: Text; NewValue: Variant)
    var
        Group: JsonObject;
        Token: JsonToken;
    begin
        if (GroupName = '') or (Name = '') then
            Error(EvalNameErr);
        if GlobalEvaluationScores.Get(GroupName, Token) then
            if Token.IsObject() then
                Group := Token.AsObject();
        SetJsonValue(Group, Name, NewValue);
        if GlobalEvaluationScores.Contains(GroupName) then
            GlobalEvaluationScores.Replace(GroupName, Group)
        else
            GlobalEvaluationScores.Add(GroupName, Group);
    end;

    local procedure SetJsonValue(var Target: JsonObject; Name: Text; NewValue: Variant)
    var
        JsonValue: JsonValue;
        Number: Decimal;
        Flag: Boolean;
    begin
        case true of
            NewValue.IsDecimal(), NewValue.IsInteger(), NewValue.IsBigInteger():
                begin
                    Number := NewValue;
                    JsonValue.SetValue(Number);
                end;
            NewValue.IsBoolean():
                begin
                    Flag := NewValue;
                    JsonValue.SetValue(Flag);
                end;
            NewValue.IsText(), NewValue.IsCode():
                JsonValue.SetValue(Format(NewValue));
            else
                Error(EvalValueTypeErr, Name);
        end;
        if Target.Contains(Name) then
            Target.Replace(Name, JsonValue)
        else
            Target.Add(Name, JsonValue);
    end;
}
