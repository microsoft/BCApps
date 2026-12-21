// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace System.TestTools.AITestToolkit;

page 149054 "AIT Turn Analysis API"
{
    PageType = API;
    APIPublisher = 'microsoft';
    APIGroup = 'aiTestToolkit';
    APIVersion = 'v2.0';
    EntityName = 'turnAnalysis';
    EntitySetName = 'turnAnalyses';
    Caption = 'AI Turn Analysis';
    EntityCaption = 'AI Turn Analysis';
    EntitySetCaption = 'AI Turn Analyses';
    SourceTable = "AIT Turn Analysis";
    ODataKeyFields = ID;
    Extensible = false;
    DelayedInsert = true;
    InsertAllowed = false;
    ModifyAllowed = false;
    DeleteAllowed = false;

    layout
    {
        area(Content)
        {
            repeater(Analyses)
            {
                field(id; Rec.ID) { }
                field(executionId; Rec."Execution ID") { }
                field(logEntryNumber; Rec."Log Entry No.") { }
                field(suiteCode; Rec."Test Suite Code") { }
                field(runId; Rec."Run ID") { }
                field(version; Rec.Version) { }
                field(tag; Rec.Tag) { }
                field(methodLineNumber; Rec."Test Method Line No.") { }
                field(turn; Rec."Turn No.") { }
                field(attempt; Rec."Attempt No.") { }
                field(latestAttempt; Rec."Latest Attempt") { }
                field(latestCompletedAttempt; Rec."Latest Completed Attempt") { }
                field(contractVersion; Rec."Contract Version") { }
                field(promptVersion; Rec."Prompt Version") { }
                field(processingStatus; Rec.Status) { }
                field(result; Rec.Result) { }
                field(workspaceId; Rec."Workspace ID") { }
                field(messageId; Rec."Message ID") { }
                field(workspaceMayBeRunning; Rec."Workspace May Be Running") { }
                field(workspaceDeleted; Rec."Workspace Deleted") { }
                field(durationMs; Rec."Duration (ms)") { }
                field(sensitive; Rec.Sensitive) { }
                field(response; ResponseText) { }
                field(error; ErrorText) { }
            }
        }
    }

    trigger OnAfterGetRecord()
    begin
        ResponseText := Rec.GetRawResponse();
        ErrorText := Rec.GetErrorDetails();
    end;

    var
        ResponseText: Text;
        ErrorText: Text;
}
