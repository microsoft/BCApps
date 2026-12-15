// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Test.ExpenseAgent;

using Microsoft.ExpenseAgent;
using Microsoft.Finance.SpendRequest;
using System.DateTime;

// [FEATURE] [Expense Agent] [Time Zones] [Per Diem]
codeunit 148377 "Expense Trip Time Zone Test"
{
    Subtype = Test;
    TestType = IntegrationTest;
    TestPermissions = Disabled;

    var
        Assert: Codeunit "Assert";
        ExpenseTripTimeZone: Codeunit "Expense Trip Time Zone";
        TokyoTimeZoneTxt: Label 'Tokyo Standard Time', Locked = true;
        CentralEuropeTimeZoneTxt: Label 'Romance Standard Time', Locked = true;
        EasternTimeZoneTxt: Label 'Eastern Standard Time', Locked = true;
        HawaiiTimeZoneTxt: Label 'Hawaiian Standard Time', Locked = true;
        AzoresTimeZoneTxt: Label 'Azores Standard Time', Locked = true;
        InvalidTimeZoneTxt: Label 'Not A Time Zone', Locked = true;
        PerDiemAmountErr: Label 'The per diem amount for %1 is wrong.', Comment = '%1 = Date';

    [Test]
    procedure BlankTimeZoneMeansUtc()
    var
        TripDateTime: DateTime;
    begin
        // [SCENARIO] A blank time zone interprets a trip date-time in UTC, whatever the time zone of the session is.
        // [GIVEN] A trip date-time of 1 March 23:30 UTC.
        TripDateTime := UtcDateTime('2027-03-01T23:30:00Z');

        // [WHEN] The date-time is converted with a blank time zone.
        // [THEN] The local date and time are the UTC date and time, and converting back gives the same date-time.
        Assert.AreEqual(20270301D, ExpenseTripTimeZone.GetLocalDate(TripDateTime, ''), 'A blank time zone must give the UTC date.');
        Assert.AreEqual(233000T, ExpenseTripTimeZone.GetLocalTime(TripDateTime, ''), 'A blank time zone must give the UTC time.');
        Assert.AreEqual(TripDateTime, ExpenseTripTimeZone.CreateUtcDateTime(20270301D, 233000T, ''), 'A blank time zone must create the UTC date-time.');
    end;

    [Test]
    procedure LocalDateAndTimeUseTripTimeZone()
    var
        TripDateTime: DateTime;
    begin
        // [SCENARIO] A trip date-time is converted to the local date and time of the trip time zone.
        // [GIVEN] A trip date-time of 1 March 23:30 UTC.
        TripDateTime := UtcDateTime('2027-03-01T23:30:00Z');

        // [WHEN] The date-time is converted to Tokyo time.
        // [THEN] The local date is 2 March, the local time is 08:30, and converting back gives the same date-time.
        Assert.AreEqual(20270302D, ExpenseTripTimeZone.GetLocalDate(TripDateTime, TokyoTimeZoneTxt), 'The local date in Tokyo is the next day.');
        Assert.AreEqual(083000T, ExpenseTripTimeZone.GetLocalTime(TripDateTime, TokyoTimeZoneTxt), 'The local time in Tokyo is 9 hours ahead of UTC.');
        Assert.AreEqual(TripDateTime, ExpenseTripTimeZone.CreateUtcDateTime(20270302D, 083000T, TokyoTimeZoneTxt), 'The local time in Tokyo must convert back to the same UTC date-time.');
    end;

    [Test]
    procedure LocalTimeFollowsDaylightSavingTime()
    begin
        // [SCENARIO] The conversion uses the UTC offset that is in effect at the date-time, before and after daylight saving time starts.
        // [GIVEN] Daylight saving time starts in Central Europe on 28 March 2027 at 02:00 local time.
        // [WHEN] Local times on 28 March are converted to and from UTC.
        // [THEN] The offset is one hour before the change and two hours after it.
        Assert.AreEqual(UtcDateTime('2027-03-28T00:30:00Z'), ExpenseTripTimeZone.CreateUtcDateTime(20270328D, 013000T, CentralEuropeTimeZoneTxt), 'Before the change the offset is one hour.');
        Assert.AreEqual(UtcDateTime('2027-03-28T10:00:00Z'), ExpenseTripTimeZone.CreateUtcDateTime(20270328D, 120000T, CentralEuropeTimeZoneTxt), 'After the change the offset is two hours.');
        Assert.AreEqual(UtcDateTime('2027-03-27T23:00:00Z'), ExpenseTripTimeZone.CreateUtcDateTime(20270328D, 000000T, CentralEuropeTimeZoneTxt), 'The local midnight before the change is 23:00 UTC.');
        Assert.AreEqual(235900T, ExpenseTripTimeZone.GetLocalTime(UtcDateTime('2027-03-28T21:59:00Z'), CentralEuropeTimeZoneTxt), 'After the change 21:59 UTC is 23:59 local time.');
    end;

    [Test]
    procedure SkippedLocalMidnightMovesToFirstLocalTimeOfTheDay()
    begin
        // [SCENARIO] A local midnight that daylight saving time skips moves to the first local time of the day.
        // [GIVEN] In the Azores the clocks go from 00:00 to 01:00 on 28 March 2027, so local midnight does not exist.
        // [WHEN] Local midnight on 28 March is converted to UTC.
        // [THEN] The result is 01:00 local time on 28 March, which is 01:00 UTC.
        Assert.AreEqual(UtcDateTime('2027-03-28T01:00:00Z'), ExpenseTripTimeZone.CreateUtcDateTime(20270328D, 000000T, AzoresTimeZoneTxt), 'A skipped midnight must move to the first local time of the day.');
    end;

    [Test]
    procedure SkippedLocalTimeMovesForwardByTheGap()
    begin
        // [SCENARIO] A local time that daylight saving time skips moves forward by the length of the gap.
        // [GIVEN] In Central Europe the clocks go from 02:00 to 03:00 on 28 March 2027.
        // [WHEN] 02:30 local time on 28 March is converted to UTC.
        // [THEN] The result is 03:30 local time, which is 01:30 UTC.
        Assert.AreEqual(UtcDateTime('2027-03-28T01:30:00Z'), ExpenseTripTimeZone.CreateUtcDateTime(20270328D, 023000T, CentralEuropeTimeZoneTxt), 'A skipped local time must move forward by the gap.');
    end;

    [Test]
    procedure RepeatedLocalTimeUsesFirstOccurrence()
    begin
        // [SCENARIO] A local time that occurs twice when the clocks go back uses its first occurrence.
        // [GIVEN] In Central Europe the clocks go from 03:00 back to 02:00 on 31 October 2027.
        // [WHEN] 02:30 local time on 31 October is converted to UTC.
        // [THEN] The result is the first 02:30, which is 00:30 UTC.
        Assert.AreEqual(UtcDateTime('2027-10-31T00:30:00Z'), ExpenseTripTimeZone.CreateUtcDateTime(20271031D, 023000T, CentralEuropeTimeZoneTxt), 'A repeated local time must use its first occurrence.');
    end;

    [Test]
    procedure TripEndDateUsesStartTimeZoneWhenEndTimeZoneIsBlank()
    begin
        // [SCENARIO] When the end time zone is blank, the trip end date is the local date in the start time zone.
        // [GIVEN] A trip in Tokyo that ends on 2 March 20:00 UTC, and the end time zone is blank.
        // [WHEN] The trip end date is calculated.
        // [THEN] The end date is the local date in Tokyo, 3 March.
        Assert.AreEqual(
            20270303D,
            ExpenseTripTimeZone.GetTripEndDate(UtcDateTime('2027-03-01T10:00:00Z'), UtcDateTime('2027-03-02T20:00:00Z'), TokyoTimeZoneTxt, ''),
            'A blank end time zone must use the start time zone.');
    end;

    [Test]
    procedure TripEndDateIsNotBeforeStartDate()
    begin
        // [SCENARIO] The trip end date is never before the trip start date, even when the end time zone is behind the start time zone.
        // [GIVEN] A flight from Tokyo to Hawaii that lands on an earlier local date than it left.
        // [WHEN] The trip end date is calculated.
        // [THEN] The end date is the start date.
        Assert.AreEqual(
            20270302D,
            ExpenseTripTimeZone.GetTripEndDate(UtcDateTime('2027-03-01T23:00:00Z'), UtcDateTime('2027-03-02T02:00:00Z'), TokyoTimeZoneTxt, HawaiiTimeZoneTxt),
            'The trip must not end before it starts.');
    end;

    [Test]
    procedure FullCalendarDayUsesLocalDaysOfStartTimeZone()
    var
        ExpensePerDiemCalculation: Codeunit "Expense Per Diem Calculation";
        TripStart: DateTime;
        TripEnd: DateTime;
    begin
        // [SCENARIO] Full Calendar Day counts the local calendar days of the trip time zone, not the UTC days.
        // [GIVEN] Full Calendar Day calculation with 50 % for partial days.
        SetupPerDiemCalculation(ExpensePerDiemCalculation, "Exp. Full Per Diem Calculation"::"Full Calendar Day", "Expense Partial Day Rules"::"Flat Percentage Of Full Rate", 50, 0, 0);

        // [GIVEN] A trip in Tokyo from 2 March 08:30 to 3 March 18:00 local time, which starts on 1 March in UTC.
        TripStart := UtcDateTime('2027-03-01T23:30:00Z');
        TripEnd := UtcDateTime('2027-03-03T09:00:00Z');

        // [WHEN] The per diem is calculated for 2 and 3 March.
        // [THEN] 2 March is the partial first day and 3 March is the partial last day.
        Assert.AreEqual(50, ExpensePerDiemCalculation.CalculatePerDiemForSingleDay(20270302D, 100, TripStart, TripEnd, TokyoTimeZoneTxt, ''), StrSubstNo(PerDiemAmountErr, 20270302D));
        Assert.AreEqual(50, ExpensePerDiemCalculation.CalculatePerDiemForSingleDay(20270303D, 100, TripStart, TripEnd, TokyoTimeZoneTxt, ''), StrSubstNo(PerDiemAmountErr, 20270303D));
    end;

    [Test]
    procedure FullCalendarDayIsFullOnDaylightSavingTimeChange()
    var
        ExpensePerDiemCalculation: Codeunit "Expense Per Diem Calculation";
    begin
        // [SCENARIO] A trip from local midnight to 23:59 is a full calendar day, also on the day daylight saving time starts.
        // [GIVEN] Full Calendar Day calculation with 50 % for partial days.
        SetupPerDiemCalculation(ExpensePerDiemCalculation, "Exp. Full Per Diem Calculation"::"Full Calendar Day", "Expense Partial Day Rules"::"Flat Percentage Of Full Rate", 50, 0, 0);

        // [GIVEN] A trip in Central Europe on 28 March 2027 from 00:00 (UTC+1) to 23:59 (UTC+2).
        // [WHEN] The per diem is calculated for 28 March.
        // [THEN] The full daily rate is paid.
        Assert.AreEqual(
            100,
            ExpensePerDiemCalculation.CalculatePerDiemForSingleDay(
                20270328D, 100, UtcDateTime('2027-03-27T23:00:00Z'), UtcDateTime('2027-03-28T21:59:00Z'), CentralEuropeTimeZoneTxt, ''),
            StrSubstNo(PerDiemAmountErr, 20270328D));
    end;

    [Test]
    procedure FullCalendarDayMeasuresFirstAndLastDayInTheirTimeZones()
    var
        ExpensePerDiemCalculation: Codeunit "Expense Per Diem Calculation";
        TripStart: DateTime;
        TripEnd: DateTime;
    begin
        // [SCENARIO] The first day lasts until the local midnight where the trip starts, and the last day starts at the local midnight where the trip ends.
        // [GIVEN] Partial days need at least 17 hours.
        SetupPerDiemCalculation(ExpensePerDiemCalculation, "Exp. Full Per Diem Calculation"::"Full Calendar Day", "Expense Partial Day Rules"::"Flat Percentage Of Full Rate", 50, 0, 17);

        // [GIVEN] A trip that starts in Paris on 1 June at 08:00 (UTC+2) and ends in New York on 2 June at 16:00 (UTC-4).
        TripStart := UtcDateTime('2027-06-01T06:00:00Z');
        TripEnd := UtcDateTime('2027-06-02T20:00:00Z');

        // [WHEN] The per diem is calculated for 1 and 2 June.
        // [THEN] Both days are 16 hours long and get no per diem. In UTC they would be 18 and 20 hours long.
        Assert.AreEqual(0, ExpensePerDiemCalculation.CalculatePerDiemForSingleDay(20270601D, 100, TripStart, TripEnd, CentralEuropeTimeZoneTxt, EasternTimeZoneTxt), StrSubstNo(PerDiemAmountErr, 20270601D));
        Assert.AreEqual(0, ExpensePerDiemCalculation.CalculatePerDiemForSingleDay(20270602D, 100, TripStart, TripEnd, CentralEuropeTimeZoneTxt, EasternTimeZoneTxt), StrSubstNo(PerDiemAmountErr, 20270602D));
    end;

    [Test]
    procedure RollingPeriodBelongsToLocalStartDate()
    var
        ExpensePerDiemCalculation: Codeunit "Expense Per Diem Calculation";
        TripStart: DateTime;
        TripEnd: DateTime;
    begin
        // [SCENARIO] A 24-hour rolling period belongs to the local date in the start time zone where it starts.
        // [GIVEN] 24-hour Rolling Period calculation based on eligible hours.
        SetupPerDiemCalculation(ExpensePerDiemCalculation, "Exp. Full Per Diem Calculation"::"24-hour Rolling Period", "Expense Partial Day Rules"::"Based On Eligible Hours", 50, 20, 4);

        // [GIVEN] A 24-hour trip that starts in Tokyo on 2 March at 08:30 local time, which is 1 March in UTC.
        TripStart := UtcDateTime('2027-03-01T23:30:00Z');
        TripEnd := UtcDateTime('2027-03-02T23:30:00Z');

        // [WHEN] The per diem is calculated for 1 and 2 March.
        // [THEN] The period belongs to 2 March.
        Assert.AreEqual(0, ExpensePerDiemCalculation.CalculatePerDiemForSingleDay(20270301D, 100, TripStart, TripEnd, TokyoTimeZoneTxt, ''), StrSubstNo(PerDiemAmountErr, 20270301D));
        Assert.AreEqual(100, ExpensePerDiemCalculation.CalculatePerDiemForSingleDay(20270302D, 100, TripStart, TripEnd, TokyoTimeZoneTxt, ''), StrSubstNo(PerDiemAmountErr, 20270302D));
    end;

    [Test]
    procedure OvernightStayIgnoresTripOnOneLocalDay()
    var
        ExpensePerDiemCalculation: Codeunit "Expense Per Diem Calculation";
        TripStart: DateTime;
        TripEnd: DateTime;
    begin
        // [SCENARIO] Overnight Stay pays nothing for a trip on one local day, even when the trip spans midnight in UTC.
        // [GIVEN] Overnight Stay calculation based on eligible hours.
        SetupPerDiemCalculation(ExpensePerDiemCalculation, "Exp. Full Per Diem Calculation"::"Overnight Stay", "Expense Partial Day Rules"::"Based On Eligible Hours", 50, 8, 4);

        // [GIVEN] A trip in Tokyo on 2 March from 08:00 to 19:00 local time, which spans 1 and 2 March in UTC.
        TripStart := UtcDateTime('2027-03-01T23:00:00Z');
        TripEnd := UtcDateTime('2027-03-02T10:00:00Z');

        // [WHEN] The per diem is calculated for 1 and 2 March.
        // [THEN] No per diem is paid.
        Assert.AreEqual(0, ExpensePerDiemCalculation.CalculatePerDiemForSingleDay(20270301D, 100, TripStart, TripEnd, TokyoTimeZoneTxt, ''), StrSubstNo(PerDiemAmountErr, 20270301D));
        Assert.AreEqual(0, ExpensePerDiemCalculation.CalculatePerDiemForSingleDay(20270302D, 100, TripStart, TripEnd, TokyoTimeZoneTxt, ''), StrSubstNo(PerDiemAmountErr, 20270302D));
    end;

    [Test]
    procedure FullCalendarDayIsLimitedToTheTrip()
    var
        ExpensePerDiemCalculation: Codeunit "Expense Per Diem Calculation";
        TripStart: DateTime;
        TripEnd: DateTime;
    begin
        // [SCENARIO] A local day counts only the hours of the trip, also when local midnight where the trip ends is before the trip starts.
        // [GIVEN] Full Calendar Day calculation where partial days need at least 12 hours.
        SetupPerDiemCalculation(ExpensePerDiemCalculation, "Exp. Full Per Diem Calculation"::"Full Calendar Day", "Expense Partial Day Rules"::"Flat Percentage Of Full Rate", 50, 0, 12);

        // [GIVEN] An 11-hour trip from Paris on 1 June at 22:00 (UTC+2) to Tokyo on 2 June at 16:00 (UTC+9).
        TripStart := UtcDateTime('2027-06-01T20:00:00Z');
        TripEnd := UtcDateTime('2027-06-02T07:00:00Z');

        // [WHEN] The per diem is calculated for 2 June.
        // [THEN] The day counts 11 hours, not the 16 hours since midnight in Tokyo, so no per diem is paid.
        Assert.AreEqual(0, ExpensePerDiemCalculation.CalculatePerDiemForSingleDay(20270602D, 100, TripStart, TripEnd, CentralEuropeTimeZoneTxt, TokyoTimeZoneTxt), StrSubstNo(PerDiemAmountErr, 20270602D));
    end;

    [Test]
    procedure RollingPeriodAfterWestboundArrivalIsIncluded()
    var
        ExpensePerDiemCalculation: Codeunit "Expense Per Diem Calculation";
        TripStart: DateTime;
        TripEnd: DateTime;
    begin
        // [SCENARIO] The per diem days include the start date of the last rolling period, also when a westbound trip ends on an earlier local date.
        // [GIVEN] 24-hour Rolling Period calculation with 50 % for at least 4 hours.
        SetupPerDiemCalculation(ExpensePerDiemCalculation, "Exp. Full Per Diem Calculation"::"24-hour Rolling Period", "Expense Partial Day Rules"::"Based On Eligible Hours", 50, 20, 4);

        // [GIVEN] A 28-hour trip from Tokyo on 2 March at 08:00 to Hawaii on 2 March at 17:00. The second period starts on 3 March in Tokyo.
        TripStart := UtcDateTime('2027-03-01T23:00:00Z');
        TripEnd := UtcDateTime('2027-03-03T03:00:00Z');

        // [WHEN] The per diem end date and the per diem for 2 and 3 March are calculated.
        // [THEN] The per diem days end on 3 March, and the trip pays 100 for 2 March and 50 for 3 March.
        Assert.AreEqual(20270303D, ExpensePerDiemCalculation.GetPerDiemEndDate(TripStart, TripEnd, TokyoTimeZoneTxt, HawaiiTimeZoneTxt), 'The per diem days must include the start date of the last period.');
        Assert.AreEqual(100, ExpensePerDiemCalculation.CalculatePerDiemForSingleDay(20270302D, 100, TripStart, TripEnd, TokyoTimeZoneTxt, HawaiiTimeZoneTxt), StrSubstNo(PerDiemAmountErr, 20270302D));
        Assert.AreEqual(50, ExpensePerDiemCalculation.CalculatePerDiemForSingleDay(20270303D, 100, TripStart, TripEnd, TokyoTimeZoneTxt, HawaiiTimeZoneTxt), StrSubstNo(PerDiemAmountErr, 20270303D));
    end;

    [Test]
    procedure RollingPeriodsStartingOnSameLocalDateAreAdded()
    var
        ExpensePerDiemCalculation: Codeunit "Expense Per Diem Calculation";
        TripStart: DateTime;
        TripEnd: DateTime;
    begin
        // [SCENARIO] When the clocks go back, two rolling periods can start on the same local date, and both are paid.
        // [GIVEN] 24-hour Rolling Period calculation.
        SetupPerDiemCalculation(ExpensePerDiemCalculation, "Exp. Full Per Diem Calculation"::"24-hour Rolling Period", "Expense Partial Day Rules"::"Based On Eligible Hours", 50, 20, 4);

        // [GIVEN] A 48-hour trip in Central Europe from 31 October 2027 at 00:30 (UTC+2). The second period starts on 31 October at 23:30 (UTC+1).
        TripStart := UtcDateTime('2027-10-30T22:30:00Z');
        TripEnd := UtcDateTime('2027-11-01T22:30:00Z');

        // [WHEN] The per diem is calculated for 31 October and 1 November.
        // [THEN] 31 October gets both periods, and 1 November gets none.
        Assert.AreEqual(200, ExpensePerDiemCalculation.CalculatePerDiemForSingleDay(20271031D, 100, TripStart, TripEnd, CentralEuropeTimeZoneTxt, ''), StrSubstNo(PerDiemAmountErr, 20271031D));
        Assert.AreEqual(0, ExpensePerDiemCalculation.CalculatePerDiemForSingleDay(20271101D, 100, TripStart, TripEnd, CentralEuropeTimeZoneTxt, ''), StrSubstNo(PerDiemAmountErr, 20271101D));
    end;

    [Test]
    procedure OvernightStayPeriodsStartingOnSameLocalDateAreAdded()
    var
        ExpensePerDiemCalculation: Codeunit "Expense Per Diem Calculation";
        TripStart: DateTime;
        TripEnd: DateTime;
    begin
        // [SCENARIO] With Overnight Stay, when the clocks go back, two periods can start on the same local date, and both are paid.
        // [GIVEN] Overnight Stay calculation.
        SetupPerDiemCalculation(ExpensePerDiemCalculation, "Exp. Full Per Diem Calculation"::"Overnight Stay", "Expense Partial Day Rules"::"Based On Eligible Hours", 50, 8, 4);

        // [GIVEN] A 48-hour trip in Central Europe from 31 October 2027 at 00:30 (UTC+2). The second period starts on 31 October at 23:30 (UTC+1).
        TripStart := UtcDateTime('2027-10-30T22:30:00Z');
        TripEnd := UtcDateTime('2027-11-01T22:30:00Z');

        // [WHEN] The per diem is calculated for 31 October.
        // [THEN] 31 October gets both periods.
        Assert.AreEqual(200, ExpensePerDiemCalculation.CalculatePerDiemForSingleDay(20271031D, 100, TripStart, TripEnd, CentralEuropeTimeZoneTxt, ''), StrSubstNo(PerDiemAmountErr, 20271031D));
    end;

    [Test]
    procedure InvalidTimeZoneIsRejected()
    var
        SpendRequest: Record "Spend Request";
    begin
        // [SCENARIO] A time zone that is not a Windows time zone ID cannot be entered on a travel request.
        // [GIVEN] A travel request.
        // [WHEN] The start time zone is set to a value that is not a time zone ID.
        asserterror SpendRequest.Validate("Start Time Zone", InvalidTimeZoneTxt);

        // [THEN] An error is raised because no time zone matches the value.
        Assert.ExpectedErrorCannotFind(Database::"Time Zone");
    end;

    [Test]
    procedure BlankTimeZoneIsAllowed()
    var
        SpendRequest: Record "Spend Request";
    begin
        // [SCENARIO] A blank time zone can be entered on a travel request.
        // [GIVEN] A travel request.
        // [WHEN] The end time zone is set to blank.
        SpendRequest.Validate("End Time Zone", '');

        // [THEN] The blank time zone is kept.
        Assert.AreEqual('', SpendRequest."End Time Zone", 'A blank time zone must be allowed.');
    end;

    local procedure SetupPerDiemCalculation(var ExpensePerDiemCalculation: Codeunit "Expense Per Diem Calculation"; FullPerDiemCalculation: Enum "Exp. Full Per Diem Calculation"; PartialDayRules: Enum "Expense Partial Day Rules"; PercentageForPartialDay: Decimal; MinimumHoursForPerDiem: Decimal; MinimumHoursForPartialPerDiem: Decimal)
    var
        ExpenseAgentSetup: Record "Expense Agent Setup";
    begin
        ExpenseAgentSetup."Full Per-Diem Calculation" := FullPerDiemCalculation;
        ExpenseAgentSetup."Partial Day Rules" := PartialDayRules;
        ExpenseAgentSetup."Percentage For Partial Day" := PercentageForPartialDay;
        ExpenseAgentSetup."Minimum Hours for Per Diem" := MinimumHoursForPerDiem;
        ExpenseAgentSetup."Min Hours for Partial Per Diem" := MinimumHoursForPartialPerDiem;
        ExpensePerDiemCalculation.SetExpenseAgentSetup(ExpenseAgentSetup);
    end;

    local procedure UtcDateTime(IsoDateTime: Text): DateTime
    var
        Result: DateTime;
    begin
        Evaluate(Result, IsoDateTime, 9);
        exit(Result);
    end;
}
