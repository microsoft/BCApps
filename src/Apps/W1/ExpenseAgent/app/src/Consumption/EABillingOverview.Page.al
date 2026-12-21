// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.ExpenseAgent;

using System.Environment.Consumption;

page 7079 "EA Billing Overview"
{
    PageType = List;
    ApplicationArea = All;
    UsageCategory = Administration;
#pragma warning disable AS0035
    SourceTable = "Expense Agent Env. Consumption";
#pragma warning restore AS0035
    Caption = 'Expense Agent - Billing Overview';
    Editable = false;
    Permissions = tabledata "Expense Agent Env. Consumption" = r;

    layout
    {
        area(Content)
        {
            repeater(GroupName)
            {
                field(ConsumptionDateTime; ConsumptionDateTimeValue)
                {
                    Caption = 'Consumption DateTime';
                    ToolTip = 'Specifies the date and time when the consumption occurred.';
                }
                field(ExpenseUserNo; Rec."Expense User No.")
                {
                    ToolTip = 'Specifies the expense user associated with this consumption entry.';
                }
                field(SourceType; Rec."Consumption Source Type")
                {
                    Caption = 'Source Type';
                    ToolTip = 'Specifies whether this consumption originated from an individual expense or an expense report.';
                }
                field(Source; SourceDisplayTxt)
                {
                    Caption = 'Source';
                    ToolTip = 'Specifies the expense or expense report linked to this consumption entry.';
                }
                field(SourceOperation; Rec."Consumption Source Operation")
                {
                    ToolTip = 'Specifies the operation that triggered the consumption, such as creating, updating, or processing an expense.';
                }
                field(ActionsField; ActionsText)
                {
                    Caption = 'Actions';
                    ToolTip = 'Specifies the actions performed during this consumption entry.';
                }
                field(Description; ViewDescriptionLbl)
                {
                    Caption = 'Description';
                    ToolTip = 'Specifies the full description of the operation. Click to view details.';
                    trigger OnDrillDown()
                    var
                        FullDescription: Text;
                    begin
                        FullDescription := LoadFullDescription();
                        if FullDescription <> '' then
                            Message(FullDescription)
                        else
                            Message(NoDescriptionAvailableLbl);
                    end;
                }
                field(FeatureTrial; Rec."Is Feature Trial")
                {
                    Caption = 'Is Feature Trial';
                    ToolTip = 'Specifies whether this consumption entry was part of a feature trial.';
                }
                field(Credits; CreditsText)
                {
                    Caption = 'Copilot Credits';
                    ToolTip = 'Specifies the number of Copilot credits consumed by this entry.';
                }
#if not CLEAN30
                field(CSFeatureDisplayName; '')
                {
                    Caption = 'Copilot Studio Feature Display Name';
                    ObsoleteReason = 'This field is no longer shown in the billing overview.';
                    ObsoleteState = Pending;
                    ObsoleteTag = '30.0';
                    ToolTip = 'Specifies the display name of the Copilot Studio feature used.';
                    Visible = false;
                }
                field(CSFeatureQuantity; '')
                {
                    Caption = 'Copilot Studio Feature Quantity';
                    ObsoleteReason = 'This field is no longer shown in the billing overview.';
                    ObsoleteState = Pending;
                    ObsoleteTag = '30.0';
                    ToolTip = 'Specifies the quantity of Copilot Studio feature units consumed.';
                    Visible = false;
                }
#endif
                field(ProcessedForBilling; ProcessedForBillingText)
                {
                    Caption = 'Processed For Billing';
                    ToolTip = 'Specifies whether this consumption entry has been processed for billing.';
                }
                field(CompanyName; ConsumptionCompanyName)
                {
                    Caption = 'Company Name';
                    ToolTip = 'Specifies the company in which this consumption entry was recorded.';
                }
            }
        }
    }

    trigger OnAfterGetRecord()
    var
        TaskShortName: Text[30];
        TaskLongName: Text;
    begin
        Clear(ConsumptionDateTimeValue);
        Clear(ActionsText);
        Clear(CreditsText);
        Clear(ProcessedForBillingText);
        Clear(ConsumptionCompanyName);
        Clear(SourceDisplayTxt);

        LoadConsumptionDetails();
        Rec.GetTaskDisplayName(TaskShortName, TaskLongName, ConsumptionCompanyName);
        SourceDisplayTxt := TaskLongName;
    end;

    var
        ViewDescriptionLbl: Label 'View full description';
        NoDescriptionAvailableLbl: Label 'No description available.';
        SourceDisplayTxt: Text;
        ConsumptionDateTimeValue: DateTime;
        ActionsText: Text[1024];
        CreditsText: Text;
        ProcessedForBillingText: Text;
        ConsumptionCompanyName: Text[30];

    local procedure LoadConsumptionDetails()
    var
        AIConsumptionLogEntry: Record "AI Consumption Log Entry";
        UserAIConsumptionData: Record "User AI Consumption Data";
    begin
        if AIConsumptionLogEntry.ReadPermission() then
            if AIConsumptionLogEntry.GetBySystemId(Rec.SystemId) then begin
                ConsumptionDateTimeValue := AIConsumptionLogEntry."Consumption DateTime";
                ConsumptionCompanyName := AIConsumptionLogEntry."Company Name";
                ProcessedForBillingText := Format(AIConsumptionLogEntry."Reporting State" = AIConsumptionLogEntry."Reporting State"::Completed);
                if AIConsumptionLogEntry."Reporting State" = AIConsumptionLogEntry."Reporting State"::Completed then
                    CreditsText := Format(AIConsumptionLogEntry."AI Credits");
                exit;
            end;

        if not UserAIConsumptionData.ReadPermission() then
            exit;

        UserAIConsumptionData.SetCurrentKey("Unique Id");
        UserAIConsumptionData.SetRange("Unique Id", Rec."Consumption Unique ID");
        if not UserAIConsumptionData.FindFirst() then
            exit;

        ConsumptionDateTimeValue := UserAIConsumptionData."Consumption DateTime";
        ActionsText := UserAIConsumptionData.Actions;
        CreditsText := Format(UserAIConsumptionData."Copilot Credits");
        ProcessedForBillingText := Format(UserAIConsumptionData."Processed For Billing");
        ConsumptionCompanyName := UserAIConsumptionData."Company Name";
    end;

    local procedure LoadFullDescription(): Text
    var
        AIConsumptionLogEntry: Record "AI Consumption Log Entry";
        UserAIConsumptionData: Record "User AI Consumption Data";
        DescriptionInStream: InStream;
    begin
        if AIConsumptionLogEntry.ReadPermission() then
            if AIConsumptionLogEntry.GetBySystemId(Rec.SystemId) then begin
                AIConsumptionLogEntry.CalcFields(Description);
                AIConsumptionLogEntry.Description.CreateInStream(DescriptionInStream, TextEncoding::UTF8);
                exit(ReadDescription(DescriptionInStream));
            end;

        if not UserAIConsumptionData.ReadPermission() then
            exit('');

        UserAIConsumptionData.SetCurrentKey("Unique Id");
        UserAIConsumptionData.SetRange("Unique Id", Rec."Consumption Unique ID");
        if not UserAIConsumptionData.FindFirst() then
            exit('');

        UserAIConsumptionData.CalcFields(Description);
        UserAIConsumptionData.Description.CreateInStream(DescriptionInStream, TextEncoding::UTF8);
        exit(ReadDescription(DescriptionInStream));
    end;

    local procedure ReadDescription(DescriptionInStream: InStream) DescriptionText: Text
    var
        DescriptionBuilder: TextBuilder;
        TextLine: Text;
    begin
        while not DescriptionInStream.EOS() do begin
            DescriptionInStream.ReadText(TextLine);
            if DescriptionBuilder.Length > 0 then
                DescriptionBuilder.Append('\');
            DescriptionBuilder.Append(TextLine);
        end;
        DescriptionText := DescriptionBuilder.ToText();
    end;
}
