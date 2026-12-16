// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace System.AI;

using System.Agents;
using System.Environment.Consumption;
using System.Security.AccessControl;

/// <summary>
/// Shows retained AI consumption summaries for the whole environment, including MCP, agents and other AI features, when the new AI consumption model is active.
/// </summary>
/// <remarks>
/// Consumption is shown across all companies and users, so the page requires the AI Consumption View permission set.
/// Summaries appear after reporting, which can take a few minutes, and are retained for a limited period.
/// Descriptions, prompts and usage details are not available.
/// </remarks>
page 7776 "AI Consumption"
{
    PageType = Worksheet;
    ApplicationArea = All;
    UsageCategory = Administration;
    SourceTable = "AI Consumption Summary";
    Caption = 'AI consumption overview';
    AdditionalSearchTerms = 'AI credits,Copilot credits,MCP consumption,agent consumption,AI usage,AI billing';
    AboutTitle = 'About AI consumption';
    AboutText = 'See the AI credits consumed in your environment by agents, MCP clients and other AI features, across all companies.';
    InherentEntitlements = X;
    InherentPermissions = X;
    Permissions = tabledata Agent = r,
                  tabledata User = r,
                  tabledata "User Property" = r;
    SourceTableView = sorting("First Consumption DateTime") order(descending);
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
                field(StartDateControl; StartDate)
                {
                    Caption = 'Start date';
                    ToolTip = 'Specifies the start date for filtering summaries by their first consumption.';

                    trigger OnValidate()
                    begin
                        UpdateDateRange(StartDate, EndDate);
                        CurrPage.Update(false);
                    end;
                }
                field(EndDateControl; EndDate)
                {
                    Caption = 'End date';
                    ToolTip = 'Specifies the end date for filtering summaries by their first consumption.';

                    trigger OnValidate()
                    begin
                        UpdateDateRange(StartDate, EndDate);
                        CurrPage.Update(false);
                    end;
                }
            }
            repeater(Entries)
            {
                Editable = false;
                field(FirstConsumption; Rec."First Consumption DateTime")
                {
                    Caption = 'First consumption';
                    ToolTip = 'Specifies the first consumption date and time. The whole summary is attributed to its first consumption.';
                }
                field(LastConsumption; Rec."Last Consumption DateTime")
                {
                    Caption = 'Last consumption';
                    ToolTip = 'Specifies the last consumption date and time in the summary.';
                }
                field(ResourceName; Rec."Resource Name")
                {
                    Caption = 'Resource';
                    ToolTip = 'Specifies the type of resource that consumed the credits, such as MCP or the type of the agent.';
                }
                field(CausedBy; CausedByTxt)
                {
                    Caption = 'Caused by';
                    ToolTip = 'Specifies the agent or user who performed the operation that consumed the credits.';
                }
                field(CreditSource; Rec."Credit Source")
                {
                    Caption = 'Credit source';
                    ToolTip = 'Specifies the source of the credits that cover the consumption, such as the monthly trial credits or billed credits.';
                }
                field(AICredits; Rec."AI Credits")
                {
                    AutoFormatType = 0;
                    DecimalPlaces = 0 : 2;
                    Caption = 'AI credits';
                    ToolTip = 'Specifies the AI credits in the retained consumption summary. Credits appear after reporting, which can take a few minutes.';
                }
                field(CompanyName; Rec."Company Name")
                {
                    Caption = 'Company';
                    ToolTip = 'Specifies the company in which the credits were consumed. The value is empty when the consumption had no company context.';
                }
                field(BilledUser; BilledUserTxt)
                {
                    Caption = 'Billed user';
                    ToolTip = 'Specifies the user to whom the consumption is attributed for billing. The value is empty when the consumption is not attributed to a user in this environment.';
                }
                field(AppName; Rec."App Name")
                {
                    Caption = 'App name';
                    ToolTip = 'Specifies the name of the app that performed the operation.';
                }
                field(AppPublisher; Rec."App Publisher")
                {
                    Caption = 'App publisher';
                    ToolTip = 'Specifies the publisher of the app that performed the operation.';
                }
                field(AgentTaskId; Rec."Agent Task Id")
                {
                    Caption = 'Agent task ID';
                    ToolTip = 'Specifies the ID of the agent task that consumed the credits.';
                    BlankZero = true;

                    trigger OnDrillDown()
                    begin
                        if Rec."Agent Task Id" = 0 then
                            exit;

                        OnDrillDownAgentTask(Rec."Agent Task Id");
                    end;
                }
                field(SessionId; Rec."Session Id")
                {
                    Caption = 'Session ID';
                    ToolTip = 'Specifies the ID of the session in which the credits were consumed.';
                    Visible = false;
                }
                field(InteractionId; Rec."Interaction Id")
                {
                    Caption = 'Interaction ID';
                    ToolTip = 'Specifies the ID of the interaction, such as an MCP request, in which the credits were consumed.';
                    Visible = false;
                }
            }
            group(TotalsFooter)
            {
                ShowCaption = false;
                Editable = false;

                grid(TotalsGrid)
                {
                    GridLayout = Columns;

                    group(DateRangeGroup)
                    {
                        ShowCaption = false;

                        field(DateRange; DateRangeTxt)
                        {
                            Caption = 'Date range';
                            Style = Strong;
                            ToolTip = 'Specifies the date range for the consumption summaries, attributed to their first consumption.';
                        }
                    }
                    group(TotalCreditsGroup)
                    {
                        ShowCaption = false;

                        field(TotalAICredits; TotalAICredits)
                        {
                            Caption = 'Total AI credits';
                            AutoFormatType = 0;
                            DecimalPlaces = 0 : 2;
                            ToolTip = 'Specifies the AI credits in the retained consumption summaries within the current filters. Totals can decrease as history expires.';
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
                Caption = 'Previous month';
                ToolTip = 'Move the date range filter to the previous month.';
                Image = PreviousSet;

                trigger OnAction()
                begin
                    StartDate := CalcDate('<-1M-CM>', StartDate);
                    UpdateDateRange(StartDate, CalcDate('<CM>', StartDate));
                    CurrPage.Update(false);
                end;
            }
            action(NextMonth)
            {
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
                Caption = 'Current month';
                ToolTip = 'Move the date range filter to the current month.';
                Image = Calendar;

                trigger OnAction()
                begin
                    SetCurrentMonthDateRange();
                    CurrPage.Update(false);
                end;
            }
        }
        area(Navigation)
        {
            action(AgentConsumption)
            {
                Caption = 'Agent consumption';
                ToolTip = 'View the AI consumption of the agents you have access to in the current company, per agent and agent task.';
                Image = Log;

                trigger OnAction()
                begin
                    OnOpenAgentConsumption();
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
                actionref(AgentConsumption_Promoted; AgentConsumption)
                {
                }
            }
        }
    }

    trigger OnOpenPage()
    var
        AgentUtilities: Codeunit "Agent Utilities";
    begin
        AgentUtilities.BlockPageFromBeingOpenedByAgent();

        if not Rec.ReadPermission() then
            Error(NoPermissionErr);

        SendNotActiveNotificationIfNeeded();
        SetCurrentMonthDateRange();
    end;

    trigger OnAfterGetRecord()
    begin
        CausedByTxt := GetCausedBy(Rec."Executing User Security Id");
        BilledUserTxt := GetBilledUser(Rec."Consumption Entra Principal Id");
    end;

    trigger OnAfterGetCurrRecord()
    begin
        UpdateTotals();
    end;

    local procedure SetCurrentMonthDateRange()
    begin
        UpdateDateRange(CalcDate(StartDateTok, Today()), Today());
    end;

    local procedure UpdateDateRange(NewStartDate: Date; NewEndDate: Date)
    begin
        StartDate := NewStartDate;
        EndDate := NewEndDate;

        if (StartDate = 0D) and (EndDate = 0D) then begin
            Rec.SetRange("First Consumption DateTime");
            DateRangeTxt := EverythingTxt;
            exit;
        end;

        Rec.SetRange("First Consumption DateTime", CreateDateTime(StartDate, 0T), CreateDateTime(EndDate, 235959.999T));
        DateRangeTxt := Format(StartDate) + ' - ' + Format(EndDate);
    end;

    /// <summary>
    /// Totals follow all filters the user sets on the page and are only recalculated when the filters change.
    /// </summary>
    local procedure UpdateTotals()
    var
        AIConsumptionSummary: Record "AI Consumption Summary";
    begin
        if Rec.GetView() = TotalsView then
            exit;

        TotalsView := Rec.GetView();
        AIConsumptionSummary.Copy(Rec);
        AIConsumptionSummary.CalcSums("AI Credits");
        TotalAICredits := AIConsumptionSummary."AI Credits";
    end;

    /// <summary>
    /// Resolves the executing user to the agent display name, then to the user name. Users that no longer exist are shown by their security ID.
    /// </summary>
    local procedure GetCausedBy(ExecutingUserSecurityId: Guid): Text
    var
        Agent: Record Agent;
        User: Record User;
        Name: Text;
    begin
        if IsNullGuid(ExecutingUserSecurityId) then
            exit('');

        if CausedByCache.Get(ExecutingUserSecurityId, Name) then
            exit(Name);

        if Agent.Get(ExecutingUserSecurityId) then
            Name := Agent."Display Name";

        if Name = '' then
            if User.Get(ExecutingUserSecurityId) then
                Name := User."User Name";

        if Name = '' then
            Name := Format(ExecutingUserSecurityId, 0, 4);

        CausedByCache.Add(ExecutingUserSecurityId, Name);
        exit(Name);
    end;

    /// <summary>
    /// Resolves the billed Microsoft Entra principal to a user in this environment.
    /// </summary>
    local procedure GetBilledUser(EntraPrincipalId: Guid): Text
    var
        User: Record User;
        UserProperty: Record "User Property";
        Name: Text;
    begin
        if IsNullGuid(EntraPrincipalId) then
            exit('');

        if BilledUserCache.Get(EntraPrincipalId, Name) then
            exit(Name);

        UserProperty.SetFilter("Authentication Object ID", '%1', '@' + Format(EntraPrincipalId, 0, 4));
        if UserProperty.FindFirst() then
            if User.Get(UserProperty."User Security ID") then
                Name := User."User Name";

        BilledUserCache.Add(EntraPrincipalId, Name);
        exit(Name);
    end;

    local procedure SendNotActiveNotificationIfNeeded()
    var
        CopilotQuota: Codeunit "Copilot Quota";
        NotActiveNotification: Notification;
    begin
        NotActiveNotification.Id := NotActiveNotificationIdTok;
        NotActiveNotification.Recall();

        if CopilotQuota.IsV2ConsumptionActive() then
            exit;

        NotActiveNotification.Message := NotActiveMsg;
        NotActiveNotification.Scope := NotificationScope::LocalScope;
        NotActiveNotification.Send();
    end;

    /// <summary>
    /// Raised when the user drills down on an agent task. The Agent module opens the task.
    /// </summary>
    [InternalEvent(false)]
    local procedure OnDrillDownAgentTask(AgentTaskId: BigInteger)
    begin
    end;

    /// <summary>
    /// Raised when the user opens the agent consumption overview. The Agent module opens the page.
    /// </summary>
    [InternalEvent(false)]
    local procedure OnOpenAgentConsumption()
    begin
    end;

    var
        CausedByCache: Dictionary of [Guid, Text];
        BilledUserCache: Dictionary of [Guid, Text];
        StartDate: Date;
        EndDate: Date;
        CausedByTxt: Text;
        BilledUserTxt: Text;
        DateRangeTxt: Text;
        TotalsView: Text;
        TotalAICredits: Decimal;
        StartDateTok: Label '<-CM>', Locked = true;
        NotActiveNotificationIdTok: Label '70cd290b-51ab-4475-8a4d-70f5c7a06d00', Locked = true;
        EverythingTxt: Label 'Everything';
        TheEndDateIsTodayMsg: Label 'The end date is already set to today. You cannot move the date range filter further.';
        NotActiveMsg: Label 'The new AI consumption model is not active for your environment yet, so no consumption is shown here. Consumption under the previous model is available on the Agent consumption overview page.';
        NoPermissionErr: Label 'You do not have permission to view AI consumption for the environment. Ask your administrator to assign you the AI Consumption View permission set.';
}
