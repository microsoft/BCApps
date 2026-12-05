// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace System.TestTools.AITestToolkit;

page 149011 "AIT Eval Scores"
{
    Caption = 'AI Eval Scores';
    PageType = List;
    ApplicationArea = All;
    UsageCategory = None;
    Editable = false;
    SourceTable = "AIT Eval Score";
    SourceTableTemporary = true;
    Extensible = false;

    layout
    {
        area(Content)
        {
            repeater(Scores)
            {
                field(Version; Rec.Version)
                {
                }
                field(Kind; Rec.Kind)
                {
                }
                field(Name; Rec.Name)
                {
                    StyleExpr = NameStyleExpr;
                }
                field(Value; Rec.Value)
                {
                    BlankZero = true;
                }
                field("Text Value"; Rec."Text Value")
                {
                }
                field("Core Score"; Rec."Core Score")
                {
                }
                field("No. of Evals"; Rec."No. of Evals")
                {
                }
            }
        }
    }

    var
        NameStyleExpr: Text;

    trigger OnAfterGetRecord()
    begin
        if Rec."Core Score" then
            NameStyleExpr := Format(PageStyle::Strong)
        else
            NameStyleExpr := '';
    end;

    /// <summary>
    /// Loads the scores, metrics and tags of the given log entries. Scores and metrics are averaged and tags are counted per version.
    /// </summary>
    /// <param name="AITLogEntry">The log entries to summarize.</param>
    internal procedure LoadSummary(var AITLogEntry: Record "AIT Log Entry")
    var
        AITEvalScore: Record "AIT Eval Score";
    begin
        Rec.Reset();
        Rec.DeleteAll();
        AITLogEntry.SetLoadFields("Entry No.");
        if AITLogEntry.FindSet() then
            repeat
                AITEvalScore.SetRange("Log Entry No.", AITLogEntry."Entry No.");
                if AITEvalScore.FindSet() then
                    repeat
                        AddToSummary(AITEvalScore);
                    until AITEvalScore.Next() = 0;
            until AITLogEntry.Next() = 0;

        Rec.Reset();
        if Rec.FindSet() then
            repeat
                if Rec.Kind <> Rec.Kind::Tag then begin
                    Rec.Value := Rec.Value / Rec."No. of Evals";
                    Rec.Modify();
                end;
            until Rec.Next() = 0;
        if Rec.FindFirst() then;
    end;

    local procedure AddToSummary(AITEvalScore: Record "AIT Eval Score")
    begin
        Rec.SetRange(Version, AITEvalScore.Version);
        Rec.SetRange(Kind, AITEvalScore.Kind);
        Rec.SetRange(Name, AITEvalScore.Name);
        Rec.SetRange("Text Value", AITEvalScore."Text Value");
        if Rec.FindFirst() then begin
            Rec.Value += AITEvalScore.Value;
            Rec."No. of Evals" += 1;
            Rec."Core Score" := Rec."Core Score" or AITEvalScore."Core Score";
            Rec.Modify();
            exit;
        end;

        Rec.Reset();
        if Rec.FindLast() then;
        Rec.Init();
        Rec."Log Entry No." += 1;
        Rec.Version := AITEvalScore.Version;
        Rec.Kind := AITEvalScore.Kind;
        Rec.Name := AITEvalScore.Name;
        Rec."Text Value" := AITEvalScore."Text Value";
        Rec.Value := AITEvalScore.Value;
        Rec."Core Score" := AITEvalScore."Core Score";
        Rec."No. of Evals" := 1;
        Rec.Insert();
    end;
}
