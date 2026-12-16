// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Agent.PayablesAgent;

page 133301 "PADev Scenario Card"
{
    Caption = 'Payables Agent Development Scenario';
    PageType = Card;
    ApplicationArea = All;
    UsageCategory = None;
    SourceTable = "PADev Scenario Variant";
    SourceTableTemporary = true;
    SourceTableView = sorting(Scenario, "Sequence No.");
    InsertAllowed = false;
    ModifyAllowed = false;
    DeleteAllowed = false;
    Editable = false;
    LinksAllowed = false;
    Extensible = false;
    DataCaptionExpression = Rec.FullCaption();

    layout
    {
        area(Content)
        {
            group(General)
            {
                Caption = 'General';

                field(Scenario; Rec.Scenario)
                {
                    ToolTip = 'Specifies the scenario.';
                }
                field(ScenarioDescription; Rec."Scenario Description")
                {
                    MultiLine = true;
                    ToolTip = 'Specifies the situation of the scenario.';
                }
                field(VariantCode; Rec."Code")
                {
                    ToolTip = 'Specifies the variant code.';
                }
                field(Caption; Rec.Caption)
                {
                    ToolTip = 'Specifies the variant.';
                }
                field(Description; Rec.Description)
                {
                    MultiLine = true;
                    ToolTip = 'Specifies what this variant of the scenario is about.';
                }
                field(PdfFileName; Rec."PDF File Name")
                {
                    ToolTip = 'Specifies the document that is sent to the Payables Agent. Select it to view it.';

                    trigger OnDrillDown()
                    var
                        ScenarioActions: Codeunit "PADev Scenario Actions";
                    begin
                        ScenarioActions.ViewPdf(Rec);
                    end;
                }
            }
            part(Components; "PADev Scenario Components")
            {
                ApplicationArea = All;
                Caption = 'Composition';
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
                    CurrPage.Components.Page.Load(Rec);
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
                    CurrPage.Components.Page.Load(Rec);
                end;
            }
            action(Runs)
            {
                Caption = 'Runs';
                Image = History;
                ToolTip = 'Shows the run history of this variant.';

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
            action(Refresh)
            {
                Caption = 'Refresh';
                Image = Refresh;
                ToolTip = 'Reads the state of the company again.';

                trigger OnAction()
                begin
                    CurrPage.Components.Page.Load(Rec);
                end;
            }
        }
        area(Promoted)
        {
            actionref(Prepare_Promoted; Prepare) { }
            actionref(Run_Promoted; Run) { }
            actionref(ViewPdf_Promoted; ViewPdf) { }
            actionref(Runs_Promoted; Runs) { }
            actionref(Refresh_Promoted; Refresh) { }
        }
    }

    var
        StartScenario: Enum "PADev Scenario";
        StartVariantCode: Code[20];

    internal procedure SetVariant(ScenarioVariant: Record "PADev Scenario Variant" temporary)
    begin
        StartScenario := ScenarioVariant.Scenario;
        StartVariantCode := ScenarioVariant."Code";
    end;

    trigger OnOpenPage()
    var
        Preparation: Codeunit "PADev Scenario Preparation";
    begin
        Preparation.GetAllVariants(Rec);
        if not Rec.Get(StartScenario, StartVariantCode) then
            if Rec.FindFirst() then;
    end;

    trigger OnAfterGetCurrRecord()
    begin
        CurrPage.Components.Page.Load(Rec);
        CurrPage.FactBox.Page.SetVariant(Rec);
    end;
}
