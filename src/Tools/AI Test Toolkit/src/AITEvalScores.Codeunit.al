// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace System.TestTools.AITestToolkit;

/// <summary>
/// Lets an eval report named scores, metrics and tags. Get it from AIT Test Context.EvalScores().
/// The values are collected during the eval and stored as JSON with the eval's log entry, so they are kept even if the eval fails afterwards. Set them before asserting.
/// </summary>
codeunit 149033 "AIT Eval Scores"
{
    Access = Public;

    var
        AITTestContextImpl: Codeunit "AIT Test Context Impl."; // single instance

    /// <summary>
    /// Sets a named quality score between 0 and 1. Setting the same name again replaces the value.
    /// </summary>
    /// <param name="Name">The name of the score, for example 'Precision'.</param>
    /// <param name="Value">The score as a decimal between 0 and 1.</param>
    procedure SetScore(Name: Text; Value: Decimal)
    begin
        AITTestContextImpl.SetEvalScore(Name, Value, false);
    end;

    /// <summary>
    /// Sets the main quality score of the eval. It works like SetScore and also names the score as the core score. An eval has at most one core score.
    /// </summary>
    /// <param name="Name">The name of the score, for example 'MatchRate'.</param>
    /// <param name="Value">The score as a decimal between 0 and 1.</param>
    procedure SetCoreScore(Name: Text; Value: Decimal)
    begin
        AITTestContextImpl.SetEvalScore(Name, Value, true);
    end;

    /// <summary>
    /// Sets a named numeric metric without a fixed range, such as a count or a duration.
    /// </summary>
    /// <param name="Name">The name of the metric.</param>
    /// <param name="Value">The value of the metric.</param>
    procedure SetMetric(Name: Text; Value: Decimal)
    begin
        AITTestContextImpl.SetEvalValue('metrics', Name, Value);
    end;

    /// <summary>
    /// Sets a named tag that segments the results, for example by document type.
    /// </summary>
    /// <param name="Name">The name of the tag.</param>
    /// <param name="Value">The value of the tag.</param>
    procedure SetTag(Name: Text; Value: Text)
    begin
        AITTestContextImpl.SetEvalValue('tags', Name, Value);
    end;

    /// <summary>
    /// Sets any other named value in a group of your choice, for values that are not scores, metrics or tags.
    /// </summary>
    /// <param name="GroupName">The name of the group, for example 'judgements'. Use SetScore, SetMetric and SetTag for those groups.</param>
    /// <param name="Name">The name of the value.</param>
    /// <param name="Value">The value: text, a number or a boolean.</param>
    procedure SetValue(GroupName: Text; Name: Text; Value: Variant)
    begin
        AITTestContextImpl.SetCustomEvalValue(GroupName, Name, Value);
    end;

    /// <summary>
    /// Gets everything the current eval has reported so far, as a JSON object with the groups scores, coreScore, metrics, tags and any custom groups.
    /// </summary>
    /// <returns>A copy of the evaluation.</returns>
    procedure GetEvaluation(): JsonObject
    begin
        exit(AITTestContextImpl.GetEvaluation());
    end;
}
