// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Agent.PayablesAgent;

report 133300 "PADev Bulk Create Tasks"
{
    Extensible = false;
    ApplicationArea = All;
    Caption = 'Payables Agent Bulk Create Tasks (Development)';
    ProcessingOnly = true;
    UsageCategory = Tasks;
    AllowScheduling = false;

    requestpage
    {
        layout
        {
            area(Content)
            {
                group(Options)
                {
                    Caption = 'Options';

                    field(ScenarioOption; Scenario)
                    {
                        ApplicationArea = All;
                        Caption = 'Scenario';
                        ToolTip = 'Specifies which scenario to prepare.';

                        trigger OnValidate()
                        begin
                            Clear(VariantCode);
                        end;
                    }
                    field(VariantOption; VariantCode)
                    {
                        ApplicationArea = All;
                        Caption = 'Variant';
                        ToolTip = 'Specifies which variant to use for all tasks. Leave blank for the scenario default.';

                        trigger OnLookup(var Text: Text): Boolean
                        var
                            TempSelectedVariant: Record "PADev Scenario Variant" temporary;
                            Variants: Page "PADev Scenarios";
                        begin
                            Variants.SetScenarioFilter(Scenario);
                            Variants.LookupMode(true);
                            if Variants.RunModal() <> Action::LookupOK then
                                exit(false);
                            Variants.GetRecord(TempSelectedVariant);
                            VariantCode := TempSelectedVariant."Code";
                            Text := VariantCode;
                            exit(true);
                        end;
                    }
                    field(TaskCountOption; TaskCount)
                    {
                        ApplicationArea = All;
                        Caption = 'Task Count';
                        MinValue = 1;
                        MaxValue = 1000;
                        ToolTip = 'Specifies how many copies of the selected document to submit (1 to 1,000).';
                    }
                    field(ReviewOption; ReviewPolicy)
                    {
                        ApplicationArea = All;
                        Caption = 'Initial Review';
                        ToolTip = 'Specifies whether to override review of the initial task message.';
                    }
                }
            }
        }
    }

    var
        Scenario: Enum "PADev Scenario";
        VariantCode: Code[20];
        TaskCount: Integer;
        ReviewPolicy: Enum "PADev Review Policy";
        InvalidCountErr: Label 'Task Count must be between 1 and 1,000.';
        ConfirmBatchQst: Label 'Prepare %1 and create %2 tasks? Preparation cleans the development tools'' data for all scenarios in this company. Tasks are subject to normal trial and billing rules.', Comment = '%1 = scenario and variant, %2 = requested task count';
        BatchFailedErr: Label 'Created %1 of %2 tasks for %3. The next submission failed: %4', Comment = '%1 = created count, %2 = requested count, %3 = scenario and variant, %4 = error message';
        BatchCreatedMsg: Label 'Created %1 tasks for %2. See Runs for the task IDs.', Comment = '%1 = created count, %2 = scenario and variant';

    trigger OnInitReport()
    begin
        TaskCount := 1;
    end;

    trigger OnPreReport()
    var
        TempVariant: Record "PADev Scenario Variant" temporary;
        Preparation: Codeunit "PADev Scenario Preparation";
        Runner: Codeunit "PADev Scenario Runner";
        Submission: Codeunit "PADev Batch Submission";
        PdfInStream: InStream;
        CreatedCount: Integer;
    begin
        if (TaskCount < 1) or (TaskCount > 1000) then
            Error(InvalidCountErr);
        if VariantCode = '' then
            Preparation.GetDefaultVariant(Scenario, TempVariant)
        else
            Preparation.GetVariant(Scenario, VariantCode, TempVariant);
        Runner.GetPdf(TempVariant, PdfInStream);
        if not Confirm(ConfirmBatchQst, false, TempVariant.FullCaption(), TaskCount) then
            CurrReport.Quit();

        Runner.Prepare(TempVariant);
        Submission.Configure(TempVariant, ReviewPolicy);
        CreatedCount := 0;
        while CreatedCount < TaskCount do begin
            ClearLastError();
            if not Submission.Run() then
                Error(BatchFailedErr, CreatedCount, TaskCount, TempVariant.FullCaption(), GetLastErrorText());
            CreatedCount += 1;
        end;
        Message(BatchCreatedMsg, CreatedCount, TempVariant.FullCaption());
    end;

    internal procedure SetVariant(ScenarioVariant: Record "PADev Scenario Variant" temporary)
    begin
        Scenario := ScenarioVariant.Scenario;
        VariantCode := ScenarioVariant."Code";
    end;
}
