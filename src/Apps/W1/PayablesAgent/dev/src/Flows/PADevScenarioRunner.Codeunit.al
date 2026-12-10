// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Agent.PayablesAgent;

using System.Agents;

/// <summary>
/// The only place that decides the order of operations: Prepare (idempotent, committed), then Launch (hand the
/// variant's PDF to the Payables Agent through the same intake as "New from PDF"). No UI: see "PADev Scenario Actions".
/// A variant comes from "PADev Scenario Preparation" (GetVariant, GetDefaultVariant, GetAllVariants).
/// Guard: Prepare cleans the data of every scenario, so it refuses while an agent task the tools launched is not
/// finished (it would work on deleted data). Only the tools' own tasks count ("PADev Scenario Run"); SkipRunGuard
/// overrides it (the UI asks first).
/// Which Payables Agent version runs is up to the Payables Agent; the tools don't select one.
/// </summary>
codeunit 133300 "PADev Scenario Runner"
{
    Access = Internal;

    var
        SkipRunGuard: Boolean;
        PdfFolderTok: Label 'Pdfs/', Locked = true;
        LaunchFailedErr: Label 'The Payables Agent did not accept the document of %1.', Comment = '%1 = scenario and variant', Locked = true;
        NoPdfErr: Label '%1 has no PDF.', Comment = '%1 = scenario and variant', Locked = true;
        PdfNotInAppErr: Label 'The app has no %1: generate the PDFs (tools/dev-scenarios-pdf-gen/generate.py), then build and publish the app again.', Comment = '%1 = PDF file name', Locked = true;
        RunInProgressErr: Label 'Agent task %1 of %2 is not finished (%3). Preparing now deletes the data it works on: wait until it finishes, or stop it.', Comment = '%1 = agent task id, %2 = scenario / variant, %3 = task status', Locked = true;
        RunInProgressTxt: Label 'Agent task %1 of %2 (%3)', Comment = '%1 = agent task id, %2 = scenario / variant, %3 = task status', Locked = true;

    /// <summary>Puts the company in the variant's start state, and commits. Errors while a run of the tools is in progress, unless SkipRunGuard.</summary>
    procedure Prepare(ScenarioVariant: Record "PADev Scenario Variant" temporary)
    var
        Impl: Interface "PADev Scenario";
    begin
        if not SkipRunGuard then
            CheckNoRunInProgress();
        Impl := ScenarioVariant.Scenario;
        Impl.Prepare(ScenarioVariant."Code"); // default: "PADev Scenario Preparation".PrepareDeclared
        Commit();                              // the prepared state survives a failing launch; preparing again is idempotent
    end;

    /// <summary>Prepare, then launch the Payables Agent on the variant's PDF. Returns the agent task id.</summary>
    procedure Run(ScenarioVariant: Record "PADev Scenario Variant" temporary): BigInteger
    begin
        Prepare(ScenarioVariant);
        exit(Launch(ScenarioVariant));
    end;

    /// <summary>The PDF sent to the agent; its file name is the variant's "PDF File Name".</summary>
    procedure GetPdf(ScenarioVariant: Record "PADev Scenario Variant" temporary; var PdfInStream: InStream)
    begin
        if ScenarioVariant."PDF File Name" = '' then
            Error(NoPdfErr, ScenarioVariant.FullCaption());
        if not HasPdf(ScenarioVariant) then
            Error(PdfNotInAppErr, ScenarioVariant."PDF File Name");
        NavApp.GetResource(PdfFolderTok + ScenarioVariant."PDF File Name", PdfInStream);
    end;

    /// <summary>Whether the app contains the variant's PDF (a resource generated before the build).</summary>
    procedure HasPdf(ScenarioVariant: Record "PADev Scenario Variant" temporary): Boolean
    begin
        if ScenarioVariant."PDF File Name" = '' then
            exit(false);
        exit(NavApp.ListResources(PdfFolderTok + ScenarioVariant."PDF File Name").Count() > 0);
    end;

    #region Run guard
    /// <summary>Prepare (and Run) without checking for runs in progress.</summary>
    procedure SetSkipRunGuard(NewSkipRunGuard: Boolean)
    begin
        SkipRunGuard := NewSkipRunGuard;
    end;

    /// <summary>The agent tasks the tools launched that are not finished (one line each, empty if none). Read only.</summary>
    procedure GetRunsInProgress(): Text
    var
        ScenarioRun: Record "PADev Scenario Run";
        AgentTask: Record "Agent Task";
        Runs: Text;
    begin
        if ScenarioRun.FindSet() then
            repeat
                if IsUnfinished(ScenarioRun, AgentTask) then begin
                    if Runs <> '' then
                        Runs += '\';
                    Runs += StrSubstNo(RunInProgressTxt, ScenarioRun."Agent Task ID", RunCaption(ScenarioRun), Format(AgentTask.Status));
                end;
            until ScenarioRun.Next() = 0;
        exit(Runs);
    end;

    local procedure CheckNoRunInProgress()
    var
        ScenarioRun: Record "PADev Scenario Run";
        AgentTask: Record "Agent Task";
    begin
        if ScenarioRun.FindSet() then
            repeat
                if IsUnfinished(ScenarioRun, AgentTask) then
                    Error(RunInProgressErr, ScenarioRun."Agent Task ID", RunCaption(ScenarioRun), Format(AgentTask.Status));
            until ScenarioRun.Next() = 0;
    end;

    /// <summary>Not completed nor stopped. Paused counts: a task waiting for the user resumes on the data when answered.</summary>
    local procedure IsUnfinished(ScenarioRun: Record "PADev Scenario Run"; var AgentTask: Record "Agent Task"): Boolean
    begin
        if not AgentTask.Get(ScenarioRun."Agent Task ID") then
            exit(false);
        exit(not (AgentTask.Status in [AgentTask.Status::Completed, AgentTask.Status::"Stopped by User", AgentTask.Status::"Stopped by System"]));
    end;

    local procedure RunCaption(ScenarioRun: Record "PADev Scenario Run"): Text
    begin
        exit(Format(ScenarioRun.Scenario) + ' / ' + ScenarioRun."Variant Code");
    end;

    /// <summary>Records the launched task, and forgets the finished ones.</summary>
    local procedure RecordRun(ScenarioVariant: Record "PADev Scenario Variant" temporary; AgentTaskId: BigInteger)
    var
        ScenarioRun: Record "PADev Scenario Run";
        AgentTask: Record "Agent Task";
    begin
        if ScenarioRun.FindSet() then
            repeat
                if not IsUnfinished(ScenarioRun, AgentTask) then
                    ScenarioRun.Delete();
            until ScenarioRun.Next() = 0;
        if AgentTaskId = 0 then
            exit;
        ScenarioRun.Init();
        ScenarioRun.Scenario := ScenarioVariant.Scenario;
        ScenarioRun."Variant Code" := ScenarioVariant."Code";
        ScenarioRun."Agent Task ID" := AgentTaskId;
        ScenarioRun."Launched At" := CurrentDateTime();
        ScenarioRun.Insert();
    end;
    #endregion

    local procedure Launch(ScenarioVariant: Record "PADev Scenario Variant" temporary): BigInteger
    var
        PATestFixtures: Codeunit "PA Test Fixtures";
        WorkItem: Codeunit "PA Work Item";
        PdfInStream: InStream;
    begin
        GetPdf(ScenarioVariant, PdfInStream);
        if not PATestFixtures.EnsureActivatedAndReceivePdf(ScenarioVariant."PDF File Name", PdfInStream, WorkItem) then
            Error(LaunchFailedErr, ScenarioVariant.FullCaption());
        RecordRun(ScenarioVariant, WorkItem.GetAgentTaskId());
        Commit();
        exit(WorkItem.GetAgentTaskId());
    end;
}
