// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Agent.PayablesAgent;

codeunit 133312 "PADev Scenario Actions"
{
    Access = Internal;

    var
        PreparedMsg: Label '%1 is prepared.', Comment = '%1 = scenario and variant', Locked = true;
        RunsInProgressQst: Label 'These agent tasks launched by the development tools are not finished:\%1\\Preparing deletes the data they work on. Continue anyway?', Comment = '%1 = one line per agent task', Locked = true;

    procedure Prepare(ScenarioVariant: Record "PADev Scenario Variant" temporary)
    var
        Runner: Codeunit "PADev Scenario Runner";
    begin
        if not ConfirmRunsInProgress(Runner) then
            exit;
        Runner.Prepare(ScenarioVariant);
        Message(PreparedMsg, ScenarioVariant.FullCaption());
    end;

    procedure Run(ScenarioVariant: Record "PADev Scenario Variant" temporary)
    var
        Runner: Codeunit "PADev Scenario Runner";
        PAWorkItemPresentation: Codeunit "PA Work Item Presentation";
    begin
        if not ConfirmRunsInProgress(Runner) then
            exit;
        PAWorkItemPresentation.OpenAgentTask(Runner.Run(ScenarioVariant));
    end;

    local procedure ConfirmRunsInProgress(var Runner: Codeunit "PADev Scenario Runner"): Boolean
    var
        Runs: Text;
    begin
        Runs := Runner.GetRunsInProgress();
        if Runs = '' then
            exit(true);
        if not Confirm(RunsInProgressQst, false, Runs) then
            exit(false);
        Runner.SetSkipRunGuard(true);
        exit(true);
    end;

    procedure ShowRuns(ScenarioVariant: Record "PADev Scenario Variant" temporary)
    var
        ScenarioRun: Record "PADev Scenario Run";
        Runs: Page "PADev Scenario Runs";
    begin
        ScenarioRun.SetCurrentKey(Scenario, "Variant Code", "Launched At", "Entry No.");
        ScenarioRun.Ascending(false);
        ScenarioRun.SetRange(Scenario, ScenarioVariant.Scenario);
        ScenarioRun.SetRange("Variant Code", ScenarioVariant."Code");
        Runs.SetTableView(ScenarioRun);
        Runs.Run();
    end;

    procedure BulkCreateTasks(ScenarioVariant: Record "PADev Scenario Variant" temporary)
    var
        BulkCreateTasksReport: Report "PADev Bulk Create Tasks";
    begin
        BulkCreateTasksReport.SetVariant(ScenarioVariant);
        BulkCreateTasksReport.RunModal();
    end;

    procedure ViewPdf(ScenarioVariant: Record "PADev Scenario Variant" temporary)
    var
        Runner: Codeunit "PADev Scenario Runner";
        PdfInStream: InStream;
        FileName: Text;
    begin
        Runner.GetPdf(ScenarioVariant, PdfInStream);
        FileName := ScenarioVariant."PDF File Name";
        if not File.ViewFromStream(PdfInStream, FileName, true) then
            DownloadFromStream(PdfInStream, '', '', '', FileName);
    end;
}
