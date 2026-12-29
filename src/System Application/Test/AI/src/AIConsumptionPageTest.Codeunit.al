// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace System.Test.AI;

using System.AI;
using System.Environment.Consumption;
using System.TestLibraries.Security.AccessControl;
using System.TestLibraries.Utilities;

codeunit 132693 "AI Consumption Page Test"
{
    // [FEATURE] [AI Consumption]
    Subtype = Test;
    TestPermissions = NonRestrictive;

    var
        Assert: Codeunit "Library Assert";
        PermissionsMock: Codeunit "Permissions Mock";
        NotificationMsg: Text;

    [Test]
    [Scope('OnPrem')]
    procedure OpenWithoutReadPermissionRaisesError()
    var
        AIConsumption: TestPage "AI Consumption";
    begin
        // [SCENARIO] A user who cannot read environment-wide AI consumption gets an explanation instead of an empty page.

        // [GIVEN] A user without read permission to the AI consumption summaries.
        PermissionsMock.Set('AI Consumption Test');

        // [WHEN] The user opens the AI consumption overview.
        asserterror AIConsumption.OpenView();

        // [THEN] The error names the permission set that grants access.
        Assert.ExpectedError('AI Consumption View');
    end;

    [Test]
    [HandlerFunctions('NotActiveNotificationHandler')]
    [Scope('OnPrem')]
    procedure OpenShowsAllCompaniesForCurrentMonth()
    var
        AIConsumptionSummary: Record "AI Consumption Summary";
        CopilotQuota: Codeunit "Copilot Quota";
        AIConsumption: TestPage "AI Consumption";
    begin
        // [SCENARIO] The overview opens on the current month for the whole environment and explains when the new consumption model is not active.

        // [GIVEN] The new AI consumption model is not active, as in the test environment.
        Assert.IsFalse(CopilotQuota.IsV2ConsumptionActive(), 'The test requires the previous AI consumption model.');
        NotificationMsg := '';

        // [WHEN] An administrator opens the AI consumption overview.
        AIConsumption.OpenView();

        // [THEN] A notification explains that the new consumption model is not active.
        Assert.AreNotEqual(0, StrPos(NotificationMsg, 'not active'), 'A notification must explain that the new AI consumption model is not active.');

        // [THEN] Consumption from all companies is shown.
        Assert.AreEqual('', AIConsumption.Filter.GetFilter("Company Name"), 'The overview must not be limited to a company.');

        // [THEN] The date filter covers the current month up to today.
        AIConsumptionSummary.SetRange("First Consumption DateTime", CreateDateTime(CalcDate('<-CM>', Today()), 0T), CreateDateTime(Today(), 235959.999T));
        Assert.AreEqual(AIConsumptionSummary.GetFilter("First Consumption DateTime"), AIConsumption.Filter.GetFilter("First Consumption DateTime"), 'The overview must open on the current month.');

        // [THEN] The total matches the AI credits within the filters.
        AIConsumptionSummary.CalcSums("AI Credits");
        Assert.AreEqual(AIConsumptionSummary."AI Credits", AIConsumption.TotalAICredits.AsDecimal(), 'The total must match the AI credits within the filters.');
        AIConsumption.Close();
    end;

    [Test]
    [HandlerFunctions('NotActiveNotificationHandler,CannotMoveBeyondCurrentMonthHandler')]
    [Scope('OnPrem')]
    procedure NextMonthDoesNotAdvancePartialCurrentMonth()
    var
        CopilotQuota: Codeunit "Copilot Quota";
        AIConsumption: TestPage "AI Consumption";
        FirstDayOfCurrentMonth: Date;
    begin
        // [SCENARIO] Even a partial range in the current month cannot advance to a future month.
        Assert.IsFalse(CopilotQuota.IsV2ConsumptionActive(), 'The test requires the previous AI consumption model.');
        FirstDayOfCurrentMonth := CalcDate('<-CM>', Today());
        AIConsumption.OpenView();
        AIConsumption.EndDateControl.SetValue(FirstDayOfCurrentMonth);

        AIConsumption.NextMonth.Invoke();

        AIConsumption.StartDateControl.AssertEquals(FirstDayOfCurrentMonth);
        AIConsumption.EndDateControl.AssertEquals(FirstDayOfCurrentMonth);
        AIConsumption.Close();
    end;

    [Test]
    [HandlerFunctions('NotActiveNotificationHandler,CannotMoveBeyondCurrentMonthHandler')]
    [Scope('OnPrem')]
    procedure NextMonthDoesNotAdvanceRangeEndingAtMonthEnd()
    var
        CopilotQuota: Codeunit "Copilot Quota";
        AIConsumption: TestPage "AI Consumption";
        FirstDayOfPreviousMonth: Date;
        LastDayOfCurrentMonth: Date;
    begin
        // [SCENARIO] A range that already reaches current month-end retains the existing next-month restriction.
        Assert.IsFalse(CopilotQuota.IsV2ConsumptionActive(), 'The test requires the previous AI consumption model.');
        FirstDayOfPreviousMonth := CalcDate('<-1M-CM>', Today());
        LastDayOfCurrentMonth := CalcDate('<CM>', Today());
        AIConsumption.OpenView();
        AIConsumption.StartDateControl.SetValue(FirstDayOfPreviousMonth);
        AIConsumption.EndDateControl.SetValue(LastDayOfCurrentMonth);

        AIConsumption.NextMonth.Invoke();

        AIConsumption.StartDateControl.AssertEquals(FirstDayOfPreviousMonth);
        AIConsumption.EndDateControl.AssertEquals(LastDayOfCurrentMonth);
        AIConsumption.Close();
    end;

    [Test]
    [HandlerFunctions('NotActiveNotificationHandler')]
    [Scope('OnPrem')]
    procedure NextMonthReturnsToCurrentMonth()
    var
        CopilotQuota: Codeunit "Copilot Quota";
        AIConsumption: TestPage "AI Consumption";
    begin
        // [SCENARIO] Advancing from the previous month still returns to the current month, capped at today.
        Assert.IsFalse(CopilotQuota.IsV2ConsumptionActive(), 'The test requires the previous AI consumption model.');
        AIConsumption.OpenView();
        AIConsumption.PreviousMonth.Invoke();

        AIConsumption.NextMonth.Invoke();

        AIConsumption.StartDateControl.AssertEquals(CalcDate('<-CM>', Today()));
        AIConsumption.EndDateControl.AssertEquals(Today());
        AIConsumption.Close();
    end;

    [MessageHandler]
    procedure CannotMoveBeyondCurrentMonthHandler(Message: Text[1024])
    begin
        Assert.ExpectedMessage('You cannot move the date range filter beyond the current month.', Message);
    end;

    [SendNotificationHandler]
    procedure NotActiveNotificationHandler(var Notification: Notification): Boolean
    begin
        NotificationMsg := Notification.Message();
    end;
}
