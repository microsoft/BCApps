// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Agent.PayablesAgent;

using System.Agents;

page 133305 "PADev Scenario Runs"
{
    Extensible = false;
    ApplicationArea = All;
    Caption = 'Development Scenario Runs';
    PageType = List;
    SourceTable = "PADev Scenario Run";
    SourceTableView = sorting(Scenario, "Variant Code", "Launched At", "Entry No.") order(descending);
    Editable = false;
    UsageCategory = None;

    layout
    {
        area(Content)
        {
            repeater(Runs)
            {
                field(Scenario; Rec.Scenario)
                {
                    ToolTip = 'Specifies the scenario that was run.';
                }
                field(VariantCode; Rec."Variant Code")
                {
                    ToolTip = 'Specifies the variant sent to the agent.';
                }
                field(LaunchedAt; Rec."Launched At")
                {
                    ToolTip = 'Specifies when the task was launched.';
                }
                field(AgentTaskId; Rec."Agent Task ID")
                {
                    ToolTip = 'Specifies the ID of the launched agent task.';
                }
                field(TaskStatus; TaskStatusText)
                {
                    Caption = 'Task Status';
                    ToolTip = 'Specifies the current status of the task, or Unavailable if it no longer exists.';
                }
            }
        }
    }

    actions
    {
        area(Processing)
        {
            action(OpenInAgentViewer)
            {
                Caption = 'Open in Agent Viewer';
                Image = View;
                ToolTip = 'Opens this task''s logs in the configured Agent Viewer.';

                trigger OnAction()
                var
                    AgentViewer: Codeunit "PADev Agent Viewer";
                begin
                    AgentViewer.OpenTaskLogs(Rec);
                end;
            }
            action(OpenAgentTask)
            {
                Caption = 'Open Agent Task';
                Image = View;
                ToolTip = 'Opens the agent task for the selected run.';

                trigger OnAction()
                var
                    AgentTask: Record "Agent Task";
                    Presentation: Codeunit "PA Work Item Presentation";
                begin
                    if not AgentTask.Get(Rec."Agent Task ID") then
                        Error(TaskUnavailableErr, Rec."Agent Task ID");
                    Presentation.OpenAgentTask(Rec."Agent Task ID");
                end;
            }
        }
    }

    var
        TaskStatusText: Text;
        UnavailableLbl: Label 'Unavailable';
        TaskUnavailableErr: Label 'Agent task %1 is no longer available.', Comment = '%1 = agent task ID';

    trigger OnAfterGetRecord()
    var
        AgentTask: Record "Agent Task";
    begin
        TaskStatusText := UnavailableLbl;
        if AgentTask.Get(Rec."Agent Task ID") then
            TaskStatusText := Format(AgentTask.Status);
    end;
}
