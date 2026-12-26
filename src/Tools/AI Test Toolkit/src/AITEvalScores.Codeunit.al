// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace System.TestTools.AITestToolkit;

/// <summary>
/// Lets an eval report named scores, metrics and tags. Get the current eval's instance from AIT Test Context.GetEvalScores(), or set one with AIT Test Context.SetEvalScores().
/// The values are collected during the eval and stored as JSON with the eval's log entry, so they are kept even if the eval fails afterwards. Set them before asserting.
/// </summary>
codeunit 149033 "AIT Eval Scores"
{
    Access = Public;

    var
        AITEvalScoresImpl: Codeunit "AIT Eval Scores Impl.";

    /// <summary>
    /// Sets a named quality score between 0 and 1. Setting the same name again replaces the value.
    /// </summary>
    /// <param name="Name">The name of the score, for example 'Precision'.</param>
    /// <param name="ScoreValue">The score as a decimal between 0 and 1.</param>
    procedure SetScore(Name: Text; ScoreValue: Decimal)
    begin
        AITEvalScoresImpl.SetScore(Name, ScoreValue, false);
    end;

    /// <summary>
    /// Sets the main quality score of the eval. It works like SetScore and also names the score as the core score. An eval has at most one core score.
    /// </summary>
    /// <param name="Name">The name of the score, for example 'MatchRate'.</param>
    /// <param name="ScoreValue">The score as a decimal between 0 and 1.</param>
    procedure SetCoreScore(Name: Text; ScoreValue: Decimal)
    begin
        AITEvalScoresImpl.SetScore(Name, ScoreValue, true);
    end;

    /// <summary>
    /// Sets a named numeric metric without a fixed range, such as a count or a duration.
    /// </summary>
    /// <param name="Name">The name of the metric.</param>
    /// <param name="MetricValue">The value of the metric.</param>
    procedure SetMetric(Name: Text; MetricValue: Decimal)
    begin
        AITEvalScoresImpl.SetMetric(Name, MetricValue);
    end;

    /// <summary>
    /// Sets a named tag that segments the results, for example by document type.
    /// </summary>
    /// <param name="Name">The name of the tag.</param>
    /// <param name="TagValue">The value of the tag.</param>
    procedure SetTag(Name: Text; TagValue: Text)
    begin
        AITEvalScoresImpl.SetTag(Name, TagValue);
    end;

    /// <summary>
    /// Sets any other named value in a group of your choice, for values that are not scores, metrics or tags.
    /// </summary>
    /// <param name="GroupName">The name of the group, for example 'judgements'. Use SetScore, SetMetric and SetTag for those groups.</param>
    /// <param name="Name">The name of the value.</param>
    /// <param name="NewValue">The value: text, a number or a boolean.</param>
    procedure SetValue(GroupName: Text; Name: Text; NewValue: Variant)
    begin
        AITEvalScoresImpl.SetValue(GroupName, Name, NewValue);
    end;

    /// <summary>
    /// Gets everything the current eval has reported so far, as a JSON object with the groups scores, coreScore, metrics, tags and any custom groups.
    /// </summary>
    /// <returns>A copy of the evaluation scores.</returns>
    procedure GetJson(): JsonObject
    begin
        exit(AITEvalScoresImpl.GetJson());
    end;

    /// <summary>
    /// Saves what the eval reported to its log entry, after the log entry is inserted.
    /// </summary>
    /// <param name="AITLogEntry">The inserted log entry of the eval.</param>
    internal procedure LogEvaluationScores(var AITLogEntry: Record "AIT Log Entry")
    begin
        AITEvalScoresImpl.LogEvaluationScores(AITLogEntry);
    end;
}
