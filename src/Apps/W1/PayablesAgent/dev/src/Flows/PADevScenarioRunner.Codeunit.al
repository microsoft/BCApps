// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Agent.PayablesAgent;

using System.Agents;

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

    procedure Prepare(ScenarioVariant: Record "PADev Scenario Variant" temporary)
    var
        Impl: Interface "PADev Scenario";
    begin
        if not SkipRunGuard then
            CheckNoRunInProgress();
        Impl := ScenarioVariant.Scenario;
        Impl.Prepare(ScenarioVariant."Code");
        Commit();
    end;

    procedure Run(ScenarioVariant: Record "PADev Scenario Variant" temporary): BigInteger
    var
        AgentTaskId: BigInteger;
    begin
        Prepare(ScenarioVariant);
        AgentTaskId := Launch(ScenarioVariant, "PADev Review Policy"::Normal);
        Commit();
        exit(AgentTaskId);
    end;

    procedure GetPdf(ScenarioVariant: Record "PADev Scenario Variant" temporary; var PdfInStream: InStream)
    begin
        if ScenarioVariant."PDF File Name" = '' then
            Error(NoPdfErr, ScenarioVariant.FullCaption());
        if not HasPdf(ScenarioVariant) then
            Error(PdfNotInAppErr, ScenarioVariant."PDF File Name");
        NavApp.GetResource(PdfFolderTok + ScenarioVariant."PDF File Name", PdfInStream);
    end;

    procedure HasPdf(ScenarioVariant: Record "PADev Scenario Variant" temporary): Boolean
    begin
        if ScenarioVariant."PDF File Name" = '' then
            exit(false);
        exit(NavApp.ListResources(PdfFolderTok + ScenarioVariant."PDF File Name").Count() > 0);
    end;

    #region Run guard
    procedure SetSkipRunGuard(NewSkipRunGuard: Boolean)
    begin
        SkipRunGuard := NewSkipRunGuard;
    end;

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

    local procedure RecordRun(ScenarioVariant: Record "PADev Scenario Variant" temporary; AgentTaskId: BigInteger)
    var
        ScenarioRun: Record "PADev Scenario Run";
        AgentTask: Record "Agent Task";
    begin
        ScenarioRun.Init();
        ScenarioRun.Scenario := ScenarioVariant.Scenario;
        ScenarioRun."Variant Code" := ScenarioVariant."Code";
        ScenarioRun."Agent Task ID" := AgentTaskId;
        ScenarioRun."Launched At" := CurrentDateTime();
        if AgentTask.Get(AgentTaskId) then
            ScenarioRun."Agent User Security ID" := AgentTask."Agent User Security ID";
        ScenarioRun.Insert();
    end;
    #endregion

    procedure Launch(ScenarioVariant: Record "PADev Scenario Variant" temporary; ReviewPolicy: Enum "PADev Review Policy"): BigInteger
    var
        PATestFixtures: Codeunit "PA Test Fixtures";
        WorkItem: Codeunit "PA Work Item";
        PdfInStream: InStream;
        AgentTaskId: BigInteger;
        Admitted: Boolean;
    begin
        GetPdf(ScenarioVariant, PdfInStream);
        if ReviewPolicy = ReviewPolicy::Normal then
            Admitted := PATestFixtures.EnsureActivatedAndReceivePdf(ScenarioVariant."PDF File Name", PdfInStream, WorkItem)
        else
            Admitted := PATestFixtures.EnsureActivatedAndAdmitPdf(ScenarioVariant."PDF File Name", PdfInStream, ReviewPolicy = ReviewPolicy::Request, WorkItem);
        if not Admitted then
            Error(LaunchFailedErr, ScenarioVariant.FullCaption());
        AgentTaskId := WorkItem.GetAgentTaskId();
        if AgentTaskId = 0 then
            Error(LaunchFailedErr, ScenarioVariant.FullCaption());
        RecordRun(ScenarioVariant, AgentTaskId);
        exit(AgentTaskId);
    end;
}
