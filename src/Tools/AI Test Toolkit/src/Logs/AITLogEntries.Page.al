// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace System.TestTools.AITestToolkit;

page 149033 "AIT Log Entries"
{
    Caption = 'AI Eval Log Entries';
    PageType = List;
    ApplicationArea = All;
    Editable = false;
    SourceTable = "AIT Log Entry";
    Extensible = true;
    UsageCategory = None;

    layout
    {
        area(Content)
        {
            repeater(Control1)
            {
                FreezeColumn = Status;

                field(RunID; Rec."Run ID")
                {
                    Visible = false;
                }
                field("Code"; Rec."Test Suite Code")
                {
                    Visible = false;
                }
                field("AIT Line No."; Rec."Test Method Line No.")
                {
                    Visible = false;
                }
                field("Entry No."; Rec."Entry No.")
                {
                    Visible = false;
                }
                field(Version; Rec.Version)
                {
                }
                field(Tag; Rec.Tag)
                {
                }
                field(CodeunitID; Rec."Codeunit ID")
                {
                }
                field(CodeunitName; Rec."Codeunit Name")
                {
                }
                field(Operation; Rec.Operation)
                {
                    Visible = false;
                    Enabled = false;
                }
                field("Procedure Name"; Rec."Procedure Name")
                {
                }
                field(Dataset; Rec."Test Input Group Code")
                {
                }
                field("Dataset Line No."; Rec."Test Input Code")
                {
                }
                field("Original Operation"; Rec."Original Operation")
                {
                    Visible = false;
                    Enabled = false;
                }
                field(Status; Rec.Status)
                {
                    StyleExpr = StatusStyleExpr;
                }
                field(AnalysisCoverage; AnalysisCoverage)
                {
                    Caption = 'AI Analysis';
                    ToolTip = 'Specifies the latest attempt for each turn. AI judgments and processing errors do not change the AL test status.';

                    trigger OnDrillDown()
                    var
                        Analysis: Record "AIT Turn Analysis";
                    begin
                        Analysis.SetRange("Log Entry No.", Rec."Entry No.");
                        Page.Run(Page::"AIT Turn Analyses", Analysis);
                    end;
                }
                field(ErrorMessageWithCallStack; ErrorMessageWithCallStack)
                {
                    Caption = 'Error Message';
                    ToolTip = 'Specifies the error message. Click to see the error message and call stack.';
                    Style = Unfavorable;

                    trigger OnDrillDown()
                    begin
                        Message(ErrorMessageWithCallStack);
                    end;
                }
                field(Accuracy; Rec."Test Method Line Accuracy")
                {
                    AutoFormatType = 0;
                }
                field("No. of Turns Passed"; Rec."No. of Turns Passed")
                {
                    Visible = false;
                }
                field("No. of Turns"; Rec."No. of Turns")
                {
                    Visible = false;
                }
                field(TurnsText; TurnsText)
                {
                    StyleExpr = TurnsStyleExpr;
                    Caption = 'No. of Turns Passed';
                    ToolTip = 'Specifies the number of turns that passed out of the total number of turns.';
                }
                field("Orig. Status"; Rec."Original Status")
                {
                    Visible = false;
                }
                field("Input Dataset Desc."; Rec."Test Input Description")
                {
                }
                field("Input Text"; InputText)
                {
                    Caption = 'Input';
                    ToolTip = 'Specifies the test input of the eval.';

                    trigger OnDrillDown()
                    begin
                        Page.Run(Page::"AIT Test Data Compare", Rec);
                    end;
                }
                field("Output Text"; OutputText)
                {
                    Caption = 'Eval Output';
                    ToolTip = 'Specifies the eval output of the eval.';

                    trigger OnDrillDown()
                    begin
                        Page.Run(Page::"AIT Test Data Compare", Rec);
                    end;
                }
                field("Tokens Consumed"; Rec."Tokens Consumed")
                {
                }
                field(TestRunDuration; TestRunDuration)
                {
                    Caption = 'Duration';
                    ToolTip = 'Specifies the duration of the eval.';
                }
                field(StartTime; Format(Rec."Start Time", 0, '<Year4>-<Month,2>-<Day,2> <Hours24>:<Minutes,2>:<Seconds,2><Second dec.>'))
                {
                    Caption = 'Start Time';
                    ToolTip = 'Specifies the start time of the eval.';
                    Visible = false;
                }
                field(EndTime; Format(Rec."End Time", 0, '<Year4>-<Month,2>-<Day,2> <Hours24>:<Minutes,2>:<Seconds,2><Second dec.>'))
                {
                    Caption = 'End Time';
                    ToolTip = 'Specifies the end time of the eval.';
                    Visible = false;
                }
                field(Message; ErrorMessage)
                {
                    Caption = 'Error Message';
                    ToolTip = 'Specifies the error message from the eval.';
                    Style = Unfavorable;
                    Visible = false;

                    trigger OnDrillDown()
                    begin
                        Message(ErrorMessage);
                    end;
                }
                field("Orig. Message"; Rec."Original Message")
                {
                    Caption = 'Orig. Message';
                    Visible = false;
                }
                field("Error Call Stack"; ErrorCallStack)
                {
                    Caption = 'Call stack';
                    Editable = false;
                    Visible = false;
                    ToolTip = 'Specifies the call stack for this error.';

                    trigger OnDrillDown()
                    begin
                        Message(ErrorCallStack);
                    end;
                }
                field("Log was Modified"; Rec."Log was Modified")
                {
                    Caption = 'Log was Modified';
                    Visible = false;
                }
            }
        }
        area(FactBoxes)
        {
            part(TestOutcome; "AIT Log Entry Outcome Part")
            {
                ApplicationArea = All;
                SubPageLink = "Entry No." = field("Entry No.");
            }
        }
    }
    actions
    {
        area(Processing)
        {
            action(AnalyzeTurn)
            {
                Caption = 'Analyze Captured Turn';
                ToolTip = 'Preview saved evidence, exclusions, and additional instructions before synchronously analyzing one selected turn.';
                Image = Analyze;

                trigger OnAction()
                var
                    Analysis: Record "AIT Turn Analysis";
                    AnalyzeTurnDialog: Page "AIT Analyze Turn";
                begin
                    AnalyzeTurnDialog.SetLog(Rec);
                    if AnalyzeTurnDialog.RunModal() <> Action::OK then
                        exit;
                    AnalyzeTurnDialog.Analyze(Analysis);
                    Page.Run(Page::"AIT Turn Analysis", Analysis);
                end;
            }
            action(TurnAnalysis)
            {
                Caption = 'AI Turn Analysis';
                ToolTip = 'View per-turn analysis attempts, evidence, and recommendations.';
                Image = View;
                RunObject = page "AIT Turn Analyses";
                RunPageLink = "Log Entry No." = field("Entry No.");
            }
            action(DeleteAll)
            {
                Caption = 'Delete entries within filter';
                Image = Delete;
                ToolTip = 'Deletes all the log entries within the specified filters.';

                trigger OnAction()
                begin
                    if not Confirm(DoYouWantToDeleteQst, false) then
                        exit;

                    Rec.DeleteAll(true);
                    CurrPage.Update(false);
                end;
            }
            action(ShowErrors)
            {
                Visible = not IsFilteredToErrors;
                Caption = 'Show errors';
                Image = FilterLines;
                ToolTip = 'Shows only errors.';

                trigger OnAction()
                begin
                    Rec.SetRange(Status, Rec.Status::Error);
                    IsFilteredToErrors := true;
                    CurrPage.Update(false);
                end;
            }
            action(ClearShowErrors)
            {
                Visible = IsFilteredToErrors;
                Caption = 'Show success and errors';
                Image = RemoveFilterLines;
                ToolTip = 'Clears the filter on errors.';

                trigger OnAction()
                begin
                    Rec.SetRange(Status);
                    IsFilteredToErrors := false;
                    CurrPage.Update(false);
                end;
            }
            action("Show Sensitive Data")
            {
                Caption = 'Show sensitive data';
                Image = ShowWarning;
                Visible = not ShowSensitiveData;
                ToolTip = 'Make sensitive data visible.';

                trigger OnAction()
                begin
                    ShowSensitiveData := true;
                    CurrPage.Update(false);
                end;
            }
            action("Hide Sensitive Data")
            {
                Caption = 'Hide sensitive data';
                Image = RemoveFilterLines;
                Visible = ShowSensitiveData;
                ToolTip = 'Hide sensitive data.';

                trigger OnAction()
                begin
                    ShowSensitiveData := false;
                    CurrPage.Update(false);
                end;
            }
            action("Download Test Output")
            {
                Caption = 'Download eval output';
                Image = Download;
                ToolTip = 'Download the eval output.';

                trigger OnAction()
                var
                    AITALTestSuiteMgt: Codeunit "AIT AL Test Suite Mgt";
                begin
                    AITALTestSuiteMgt.DownloadTestOutputFromLogToFile(Rec);
                end;
            }
            action("View Test Data")
            {
                Caption = 'View eval data';
                Image = CompareCOA;
                ToolTip = 'View eval data.';

                trigger OnAction()
                begin
                    Page.Run(Page::"AIT Test Data Compare", Rec);
                end;
            }
            action("Download Test Summary")
            {
                Caption = 'Download eval summary';
                Image = Export;
                ToolTip = 'Downloads a summary of the eval results.';

                trigger OnAction()
                var
                    AITTestSuiteMgt: Codeunit "AIT Test Suite Mgt.";
                begin
                    AITTestSuiteMgt.DownloadTestSummary(Rec);
                end;
            }

            action(RerunTest)
            {
                Caption = 'Rerun eval';
                Image = Redo;
                ToolTip = 'Rerun the eval for the selected line.';

                trigger OnAction()
                var
                    AITTestSuiteMgt: Codeunit "AIT Test Suite Mgt.";
                    Version: Integer;
                begin
                    Version := AITTestSuiteMgt.RerunTest(Rec);

                    Rec.Reset();
                    Rec.SetRange(Version, Version);
                    CurrPage.Update(false);
                end;
            }
        }
        area(Promoted)
        {
            group(Category_Process)
            {

                actionref("RerunTest_Promoted"; "RerunTest")
                {
                }
                actionref(DeleteAll_Promoted; DeleteAll)
                {
                }
                actionref(ShowErrors_Promoted; ShowErrors)
                {
                }
                actionref(ClearShowErrors_Promoted; ClearShowErrors)
                {
                }
                actionref("Show Sensitive Data_Promoted"; "Show Sensitive Data")
                {
                }
                actionref("Hide Sensitive Data_Promoted"; "Hide Sensitive Data")
                {
                }
                actionref("Download Test Output_Promoted"; "Download Test Output")
                {
                }
                actionref("View Test Data_Promoted"; "View Test Data")
                {
                }
                actionref("Export Results_Promoted"; "Download Test Summary")
                {
                }
            }
        }
    }

    var
        ClickToShowLbl: Label 'Show eval input';
        DoYouWantToDeleteQst: Label 'Do you want to delete all entries within the filter?';
        InputText: Text;
        TurnsText: Text;
        OutputText: Text;
        ErrorMessage: Text;
        ErrorCallStack: Text;
        ErrorMessageWithCallStack: Text;
        StatusStyleExpr: Text;
        TurnsStyleExpr: Text;
        TestRunDuration: Duration;
        IsFilteredToErrors: Boolean;
        ShowSensitiveData: Boolean;
        AnalysisCoverage: Text;

    trigger OnAfterGetRecord()
    var
        AITTestSuiteMgt: Codeunit "AIT Test Suite Mgt.";
        AnalysisManagement: Codeunit "AIT Turn Analysis Mgt.";
    begin
        AnalysisCoverage := AnalysisManagement.GetCoverage(Rec);
        TestRunDuration := Rec."Duration (ms)";
        TurnsText := AITTestSuiteMgt.GetTurnsAsText(Rec);
        SetInputOutputDataFields();
        SetErrorFields();
        SetStatusStyleExpr();
        SetTurnsStyleExpr();
    end;

    local procedure SetStatusStyleExpr()
    begin
        case Rec.Status of
            Rec.Status::Success:
                StatusStyleExpr := Format(PageStyle::Favorable);
            Rec.Status::Error:
                StatusStyleExpr := Format(PageStyle::Unfavorable);
            Rec.Status::Skipped:
                StatusStyleExpr := Format(PageStyle::Ambiguous);
            else
                StatusStyleExpr := '';
        end;
    end;

    local procedure SetTurnsStyleExpr()
    begin
        case Rec."No. of Turns Passed" of
            Rec."No. of Turns":
                TurnsStyleExpr := Format(PageStyle::Favorable);
            0:
                TurnsStyleExpr := Format(PageStyle::Unfavorable);
            else
                TurnsStyleExpr := Format(PageStyle::Ambiguous);
        end;
    end;

    local procedure SetErrorFields()
    var
        CRLF: Text[2];
    begin
        ErrorMessage := '';
        ErrorCallStack := '';
        ErrorMessageWithCallStack := '';

        if Rec.Status = Rec.Status::Error then begin
            ErrorCallStack := Rec.GetErrorCallStack();
            ErrorMessage := Rec.GetMessage();

            CRLF[1] := 13;
            CRLF[2] := 10;
            ErrorMessageWithCallStack := ErrorMessage + CRLF + CRLF + ErrorCallStack;
        end;
    end;

    local procedure SetInputOutputDataFields()
    begin
        InputText := '';
        OutputText := '';
        if Rec.Sensitive and not ShowSensitiveData then begin
            Rec.CalcFields("Input Data", "Output Data");
            if Rec."Input Data".Length > 0 then
                InputText := ClickToShowLbl;
            if Rec."Output Data".Length > 0 then
                OutputText := ClickToShowLbl;
        end else begin
            InputText := Rec.GetInputBlob();
            OutputText := Rec.GetOutputBlob();
        end;
    end;
}