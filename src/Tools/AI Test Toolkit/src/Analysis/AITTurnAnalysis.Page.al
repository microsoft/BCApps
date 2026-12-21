// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace System.TestTools.AITestToolkit;

page 149052 "AIT Turn Analysis"
{
    Caption = 'AI Turn Analysis';
    PageType = Card;
    SourceTable = "AIT Turn Analysis";
    ApplicationArea = All;
    Editable = false;
    InsertAllowed = false;
    ModifyAllowed = false;
    DeleteAllowed = false;

    layout
    {
        area(Content)
        {
            group(General)
            {
                Caption = 'Analysis';
                field(Turn; Rec."Turn No.") { ToolTip = 'Specifies the turn analyzed after execution.'; }
                field(Attempt; Rec."Attempt No.") { ToolTip = 'Specifies this attempt in the immutable analysis history.'; }
                field(Status; Rec.Status) { ToolTip = 'Specifies whether analysis completed, not whether the AL test passed.'; }
                field(Result; Rec.Result) { ToolTip = 'Specifies the AI judgment, separately from the AL test status.'; }
                field(LatestAttempt; Rec."Latest Attempt") { ToolTip = 'Specifies the latest attempt, including unsuccessful invocations.'; }
                field(LatestCompleted; Rec."Latest Completed Attempt") { ToolTip = 'Specifies the latest completed invocation, independently of the most recent attempt.'; }
                field(Scope; ScopeLbl) { Caption = 'Step Check Scope'; ToolTip = 'Specifies the limits of log-based analysis.'; }
                field(Reason; ReasonText) { Caption = 'Reason'; ToolTip = 'Specifies the complete analysis explanation.'; MultiLine = true; }
                field(Error; ErrorText) { Caption = 'Processing Error'; ToolTip = 'Specifies complete persisted error details.'; MultiLine = true; }
                field(MayBeRunning; Rec."Workspace May Be Running") { ToolTip = 'Specifies that native processing might still be active. Retrieve its state before assuming it stopped.'; }
                field(Sensitive; Rec.Sensitive) { ToolTip = 'Specifies that the evidence and derived findings may contain sensitive content.'; }
            }
            part(Findings; "AIT Analysis Findings")
            {
                SubPageLink = "Analysis ID" = field(ID);
            }
            group(CapturedData)
            {
                Caption = 'Captured Evidence and JSON';
                field(Request; RequestText) { Caption = 'Included Evidence and Configuration'; ToolTip = 'Specifies the historical snapshot used for this analysis, including omissions and exclusions.'; MultiLine = true; }
                field(Response; ResponseText) { Caption = 'JSON Response'; ToolTip = 'Specifies the saved response, including evidence references and optional recommendations.'; MultiLine = true; }
            }
            group(Identity)
            {
                Caption = 'Correlation';
                field(ExecutionID; Rec."Execution ID") { ToolTip = 'Specifies the evaluation execution identity.'; }
                field(WorkspaceID; Rec."Workspace ID") { ToolTip = 'Specifies the native workspace.'; }
                field(MessageID; Rec."Message ID") { ToolTip = 'Specifies the exact initiating message, not a request ID.'; }
                field(WorkspaceDeleted; Rec."Workspace Deleted") { ToolTip = 'Specifies that the native workspace was explicitly deleted. The captured evidence and judgment remain in the toolkit.'; }
                field(Duration; Rec."Duration (ms)") { ToolTip = 'Specifies this attempt duration in milliseconds.'; }
            }
        }
    }

    actions
    {
        area(Processing)
        {
            action(Reanalyze)
            {
                Caption = 'Reanalyze';
                ToolTip = 'Synchronously analyze this historical snapshot in a new workspace. The saved exclusions apply; current dataset edits are not used.';
                Image = Refresh;

                trigger OnAction()
                var
                    NewAnalysis: Record "AIT Turn Analysis";
                    Management: Codeunit "AIT Turn Analysis Mgt.";
                begin
                    Management.Reanalyze(Rec, NewAnalysis);
                    CurrPage.SetRecord(NewAnalysis);
                    CurrPage.Update(false);
                end;
            }
            action(Retrieve)
            {
                Caption = 'Retrieve or Reconcile';
                ToolTip = 'Wait for the exact existing message, or reconcile ambiguous acceptance using the original request IDs. Does not create a new analysis attempt.';
                Image = GetEntries;

                trigger OnAction()
                var
                    Management: Codeunit "AIT Turn Analysis Mgt.";
                begin
                    Management.Retrieve(Rec.ID);
                    Rec.Find();
                    CurrPage.Update(false);
                end;
            }
            action(Inspect)
            {
                Caption = 'Inspect Workspace';
                ToolTip = 'Open read-only native inspection of this headless workspace without sending a message. The workspace may have expired under native retention.';
                Image = View;

                trigger OnAction()
                var
                    Management: Codeunit "AIT Turn Analysis Mgt.";
                begin
                    Management.Inspect(Rec."Workspace ID");
                end;
            }
            action(CancelAnalysis)
            {
                Caption = 'Cancel Workspace Processing';
                ToolTip = 'Request cancellation and wait briefly for settlement. An unset completion state is not treated as stopped.';
                Image = Cancel;

                trigger OnAction()
                var
                    Management: Codeunit "AIT Turn Analysis Mgt.";
                begin
                    Management.Cancel(Rec.ID);
                    Rec.Find();
                    CurrPage.Update(false);
                end;
            }
            action(DeleteWorkspace)
            {
                Caption = 'Delete Native Workspace';
                ToolTip = 'Delete a settled workspace using native creator permissions, retaining the toolkit snapshot and judgment.';
                Image = Delete;

                trigger OnAction()
                var
                    Management: Codeunit "AIT Turn Analysis Mgt.";
                begin
                    if not Confirm(DeleteWorkspaceQst, false) then
                        exit;
                    Management.DeleteWorkspace(Rec.ID);
                    Rec.Find();
                    CurrPage.Update(false);
                end;
            }
            action(DeleteAnalysis)
            {
                Caption = 'Delete Analysis Snapshot';
                ToolTip = 'Delete this settled local attempt and its findings. Native workspace retention is separate.';
                Image = Delete;

                trigger OnAction()
                begin
                    if not Confirm(DeleteAnalysisQst, false) then
                        exit;
                    Rec.Delete(true);
                    CurrPage.Close();
                end;
            }
        }
    }

    trigger OnAfterGetRecord()
    var
        Response: JsonObject;
    begin
        Clear(ReasonText);
        if Rec.Status = Rec.Status::Completed then begin
            Response := Rec.GetResponse();
            ReasonText := Response.GetText('reason');
        end;
        ResponseText := Rec.GetRawResponse();
        Rec.GetRequest().WriteTo(RequestText);
        ErrorText := Rec.GetErrorDetails();
    end;

    var
        ReasonText: Text;
        ErrorText: Text;
        RequestText: Text;
        ResponseText: Text;
        ScopeLbl: Label 'Based on observed turn steps; not a database-wide audit.';
        DeleteWorkspaceQst: Label 'Delete the native workspace? The saved toolkit evidence and findings will remain.';
        DeleteAnalysisQst: Label 'Delete this analysis snapshot and its findings? This does not delete the native workspace.';
}
