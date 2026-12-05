// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace System.Agents;

using System.Agents.Troubleshooting;
using System.Environment.Consumption;

/// <summary>
/// This page is showing AI credit consumption per agent or per agent task when the new AI consumption model is active for the tenant.
/// </summary>
page 4302 "Agent AI Consumption"
{
    PageType = Worksheet;
    ApplicationArea = All;
    SourceTable = "AI Consumption Log Entry";
    Caption = 'Agent consumption overview';
    InherentEntitlements = X;
    InherentPermissions = X;
    Permissions = tabledata "AI Consumption Log Entry" = r,
                  tabledata "Agent Task" = r;
    SourceTableView = sorting("Reporting State", Id) order(descending);
    InsertAllowed = false;
    ModifyAllowed = false;
    DeleteAllowed = false;
    Extensible = false;

    layout
    {
        area(Content)
        {
            group(Filters)
            {
                ShowCaption = false;
                Visible = ShowFilters;
                field(StartDateControl; StartDate)
                {
                    ApplicationArea = All;
                    Caption = 'Start date';
                    ToolTip = 'Specifies the start date for filtering the consumption data.';

                    trigger OnValidate()
                    begin
                        UpdateDateRange(StartDate, EndDate);
                        CurrPage.Update(false);
                    end;
                }
                field(EndDateControl; EndDate)
                {
                    ApplicationArea = All;
                    Caption = 'End date';
                    ToolTip = 'Specifies the end date for filtering the consumption data.';

                    trigger OnValidate()
                    begin
                        UpdateDateRange(StartDate, EndDate);
                        CurrPage.Update(false);
                    end;
                }
            }
            repeater(GroupName)
            {
                Editable = false;
                field(ConsumptionDateTime; Rec."Consumption DateTime")
                {
                    Caption = 'Created at';
                    ToolTip = 'Specifies the date and time when the consumption was created.';
                }
                // TODO: Define the final caption for AI credits ("Copilot credits" or "AI credits").
                field(Credits; Rec."AI Credits")
                {
                    AutoFormatType = 0;
                    DecimalPlaces = 0 : 2;
                    Caption = 'Copilot credits';
                    ToolTip = 'Specifies the number of Copilot credits consumed. Credits are calculated when the consumption is reported, so the latest consumption can take a few minutes to show.';
                }
                field(CreditSource; Rec."Credit Source")
                {
                    Caption = 'Credit source';
                    ToolTip = 'Specifies the source of the credits that cover the consumption, such as the monthly trial or billed credits.';
                }
                field("Company Name"; Rec."Company Name")
                {
                    Visible = false;
                    Caption = 'Company name';
                    ToolTip = 'Specifies the name of the company in which the credits were consumed.';
                }
                field(ResourceName; Rec."Resource Name")
                {
                    Caption = 'Resource name';
                    ToolTip = 'Specifies the name of the resource that consumed the credits. This is typically the type of the agent that performed the operation.';
                }
                field(UserName; AgentDisplayName)
                {
                    Caption = 'User name';
                    ToolTip = 'Specifies the name of the user who performed the operation.';
                }
                field(Description; DescriptionTxt)
                {
                    Caption = 'Description';
                    ToolTip = 'Specifies the description of the operation.';
                }
                field(AppName; Rec."App Name")
                {
                    Caption = 'App name';
                    ToolTip = 'Specifies the name of the app that consumed the credits.';
                }
                field(AppPublisher; Rec."App Publisher")
                {
                    Caption = 'App publisher';
                    ToolTip = 'Specifies the publisher of the app that consumed the credits.';
                }
                field("Agent Task ID"; Rec."Agent Task Id")
                {
                    Caption = 'Agent task ID';
                    ToolTip = 'Specifies the ID of the agent task that consumed the credits.';
                    Enabled = not FilteredToTask;
                    ExtendedDatatype = Task;

                    trigger OnDrillDown()
                    begin
                        DrillDownToAgentTaskConsumption();
                    end;
                }
            }
            group(TotalsFooterOuterGroup)
            {
                Visible = TotalsVisible;
                ShowCaption = false;
                group(TotalsFooterGroup)
                {
                    ShowCaption = false;
                    Editable = false;

                    grid(TotalLinesGroup)
                    {
                        Caption = 'Entries';
                        GridLayout = Columns;

                        group(DescriptionGroup)
                        {
                            ShowCaption = false;

                            field(ConsumptionCaption; ConsumptionCaption)
                            {
                                Caption = 'Consumption overview for';
                                Editable = false;
                                Style = Strong;
                                ToolTip = 'Specifies for what the consumption data is displayed.';
                            }
                            group(DateRangeGroup)
                            {
                                ShowCaption = false;
                                Visible = not FilteredToTask;

                                field(DateRange; DateRangeTxt)
                                {
                                    Caption = 'Date range';
                                    Editable = false;
                                    ToolTip = 'Specifies the date range for the consumption data.';
                                }
                            }
                            group(TotalEntriesTaskGroup)
                            {
                                ShowCaption = false;
                                Visible = FilteredToTask;

                                field(TotalEntriesTask; TotalEntriesCount)
                                {
                                    Caption = 'Number of entries';
                                    Editable = false;
                                    ToolTip = 'Specifies the total number of entries.';
                                }
                            }
                        }
                        group(TotalCopilotCreditsGroup)
                        {
                            ShowCaption = false;
                            Visible = not FilteredToTask;

                            field(TotalEntries; TotalEntriesCount)
                            {
                                Caption = 'Number of entries';
                                Editable = false;
                                ToolTip = 'Specifies the total number of entries.';
                            }

                            field(TotalCopilotCredits; TotalEntriesCredits)
                            {
                                Caption = 'Total Copilot credits';
                                AutoFormatType = 0;
                                DecimalPlaces = 0 : 2;
                                Editable = false;
                                ToolTip = 'Specifies the total number of Copilot credits consumed.';
                            }
                        }
                        group(TotalTaskConsumedCreditsGroup)
                        {
                            ShowCaption = false;
                            field(TaskName; TaskNameTxt)
                            {
                                Caption = 'Task';
                                Editable = false;
                                ToolTip = 'Specifies the title of the agent task.';

                                trigger OnDrillDown()
                                begin
                                    DrillDownToAgentTask();
                                end;
                            }
                            group(TaskTotalCredits)
                            {
                                ShowCaption = false;

                                field(TotalTaskCredits; TotalTaskConsumedCredits)
                                {
                                    AutoFormatType = 0;
                                    DecimalPlaces = 0 : 2;
                                    Caption = 'Total task Copilot credits';
                                    Editable = false;
                                    ToolTip = 'Specifies the total number of Copilot credits consumed by the agent task.';

                                    trigger OnDrillDown()
                                    begin
                                        DrillDownToAgentTaskConsumption();
                                    end;
                                }
                            }
                        }
                    }
                }
            }
        }
    }
    actions
    {
        area(Processing)
        {
            action(PreviousMonth)
            {
                Visible = ShowFilters;
                ApplicationArea = All;
                Caption = 'Previous month';
                ToolTip = 'Move the date range filter to the previous month.';
                Image = PreviousSet;
                trigger OnAction()
                begin
                    StartDate := CalcDate('<-1M-CM>', StartDate);
                    EndDate := CalcDate('<CM>', StartDate);
                    UpdateDateRange(StartDate, EndDate);
                    Clear(TaskNameTxt);
                    Clear(TotalTaskConsumedCredits);
                    CurrPage.Update(false);
                end;
            }
            action(NextMonth)
            {
                Visible = ShowFilters;
                ApplicationArea = All;
                Caption = 'Next month';
                ToolTip = 'Move the date range filter to the next month.';
                Image = NextSet;
                trigger OnAction()
                begin
                    if EndDate >= CalcDate('<CM>', Today()) then begin
                        Message(TheEndDateIsTodayMsg);
                        exit;
                    end;

                    StartDate := CalcDate('<+1M-CM>', StartDate);
                    EndDate := CalcDate('<CM>', StartDate);
                    if EndDate > Today() then
                        EndDate := Today();

                    UpdateDateRange(StartDate, EndDate);
                    CurrPage.Update(false);
                end;
            }
            action(CurrentMonth)
            {
                Visible = ShowFilters;
                ApplicationArea = All;
                Caption = 'Current month';
                ToolTip = 'Move the date range filter to the current month.';
                Image = Calendar;

                trigger OnAction()
                begin
                    SetDateRangeFilters();
                    CurrPage.Update(false);
                end;
            }
        }
        area(Promoted)
        {
            group(Category_Process)
            {
                actionref(PreviousMonth_Promoted; PreviousMonth)
                {
                }
                actionref(NextMonth_Promoted; NextMonth)
                {
                }
                actionref(CurrentMonth_Promoted; CurrentMonth)
                {
                }
            }
        }
    }

    trigger OnOpenPage()
    begin
        ValidateAgentAccessControl();
        SetAccessFilters();
        SetDateRangeFilters();
    end;

    trigger OnAfterGetRecord()
    begin
        UpdateRowValues();
    end;

    trigger OnAfterGetCurrRecord()
    begin
        UpdateAgentTaskName();
        UpdateTheDescriptionAndTotalsVisibility();
        UpdateTotals();
    end;

    /// <summary>
    /// The table holds the consumption of all companies and all features, so the page is restricted
    /// to agent task entries of the current company and, for users who cannot configure all agents,
    /// to the agents the user can use. Only reported entries are shown, because the credits are calculated when the
    /// consumption is reported. The filters are set in a filter group that the user cannot change.
    /// </summary>
    local procedure SetAccessFilters()
    var
        AgentSystemPermissions: Codeunit "Agent System Permissions";
    begin
        Rec.FilterGroup(2);
        Rec.SetRange("Reporting State", Rec."Reporting State"::Completed);
        Rec.SetFilter("Agent Task Id", '<>0');
        Rec.SetRange("Company Name", CompanyName());
        if not AgentSystemPermissions.CurrentUserHasCanManageAllAgentsPermission() then
            Rec.SetFilter("Executing User Security Id", GetAccessibleAgentsFilter());
        Rec.FilterGroup(0);
    end;

    local procedure GetAccessibleAgentsFilter(): Text
    var
        Agent: Record Agent;
        AgentsFilter: TextBuilder;
    begin
        if Agent.FindSet() then
            repeat
                if Agent."Can Current User Use Agent" then begin
                    if AgentsFilter.Length() > 0 then
                        AgentsFilter.Append('|');
                    AgentsFilter.Append(Format(Agent."User Security ID"));
                end;
            until Agent.Next() = 0;

        // A new GUID never matches an agent, so no entries are shown when the user cannot use any agent.
        if AgentsFilter.Length() = 0 then
            exit(Format(CreateGuid()));

        exit(AgentsFilter.ToText());
    end;

    local procedure UpdateRowValues()
    var
        DescriptionInStream: InStream;
    begin
        Clear(DescriptionTxt);
        Rec.CalcFields(Description);
        Rec.Description.CreateInStream(DescriptionInStream, TextEncoding::UTF8);
        DescriptionInStream.ReadText(DescriptionTxt);
        AgentDisplayName := GetAgentDisplayName(Rec."Executing User Security Id");
    end;

    local procedure GetAgentDisplayName(AgentUserSecurityId: Guid): Text
    var
        Agent: Record Agent;
    begin
        if Agent.Get(AgentUserSecurityId) then
            exit(Agent."Display Name");

        exit('');
    end;

    local procedure UpdateAgentTaskName()
    var
        AgentTask: Record "Agent Task";
    begin
        Clear(TaskNameTxt);
        if Rec."Agent Task Id" = 0 then
            exit;

        if AgentTask.Get(Rec."Agent Task Id") then
            TaskNameTxt := StrSubstNo(AgentTaskNameTxt, Rec."Agent Task Id", AgentTask.Title)
        else
            TaskNameTxt := StrSubstNo(AgentTaskNameTxt, Rec."Agent Task Id", '');
    end;

    local procedure UpdateTotals()
    var
        AIConsumptionLogEntry: Record "AI Consumption Log Entry";
    begin
        if not TotalsVisible then
            exit;

        TotalEntriesCount := Rec.Count();
        AIConsumptionLogEntry.Copy(Rec);
        AIConsumptionLogEntry.CalcSums("AI Credits");
        TotalEntriesCredits := AIConsumptionLogEntry."AI Credits";

        AIConsumptionLogEntry.Copy(Rec);
        AIConsumptionLogEntry.SetRange("Agent Task Id", Rec."Agent Task Id");
        AIConsumptionLogEntry.CalcSums("AI Credits");
        TotalTaskConsumedCredits := AIConsumptionLogEntry."AI Credits";
    end;

    local procedure UpdateTheDescriptionAndTotalsVisibility()
    begin
        TotalsVisible := true;
        FilteredToTask := false;
        ShowFilters := true;

        if (Rec.GetFilter("Executing User Security Id") = '') and (Rec.GetFilter("Agent Task Id") = '') then begin
            ChangedDateRangeFilters := false;
            ConsumptionCaption := EverythingTok;
            TotalsVisible := false;
            FilteredToTask := false;
            exit;
        end;

        if Rec.GetFilter("Agent Task Id") <> '' then begin
            ConsumptionCaption := TaskNameTxt;
            FilteredToTask := true;
            ShowFilters := false;
            ClearDateRangeFilters();
            exit;
        end;

        if Rec.GetFilter("Executing User Security Id") <> '' then begin
            ConsumptionCaption := GetAgentDisplayName(Rec."Executing User Security Id");
            FilteredToTask := false;
            exit;
        end;
    end;

    local procedure SetDateRangeFilters()
    begin
        if ChangedDateRangeFilters then
            exit;

        if Rec.GetFilter("Agent Task Id") = '' then begin
            EndDate := Today();
            StartDate := CalcDate(StartDateTok, Today());
            UpdateDateRange(StartDate, EndDate);
            DateRangeTxt := Format(StartDate) + ' - ' + Format(EndDate);
        end;
    end;

    local procedure ClearDateRangeFilters()
    begin
        Rec.SetRange("Consumption DateTime");
        Clear(StartDate);
        Clear(EndDate);
    end;

    local procedure UpdateDateRange(NewStartDate: Date; NewEndDate: Date)
    begin
        StartDate := NewStartDate;
        EndDate := NewEndDate;

        Rec.SetRange("Consumption DateTime", CreateDateTime(StartDate, 0T), CreateDateTime(EndDate, 235959.999T));
    end;

    local procedure DrillDownToAgentTask()
    var
        AgentTaskLogEntry: Record "Agent Task Log Entry";
    begin
        AgentTaskLogEntry.SetRange("Task ID", Rec."Agent Task Id");
        Page.Run(Page::"Agent Task Log Entry List", AgentTaskLogEntry)
    end;

    local procedure DrillDownToAgentTaskConsumption()
    var
        AgentConsumptionOverview: Codeunit "Agent Consumption Overview";
    begin
        AgentConsumptionOverview.OpenAgentTaskConsumptionOverview(Rec."Agent Task Id");
    end;

    /// <summary>
    /// Validate the current user has access to the agent and task specified in the record filters.
    /// The goal is to avoid showing an empty page for the main known scenarios by raising an error.
    /// For more complex filters, or scenarios without filters, a notification is raised to explain
    /// that only data they have access to is reported.
    /// </summary>
    local procedure ValidateAgentAccessControl()
    var
        AgentTask: Record "Agent Task";
        AgentSystemPermissions: Codeunit "Agent System Permissions";
        AgentUserSecurityId: Guid;
        TaskId: BigInteger;
    begin
        RecallNonAdminDisclaimerNotification();

        if AgentSystemPermissions.CurrentUserHasCanManageAllAgentsPermission() then
            exit;

        // There is a filter on a specific agent user security, check that the user has access to this agent.
        if Rec.GetFilter("Executing User Security Id") <> '' then begin
            if Evaluate(AgentUserSecurityId, Rec.GetFilter("Executing User Security Id")) then
                if not AgentSystemPermissions.CurrentUserCanUseAgent(AgentUserSecurityId) then
                    Error(YouDoNotHaveAccessToTheAgentErr);
            exit;
        end;

        // There is a filter on a specific task ID, check that the user has access to this task.
        if Rec.GetFilter("Agent Task Id") <> '' then begin
            if Evaluate(TaskId, Rec.GetFilter("Agent Task Id")) then begin
                if not AgentTask.Get(TaskId) then
                    Error(YouDoNotHaveAccessToTheAgentErr);
                if not AgentSystemPermissions.CurrentUserCanUseAgent(AgentTask."Agent User Security ID") then
                    Error(YouDoNotHaveAccessToTheAgentErr);
            end;
            exit;
        end;

        // For cases with no filters or with complex filters, the user will see data for the agents they have access to.
        SendNonAdminDisclaimerNotification();
    end;

    local procedure RecallNonAdminDisclaimerNotification()
    var
        NonAdminNotification: Notification;
    begin
        NonAdminNotification.Id := GetNonAdminDisclaimerNotificationId();
        NonAdminNotification.Recall();
    end;

    local procedure SendNonAdminDisclaimerNotification()
    var
        AgentSystemPermissions: Codeunit "Agent System Permissions";
        NonAdminNotification: Notification;
    begin
        if AgentSystemPermissions.CurrentUserHasCanManageAllAgentsInAllCompaniesPermission() then
            exit;

        NonAdminNotification.Id := GetNonAdminDisclaimerNotificationId();
        NonAdminNotification.Message := NonAdminDisclaimerMsg;
        NonAdminNotification.Scope := NotificationScope::LocalScope;
        NonAdminNotification.Send();
    end;

    local procedure GetNonAdminDisclaimerNotificationId(): Text
    begin
        exit('9b45ed5e-1918-45f4-8404-c04a3da71f04');
    end;

    var
        ChangedDateRangeFilters: Boolean;
        StartDate: Date;
        EndDate: Date;
        DescriptionTxt: Text;
        AgentDisplayName: Text;
        TotalEntriesCount: Integer;
        TaskNameTxt: Text;
        FilteredToTask: Boolean;
        TotalEntriesCredits: Decimal;
        TotalTaskConsumedCredits: Decimal;
        ConsumptionCaption: Text;
        DateRangeTxt: Text;
        ShowFilters: Boolean;
        TotalsVisible: Boolean;
        EverythingTok: Label 'Everything';
        AgentTaskNameTxt: Label 'Task #%1 - %2', Comment = '%1 - ID of the agent task, %2 - Title of the agent task';
        TheEndDateIsTodayMsg: Label 'The end date is already set to today. You cannot move the date range filter further.';
        NonAdminDisclaimerMsg: Label 'Consumption data is limited to agents you have access to. To view data for all agents, contact a user with the Agent Admin role in all companies.';
        YouDoNotHaveAccessToTheAgentErr: Label 'You do not have permission to view consumption data for this agent.';
        StartDateTok: Label '<-CM>', Locked = true;
}
