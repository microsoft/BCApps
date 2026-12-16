// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Agent.PayablesAgent;

page 133304 "PADev Scenario Worksheet"
{
    Caption = 'Payables Agent Development Worksheet';
    PageType = Worksheet;
    ApplicationArea = All;
    UsageCategory = Tasks;
    SourceTable = "PADev Scenario Variant";
    SourceTableTemporary = true;
    SourceTableView = sorting(Scenario, "Sequence No.");
    InsertAllowed = false;
    DeleteAllowed = false;
    LinksAllowed = false;
    Extensible = false;

    layout
    {
        area(Content)
        {
            group(PayablesAgent)
            {
                Caption = 'Payables Agent';

                field(Version; Version)
                {
                    Caption = 'Version';
                    OptionCaption = 'Version 1,Version 2';
                    ToolTip = 'Specifies the Payables Agent version that runs the scenarios. Changing it deactivates the agent first; the next run activates it again.';

                    trigger OnValidate()
                    var
                        AgentVersion: Codeunit "PADev Agent Version";
                    begin
                        AgentVersion.SetVersion(Version + 1);
                        Commit();
                        RefreshAgentState();
                    end;
                }
                field(AgentState; AgentState)
                {
                    Caption = 'Agent';
                    Editable = false;
                    ToolTip = 'Specifies whether the Payables Agent is active. Running a scenario activates it.';
                }
                field(AgentViewerBaseUrl; AgentViewerBaseUrl)
                {
                    Caption = 'Agent Viewer Base URL';
                    Importance = Additional;
                    ToolTip = 'Specifies the browser URL of your agent log viewer, for example http://localhost:4546. This setting is saved per user.';

                    trigger OnValidate()
                    var
                        AgentViewer: Codeunit "PADev Agent Viewer";
                    begin
                        AgentViewerBaseUrl := AgentViewer.SetBaseUrl(AgentViewerBaseUrl);
                    end;
                }
            }
            repeater(Scenarios)
            {
                Editable = false;

                field(Scenario; Rec.Scenario)
                {
                    ToolTip = 'Specifies the scenario.';
                }
                field(ScenarioDescription; Rec."Scenario Description")
                {
                    ToolTip = 'Specifies the situation of the scenario.';
                }
                field(Variants; VariantCount)
                {
                    Caption = 'Variants';
                    BlankZero = true;
                    ToolTip = 'Specifies how many variants the scenario has. Select it to see them.';

                    trigger OnDrillDown()
                    begin
                        OpenVariants();
                    end;
                }
                field(FirstVariant; Rec.Caption)
                {
                    Caption = 'First Variant';
                    ToolTip = 'Specifies the first variant, the one Run runs.';
                }
                field(PdfFileName; Rec."PDF File Name")
                {
                    ToolTip = 'Specifies the document of the first variant.';
                }
            }
        }
        area(FactBoxes)
        {
            part(FactBox; "PADev Variant FactBox")
            {
                ApplicationArea = All;
            }
        }
    }

    actions
    {
        area(Processing)
        {
            action(Run)
            {
                Caption = 'Run';
                Image = Start;
                ToolTip = 'Prepares the first variant of the scenario and sends its document to the Payables Agent, then opens the agent task.';

                trigger OnAction()
                var
                    ScenarioActions: Codeunit "PADev Scenario Actions";
                begin
                    ScenarioActions.Run(Rec);
                    RefreshAgentState();
                end;
            }
            action(Prepare)
            {
                Caption = 'Prepare';
                Image = Setup;
                ToolTip = 'Puts the company in the start state of the first variant of the scenario (removes everything the development tools own, for all scenarios).';

                trigger OnAction()
                var
                    ScenarioActions: Codeunit "PADev Scenario Actions";
                begin
                    ScenarioActions.Prepare(Rec);
                end;
            }
            action(ShowVariants)
            {
                Caption = 'Variants';
                Image = List;
                ToolTip = 'Shows the variants of the scenario.';

                trigger OnAction()
                begin
                    OpenVariants();
                end;
            }
            action(Open)
            {
                Caption = 'Open';
                Image = View;
                ToolTip = 'Opens the first variant in detail: its composition with the state of the company now, and its document.';

                trigger OnAction()
                var
                    ScenarioCard: Page "PADev Scenario Card";
                begin
                    ScenarioCard.SetVariant(Rec);
                    ScenarioCard.Run();
                end;
            }
            action(Runs)
            {
                Caption = 'Runs';
                Image = History;
                ToolTip = 'Shows the run history of the first variant.';

                trigger OnAction()
                var
                    ScenarioActions: Codeunit "PADev Scenario Actions";
                begin
                    ScenarioActions.ShowRuns(Rec);
                end;
            }
            action(BulkCreateTasks)
            {
                Caption = 'Bulk Create Tasks';
                Image = Start;
                ToolTip = 'Opens the report to prepare one variant and submit its document multiple times.';

                trigger OnAction()
                var
                    ScenarioActions: Codeunit "PADev Scenario Actions";
                begin
                    ScenarioActions.BulkCreateTasks(Rec);
                    RefreshAgentState();
                end;
            }
            action(ViewPdf)
            {
                Caption = 'View PDF';
                Image = Document;
                ToolTip = 'Shows the document of the first variant.';

                trigger OnAction()
                var
                    ScenarioActions: Codeunit "PADev Scenario Actions";
                begin
                    ScenarioActions.ViewPdf(Rec);
                end;
            }
            action(DeactivateAgent)
            {
                Caption = 'Deactivate Agent';
                Image = Stop;
                ToolTip = 'Deactivates the Payables Agent. The next run activates it again.';

                trigger OnAction()
                var
                    AgentVersion: Codeunit "PADev Agent Version";
                begin
                    AgentVersion.DeactivateAgent();
                    Commit();
                    RefreshAgentState();
                end;
            }
        }
        area(Promoted)
        {
            actionref(Run_Promoted; Run) { }
            actionref(Prepare_Promoted; Prepare) { }
            actionref(ShowVariants_Promoted; ShowVariants) { }
            actionref(Open_Promoted; Open) { }
            actionref(ViewPdf_Promoted; ViewPdf) { }
            actionref(Runs_Promoted; Runs) { }
            actionref(DeactivateAgent_Promoted; DeactivateAgent) { }
        }
    }

    var
        Version: Option "Version 1","Version 2";
        AgentState: Text;
        AgentViewerBaseUrl: Text;
        VariantCount: Integer;
        ActiveLbl: Label 'Active', Locked = true;
        InactiveLbl: Label 'Inactive', Locked = true;

    trigger OnOpenPage()
    var
        TempVariant: Record "PADev Scenario Variant" temporary;
        Preparation: Codeunit "PADev Scenario Preparation";
        AgentViewer: Codeunit "PADev Agent Viewer";
        Ordinal: Integer;
    begin
        AgentViewerBaseUrl := AgentViewer.GetBaseUrl();
        foreach Ordinal in Enum::"PADev Scenario".Ordinals() do begin
            Preparation.GetDefaultVariant(Enum::"PADev Scenario".FromInteger(Ordinal), TempVariant);
            Rec := TempVariant;
            Rec.Insert();
        end;
        if Rec.FindFirst() then;
        RefreshAgentState();
    end;

    trigger OnAfterGetRecord()
    var
        TempVariant: Record "PADev Scenario Variant" temporary;
        Preparation: Codeunit "PADev Scenario Preparation";
    begin
        Preparation.GetVariants(Rec.Scenario, TempVariant);
        VariantCount := TempVariant.Count();
    end;

    trigger OnAfterGetCurrRecord()
    begin
        CurrPage.FactBox.Page.SetVariant(Rec);
    end;

    local procedure OpenVariants()
    var
        ScenarioVariants: Page "PADev Scenarios";
    begin
        ScenarioVariants.SetScenarioFilter(Rec.Scenario);
        ScenarioVariants.Run();
    end;

    local procedure RefreshAgentState()
    var
        AgentVersion: Codeunit "PADev Agent Version";
    begin
        Version := AgentVersion.GetVersion() - 1;
        if AgentVersion.IsAgentActive() then
            AgentState := ActiveLbl
        else
            AgentState := InactiveLbl;
    end;
}
