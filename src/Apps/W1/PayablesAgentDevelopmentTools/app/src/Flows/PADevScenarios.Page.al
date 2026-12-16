// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Agent.PayablesAgent;

page 133300 "PADev Scenarios"
{
    Caption = 'Payables Agent Development Scenarios';
    PageType = List;
    ApplicationArea = All;
    UsageCategory = Tasks;
    SourceTable = "PADev Scenario Variant";
    SourceTableTemporary = true;
    SourceTableView = sorting(Scenario, "Sequence No.");
    InsertAllowed = false;
    ModifyAllowed = false;
    DeleteAllowed = false;
    Editable = false;
    Extensible = false;

    layout
    {
        area(Content)
        {
            repeater(Variants)
            {
                field(Scenario; Rec.Scenario)
                {
                    ToolTip = 'Specifies the scenario.';
                }
                field(VariantCode; Rec."Code")
                {
                    ToolTip = 'Specifies the variant code.';
                }
                field(Caption; Rec.Caption)
                {
                    ToolTip = 'Specifies the variant. Select it to open the variant in detail.';

                    trigger OnDrillDown()
                    begin
                        OpenCard();
                    end;
                }
                field(Description; Rec.Description)
                {
                    ToolTip = 'Specifies what this variant of the scenario is about.';
                }
                field(PdfFileName; Rec."PDF File Name")
                {
                    ToolTip = 'Specifies the document that is sent to the Payables Agent.';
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
            action(Open)
            {
                Caption = 'Open';
                Image = View;
                Scope = Repeater;
                ShortcutKey = 'Return';
                ToolTip = 'Opens the variant in detail: its composition with the state of the company now, and its document.';

                trigger OnAction()
                begin
                    OpenCard();
                end;
            }
            action(Prepare)
            {
                Caption = 'Prepare';
                Image = Setup;
                ToolTip = 'Puts the company in the start state of the variant: removes everything the development tools own in this company (for all scenarios) and what runs left on it, then creates the data this variant relies on.';

                trigger OnAction()
                var
                    ScenarioActions: Codeunit "PADev Scenario Actions";
                begin
                    ScenarioActions.Prepare(Rec);
                end;
            }
            action(Run)
            {
                Caption = 'Run';
                Image = Start;
                ToolTip = 'Prepares the variant and sends its document to the Payables Agent, then opens the agent task.';

                trigger OnAction()
                var
                    ScenarioActions: Codeunit "PADev Scenario Actions";
                begin
                    ScenarioActions.Run(Rec);
                end;
            }
            action(Runs)
            {
                Caption = 'Runs';
                Image = History;
                ToolTip = 'Shows the run history of the selected variant.';

                trigger OnAction()
                var
                    ScenarioActions: Codeunit "PADev Scenario Actions";
                begin
                    ScenarioActions.ShowRuns(Rec);
                end;
            }
            action(ViewPdf)
            {
                Caption = 'View PDF';
                Image = Document;
                ToolTip = 'Shows the document that is sent to the Payables Agent.';

                trigger OnAction()
                var
                    ScenarioActions: Codeunit "PADev Scenario Actions";
                begin
                    ScenarioActions.ViewPdf(Rec);
                end;
            }
        }
        area(Promoted)
        {
            actionref(Open_Promoted; Open) { }
            actionref(Prepare_Promoted; Prepare) { }
            actionref(Run_Promoted; Run) { }
            actionref(ViewPdf_Promoted; ViewPdf) { }
            actionref(Runs_Promoted; Runs) { }
        }
    }

    trigger OnAfterGetCurrRecord()
    begin
        CurrPage.FactBox.Page.SetVariant(Rec);
    end;

    local procedure OpenCard()
    var
        ScenarioCard: Page "PADev Scenario Card";
    begin
        ScenarioCard.SetVariant(Rec);
        ScenarioCard.Run();
    end;

    var
        ScenarioFilter: Enum "PADev Scenario";
        HasScenarioFilter: Boolean;

    internal procedure SetScenarioFilter(NewScenarioFilter: Enum "PADev Scenario")
    begin
        ScenarioFilter := NewScenarioFilter;
        HasScenarioFilter := true;
    end;

    trigger OnOpenPage()
    var
        Preparation: Codeunit "PADev Scenario Preparation";
    begin
        Preparation.GetAllVariants(Rec);
        if HasScenarioFilter then
            Rec.SetRange(Scenario, ScenarioFilter);
        if Rec.FindFirst() then;
    end;
}
