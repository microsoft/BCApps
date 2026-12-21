// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace System.TestTools.AITestToolkit;

page 149032 "AIT Run History"
{
    Caption = 'AI Eval Suite Run History';
    PageType = Worksheet;
    ApplicationArea = All;
    UsageCategory = None;
    SourceTable = "AIT Run History";
    SourceTableTemporary = true;
    InsertAllowed = false;
    ModifyAllowed = false;
    DeleteAllowed = false;

    layout
    {
        area(Content)
        {
            group(General)
            {
                Caption = 'General';

                field("Test Suite Code"; TestSuiteCode)
                {
                    Caption = 'Eval Suite Code';
                    ToolTip = 'Specifies the code of the eval suite to view results for.';
                    TableRelation = "AIT Test Suite".Code;

                    trigger OnValidate()
                    begin
                        UpdateRunHistory();
                    end;
                }

                field("View By"; ViewBy)
                {
                    Caption = 'View By';
                    ToolTip = 'Specifies whether to view results by tag or version.';

                    trigger OnValidate()
                    begin
                        UpdateRunHistory();
                    end;
                }

                field("Apply Filter"; ApplyLineFilter)
                {
                    Caption = 'Apply Filter';
                    ToolTip = 'Specifies whether to filter results to a specific line or see results of the suite as a whole.';

                    trigger OnValidate()
                    begin
                        UpdateRunHistory();
                    end;
                }
            }

            group("Line Filter")
            {
                Caption = 'Eval Line Filter';
                Visible = ApplyLineFilter;

                field("Line No."; LineNoFilter)
                {
                    Caption = 'Eval Line';
                    ToolTip = 'Specifies the line to filter to.';
                    Editable = false;

                    trigger OnAssistEdit()
                    begin
                        LookupTestMethodLine();
                    end;
                }
            }

            group(History)
            {
                repeater("Run History")
                {
                    field(Version; Rec.Version)
                    {
                        Visible = ViewBy = ViewBy::Version;
                        Caption = 'Version';
                        ToolTip = 'Specifies the version.';
                    }
                    field(Tag; Rec.Tag)
                    {
                        Caption = 'Tag';
                        ToolTip = 'Specifies the tag of the version.';
                    }
                    field(AnalysisCoverage; AnalysisCoverage)
                    {
                        Caption = 'AI Analysis';
                        ToolTip = 'Specifies latest-attempt coverage for this version or tag and evaluation-line filter.';

                        trigger OnDrillDown()
                        var
                            Analysis: Record "AIT Turn Analysis";
                        begin
                            Analysis.SetRange("Test Suite Code", Rec."Test Suite Code");
                            if ViewBy = ViewBy::Tag then
                                Analysis.SetRange(Tag, Rec.Tag)
                            else
                                Analysis.SetRange(Version, Rec.Version);
                            if ApplyLineFilter then
                                Analysis.SetRange("Test Method Line No.", LineNo);
                            Page.Run(Page::"AIT Turn Analyses", Analysis);
                        end;
                    }
                    field("No. of Tests - By Version"; Rec."No. of Tests Executed")
                    {
                        Visible = ViewBy = ViewBy::Version;
                        Caption = 'No. of Evals';
                        ToolTip = 'Specifies the number of evals in the version.';
                    }
                    field("No. of Tests Passed - By Version"; Rec."No. of Tests Passed")
                    {
                        Visible = ViewBy = ViewBy::Version;
                        Caption = 'No. of Evals Passed';
                        ToolTip = 'Specifies the number of evals passed in the version.';
                        Style = Favorable;
                    }
                    field("No. of Tests Failed - By Version"; Rec."No. of Tests Executed" - Rec."No. of Tests Passed")
                    {
                        Visible = ViewBy = ViewBy::Version;
                        Editable = false;
                        Caption = 'No. of Evals Failed';
                        ToolTip = 'Specifies the number of evals that failed in the version.';
                        Style = Unfavorable;

                        trigger OnDrillDown()
                        var
                            AITLogEntryCodeunit: Codeunit "AIT Log Entry";
                        begin
                            AITLogEntryCodeunit.DrillDownFailedAITLogEntries(Rec."Test Suite Code", Rec."Line No. Filter", Rec.Version);
                        end;
                    }
                    field("No. of Tests Skipped - By Version"; Rec."No. of Tests Skipped")
                    {
                        Visible = ViewBy = ViewBy::Version;
                        Caption = 'No. of Evals Skipped';
                        ToolTip = 'Specifies the number of evals skipped due to credit limit being reached.';
                        Style = Attention;
                    }
                    field("Accuracy - By Version"; Rec."Accuracy Per Version")
                    {
                        Visible = ViewBy = ViewBy::Version;
                        Caption = 'Accuracy';
                        ToolTip = 'Specifies the average accuracy of the version.';
                    }
                    field("Duration - By Version"; Rec."Total Duration (ms)")
                    {
                        Visible = ViewBy = ViewBy::Version;
                        Caption = 'Total Duration (ms)';
                        ToolTip = 'Specifies Total Duration of the evals for the base version.';
                    }
                    field("Tokens - By Version"; Rec."Tokens Consumed")
                    {
                        Visible = ViewBy = ViewBy::Version;
                        Caption = 'Total Tokens Consumed';
                        ToolTip = 'Specifies the aggregated number of tokens consumed by the eval in the current version. This is applicable only when using Microsoft AI Module. Tokens consumed by agent sessions are not included in this number.';
                    }
                    field("No. of Tests - By Tag"; Rec."No. of Tests Executed - By Tag")
                    {
                        Visible = ViewBy = ViewBy::Tag;
                        Caption = 'No. of Evals';
                        ToolTip = 'Specifies the number of evals for the tag.';
                    }
                    field("No. of Tests Passed - By Tag"; Rec."No. of Tests Passed - By Tag")
                    {
                        Visible = ViewBy = ViewBy::Tag;
                        Caption = 'No. of Evals Passed';
                        ToolTip = 'Specifies the number of evals passed for the tag.';
                        Style = Favorable;
                    }
                    field("No. of Tests Failed - By Tag"; Rec."No. of Tests Executed - By Tag" - Rec."No. of Tests Passed - By Tag")
                    {
                        Visible = ViewBy = ViewBy::Tag;
                        Editable = false;
                        Caption = 'No. of Evals Failed';
                        ToolTip = 'Specifies the number of evals that failed for the tag.';
                        Style = Unfavorable;

                        trigger OnDrillDown()
                        var
                            AITLogEntryCodeunit: Codeunit "AIT Log Entry";
                        begin
                            AITLogEntryCodeunit.DrillDownFailedAITLogEntries(Rec."Test Suite Code", Rec."Line No. Filter", Rec.Tag);
                        end;
                    }
                    field("No. of Tests Skipped - By Tag"; Rec."No. of Tests Skipped - By Tag")
                    {
                        Visible = ViewBy = ViewBy::Tag;
                        Caption = 'No. of Evals Skipped';
                        ToolTip = 'Specifies the number of evals skipped due to credit limit being reached.';
                        Style = Attention;
                    }
                    field("Accuracy - By Tag"; Rec."Accuracy - By Tag")
                    {
                        Visible = ViewBy = ViewBy::Tag;
                        Caption = 'Accuracy';
                        ToolTip = 'Specifies the average accuracy of the tag.';
                    }
                    field("Duration - By Tag"; Rec."Total Duration (ms) - By Tag")
                    {
                        Visible = ViewBy = ViewBy::Tag;
                        Caption = 'Total Duration (ms)';
                        ToolTip = 'Specifies Total Duration of the evals for the base version.';
                    }
                    field("Tokens - By Tag"; Rec."Tokens Consumed - By Tag")
                    {
                        Visible = ViewBy = ViewBy::Tag;
                        Caption = 'Total Tokens Consumed';
                        ToolTip = 'Specifies the aggregated number of tokens consumed by the eval in the current version. This is applicable only when using Microsoft AI Module. Tokens consumed by agent sessions are not included in this number.';
                    }
                }
            }
        }
    }

    var
        TestSuiteCode: Code[100];
        LineNo: Integer;
        ApplyLineFilter: Boolean;
        LineNoFilter: Text;
        AnalysisCoverage: Text;

    protected var
        ViewBy: Enum "AIT Run History - View By";

    trigger OnOpenPage()
    begin
        UpdateRunHistory();
    end;

    trigger OnAfterGetRecord()
    var
        Management: Codeunit "AIT Turn Analysis Mgt.";
    begin
        AnalysisCoverage := Management.GetHistoryCoverage(Rec."Test Suite Code", Rec.Version, Rec.Tag, LineNo, ViewBy = ViewBy::Tag);
    end;

    internal procedure SetTestSuite(Code: Code[100])
    begin
        TestSuiteCode := Code;
    end;

    internal procedure FilterToLine(Line: Integer)
    begin
        ApplyLineFilter := true;
        LineNo := Line;
    end;

    local procedure LookupTestMethodLine()
    var
        AITTestSuiteMgt: Codeunit "AIT Test Suite Mgt.";
    begin
        AITTestSuiteMgt.LookupTestMethodLine(TestSuiteCode, LineNoFilter, LineNo);
        UpdateRunHistory();
    end;

    local procedure UpdateRunHistory()
    var
        AITRunHistory: Codeunit "AIT Run History";
    begin
        if not ApplyLineFilter then
            LineNo := 0;

        AITRunHistory.GetHistory(TestSuiteCode, LineNo, ViewBy, Rec);
        CurrPage.Update(false);
    end;
}