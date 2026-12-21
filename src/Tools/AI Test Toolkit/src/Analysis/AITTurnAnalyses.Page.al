// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace System.TestTools.AITestToolkit;

page 149051 "AIT Turn Analyses"
{
    Caption = 'AI Turn Analyses';
    PageType = List;
    SourceTable = "AIT Turn Analysis";
    SourceTableView = sorting("Execution ID", "Turn No.", "Attempt No.") order(descending);
    CardPageId = "AIT Turn Analysis";
    ApplicationArea = All;
    UsageCategory = Lists;
    Editable = false;
    InsertAllowed = false;
    ModifyAllowed = false;
    DeleteAllowed = false;

    layout
    {
        area(Content)
        {
            repeater(Analyses)
            {
                field(Suite; Rec."Test Suite Code") { ToolTip = 'Specifies the evaluated suite.'; }
                field(LogEntry; Rec."Log Entry No.") { ToolTip = 'Specifies the evaluation log, assigned after test completion.'; }
                field(Turn; Rec."Turn No.") { ToolTip = 'Specifies the analyzed turn.'; }
                field(Attempt; Rec."Attempt No.") { ToolTip = 'Specifies the analysis attempt. Earlier results remain available.'; }
                field(Status; Rec.Status) { ToolTip = 'Specifies processing status, separately from the AL test status and AI judgment.'; }
                field(Result; Rec.Result) { ToolTip = 'Specifies the AI judgment. It does not change the original AL result.'; }
                field(Reason; ReasonSummary) { Caption = 'Reason'; ToolTip = 'Specifies the judgment summary. Open the attempt for complete findings.'; }
                field(Error; ErrorSummary) { Caption = 'Analysis Error'; ToolTip = 'Specifies why analysis did not complete.'; }
                field(LatestAttempt; Rec."Latest Attempt") { ToolTip = 'Specifies the most recent attempt for this turn.'; }
                field(LatestCompleted; Rec."Latest Completed Attempt") { ToolTip = 'Specifies the most recent completed analysis, which can still contain failing or inconclusive checks.'; }
                field(Duration; Rec."Duration (ms)") { ToolTip = 'Specifies analysis time separately from agent execution.'; }
                field(Started; Rec."Started At") { ToolTip = 'Specifies when this attempt started.'; }
                field(MayBeRunning; Rec."Workspace May Be Running") { ToolTip = 'Specifies that native execution has not been confirmed to have stopped.'; }
                field(Sensitive; Rec.Sensitive) { ToolTip = 'Specifies that the evidence or derived findings may contain sensitive evaluation content.'; }
            }
        }
    }

    actions
    {
        area(Processing)
        {
            action(Setup)
            {
                Caption = 'Analysis Setup';
                ToolTip = 'Configure analysis enablement, bounded waiting, and native retention.';
                Image = Setup;
                RunObject = page "AIT Analysis Setup";
            }
        }
    }

    trigger OnAfterGetRecord()
    begin
        if Rec.Sensitive then begin
            ReasonSummary := SensitiveLbl;
            ErrorSummary := SensitiveLbl;
        end else begin
            ReasonSummary := Rec."Reason Summary";
            ErrorSummary := Rec."Error Summary";
        end;
    end;

    var
        ReasonSummary: Text;
        ErrorSummary: Text;
        SensitiveLbl: Label 'Open the attempt to view sensitive analysis content.';
}
