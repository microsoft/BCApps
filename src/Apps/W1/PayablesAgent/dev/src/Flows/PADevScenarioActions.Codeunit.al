// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Agent.PayablesAgent;

/// <summary>
/// What the pages do with a variant: "PADev Scenario Runner" plus the UI around it (message, agent task, PDF viewer).
/// </summary>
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

    /// <summary>Prepare, launch and open the agent task.</summary>
    procedure Run(ScenarioVariant: Record "PADev Scenario Variant" temporary)
    var
        Runner: Codeunit "PADev Scenario Runner";
        PAWorkItemPresentation: Codeunit "PA Work Item Presentation";
    begin
        if not ConfirmRunsInProgress(Runner) then
            exit;
        PAWorkItemPresentation.OpenAgentTask(Runner.Run(ScenarioVariant));
    end;

    /// <summary>True if no run of the tools is in progress, or the user goes ahead anyway (the runner then skips its guard).</summary>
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
