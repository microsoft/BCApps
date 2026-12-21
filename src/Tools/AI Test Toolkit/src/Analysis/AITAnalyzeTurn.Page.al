// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace System.TestTools.AITestToolkit;

page 149056 "AIT Analyze Turn"
{
    Caption = 'Analyze Captured Turn';
    PageType = StandardDialog;
    ApplicationArea = All;

    layout
    {
        area(Content)
        {
            group(Configuration)
            {
                Caption = 'Analysis Configuration';
                field(Turn; TurnNo)
                {
                    Caption = 'Turn';
                    ToolTip = 'Specifies the saved turn to analyze. Selecting a turn reloads its saved configuration.';
                    MinValue = 1;

                    trigger OnValidate()
                    begin
                        LoadTurn();
                    end;
                }
                field(CompareExpectedActual; CompareExpectedActual)
                {
                    Caption = 'Compare Expected and Actual';
                    ToolTip = 'Specifies whether to request the expected_actual check. Missing or excluded inputs make it inconclusive.';
                    trigger OnValidate()
                    begin
                        UpdatePreview();
                    end;
                }
                field(Instructions; Instructions)
                {
                    Caption = 'Additional Instructions';
                    ToolTip = 'Specifies additional checks, alongside the trusted default prompt.';
                    MultiLine = true;
                    trigger OnValidate()
                    begin
                        UpdatePreview();
                    end;
                }
                field(IncludeExpected; IncludeExpected)
                {
                    Caption = 'Include Expected Data';
                    ToolTip = 'Specifies whether captured expected data may be included.';
                    trigger OnValidate()
                    begin
                        UpdatePreview();
                    end;
                }
                field(IncludeActual; IncludeActual)
                {
                    Caption = 'Include Actual Data';
                    ToolTip = 'Specifies whether captured actual data may be included.';
                    trigger OnValidate()
                    begin
                        UpdatePreview();
                    end;
                }
                field(IncludeSteps; IncludeSteps)
                {
                    Caption = 'Include Steps';
                    ToolTip = 'Specifies whether captured turn-local steps may be included. Missing historical boundaries are not reconstructed.';
                    trigger OnValidate()
                    begin
                        UpdatePreview();
                    end;
                }
                field(IncludeAgentInstructions; IncludeAgentInstructions)
                {
                    Caption = 'Include Agent Instructions';
                    ToolTip = 'Specifies whether instructions captured during the original execution may be included.';
                    trigger OnValidate()
                    begin
                        UpdatePreview();
                    end;
                }
                field(IncludeTaskText; IncludeTaskText)
                {
                    Caption = 'Include Task Text';
                    ToolTip = 'Specifies whether captured task text may be included.';
                    trigger OnValidate()
                    begin
                        UpdatePreview();
                    end;
                }
            }
            group(Preview)
            {
                Caption = 'Review Before Submitting';
                field(IncludedEvidence; PreviewText)
                {
                    Caption = 'Included Evidence and Omissions';
                    ToolTip = 'Specifies the historical evidence that will be submitted synchronously when you choose OK. Excluded data cannot be recovered from an already-projected snapshot.';
                    Editable = false;
                    MultiLine = true;
                }
            }
        }
    }

    internal procedure SetLog(LogEntry: Record "AIT Log Entry")
    begin
        SavedLog := LogEntry;
        TurnNo := 1;
        LoadTurn();
    end;

    internal procedure Analyze(var Analysis: Record "AIT Turn Analysis")
    var
        Management: Codeunit "AIT Turn Analysis Mgt.";
    begin
        SavedLog.Get(SavedLog."Entry No.");
        Management.Analyze(EffectiveConfiguration, Evidence, ExecutionID, TurnNo, SavedLog, Analysis);
    end;

    local procedure LoadTurn()
    var
        Management: Codeunit "AIT Turn Analysis Mgt.";
        Include: JsonObject;
    begin
        Management.PrepareLogAnalysis(SavedLog, TurnNo, EffectiveConfiguration, Evidence, ExecutionID);
        Include := EffectiveConfiguration.GetObject('include');
        CompareExpectedActual := EffectiveConfiguration.GetBoolean('compare_expected_actual');
        Instructions := EffectiveConfiguration.GetText('instructions');
        IncludeExpected := Include.GetBoolean('expected_data');
        IncludeActual := Include.GetBoolean('actual_data');
        IncludeSteps := Include.GetBoolean('steps');
        IncludeAgentInstructions := Include.GetBoolean('agent_instructions');
        IncludeTaskText := Include.GetBoolean('task_text');
        UpdatePreview();
    end;

    local procedure UpdatePreview()
    var
        Contract: Codeunit "AIT Analysis Contract";
        Include: JsonObject;
    begin
        Clear(EffectiveConfiguration);
        EffectiveConfiguration.Add('compare_expected_actual', CompareExpectedActual);
        EffectiveConfiguration.Add('instructions', Instructions);
        Include.Add('expected_data', IncludeExpected);
        Include.Add('actual_data', IncludeActual);
        Include.Add('steps', IncludeSteps);
        Include.Add('agent_instructions', IncludeAgentInstructions);
        Include.Add('task_text', IncludeTaskText);
        EffectiveConfiguration.Add('include', Include);
        Contract.BuildRequest(EffectiveConfiguration, Evidence).WriteTo(PreviewText);
    end;

    var
        SavedLog: Record "AIT Log Entry";
        EffectiveConfiguration: JsonObject;
        Evidence: JsonObject;
        ExecutionID: Guid;
        TurnNo: Integer;
        CompareExpectedActual: Boolean;
        IncludeExpected: Boolean;
        IncludeActual: Boolean;
        IncludeSteps: Boolean;
        IncludeAgentInstructions: Boolean;
        IncludeTaskText: Boolean;
        Instructions: Text;
        PreviewText: Text;
}
