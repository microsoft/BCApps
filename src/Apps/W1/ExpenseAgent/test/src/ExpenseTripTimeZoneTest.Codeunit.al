// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Test.ExpenseAgent;

using Microsoft.ExpenseAgent;
using Microsoft.Finance.SpendRequest;
using System.DateTime;

// [FEATURE] [Expense Agent] [Time Zones] [Per Diem]
// The daylight saving time tests use 2025, because the rules of past years no longer change.
codeunit 148377 "Expense Trip Time Zone Test"
{
    Subtype = Test;
    TestType = UnitTest;
    TestPermissions = Disabled;

    var
        Assert: Codeunit "Assert";
        ExpenseTripTimeZone: Codeunit "Expense Trip Time Zone";
        TokyoTimeZoneTxt: Label 'Tokyo Standard Time', Locked = true;
        CentralEuropeTimeZoneTxt: Label 'Romance Standard Time', Locked = true;
        EasternTimeZoneTxt: Label 'Eastern Standard Time', Locked = true;
        PacificTimeZoneTxt: Label 'Pacific Standard Time', Locked = true;
        HawaiiTimeZoneTxt: Label 'Hawaiian Standard Time', Locked = true;
        AzoresTimeZoneTxt: Label 'Azores Standard Time', Locked = true;
        LordHoweTimeZoneTxt: Label 'Lord Howe Standard Time', Locked = true;
        InvalidTimeZoneTxt: Label 'Not A Time Zone', Locked = true;
        PerDiemAmountErr: Label 'The per diem amount for %1 is wrong.', Comment = '%1 = Date';
        UnknownTimeZoneErr: Label 'The time zone %1 is not recognized.', Comment = '%1 = Time zone ID';

    [Test]
    procedure LocalDateAndTimeUseTripTimeZone()
    var
        TripDateTime: DateTime;
    begin
        // [SCENARIO] A trip date-time is converted to the local date and time of the trip time zone, and a blank time zone means UTC.
        // [GIVEN] A trip date-time of 1 March 23:30 UTC.
        TripDateTime := UtcDateTime('2025-03-01T23:30:00Z');

        // [WHEN] Trip date-times are converted to and from local time.
        // [THEN] In Tokyo the local date is 2 March at 08:30, and converting back gives the same date-time.
        Assert.AreEqual(20250302D, ExpenseTripTimeZone.GetLocalDate(TripDateTime, TokyoTimeZoneTxt), 'The local date in Tokyo is the next day.');
        Assert.AreEqual(083000T, ExpenseTripTimeZone.GetLocalTime(TripDateTime, TokyoTimeZoneTxt), 'The local time in Tokyo is 9 hours ahead of UTC.');
        Assert.AreEqual(TripDateTime, ExpenseTripTimeZone.CreateUtcDateTime(20250302D, 083000T, TokyoTimeZoneTxt), 'The local time in Tokyo must convert back to the same UTC date-time.');

        // [THEN] A blank time zone gives the UTC date and time, whatever the time zone of the session is.
        Assert.AreEqual(20250301D, ExpenseTripTimeZone.GetLocalDate(TripDateTime, ''), 'A blank time zone must give the UTC date.');
        Assert.AreEqual(233000T, ExpenseTripTimeZone.GetLocalTime(TripDateTime, ''), 'A blank time zone must give the UTC time.');
        Assert.AreEqual(TripDateTime, ExpenseTripTimeZone.CreateUtcDateTime(20250301D, 233000T, ''), 'A blank time zone must create the UTC date-time.');

        // [THEN] West of UTC, 1 March 00:30 UTC is 28 February 16:30 in Pacific time.
        Assert.AreEqual(20250228D, ExpenseTripTimeZone.GetLocalDate(UtcDateTime('2025-03-01T00:30:00Z'), PacificTimeZoneTxt), 'The local date in Pacific time is the previous day.');
        Assert.AreEqual(163000T, ExpenseTripTimeZone.GetLocalTime(UtcDateTime('2025-03-01T00:30:00Z'), PacificTimeZoneTxt), 'The local time in Pacific time is 8 hours behind UTC.');

        // [THEN] Empty values stay empty, and an empty time means midnight.
        Assert.AreEqual(0D, ExpenseTripTimeZone.GetLocalDate(0DT, TokyoTimeZoneTxt), 'An empty date-time must give an empty date.');
        Assert.AreEqual(0T, ExpenseTripTimeZone.GetLocalTime(0DT, TokyoTimeZoneTxt), 'An empty date-time must give an empty time.');
        Assert.AreEqual(0DT, ExpenseTripTimeZone.CreateUtcDateTime(0D, 083000T, TokyoTimeZoneTxt), 'An empty date must give an empty date-time.');
        Assert.AreEqual(UtcDateTime('2025-03-01T00:00:00Z'), ExpenseTripTimeZone.CreateUtcDateTime(20250301D, 0T, ''), 'An empty time must mean midnight.');

        // [THEN] Date-times before 1900 get the right local date.
        Assert.AreEqual(18991231D, ExpenseTripTimeZone.GetLocalDate(UtcDateTime('1899-12-31T23:00:00Z'), ''), 'A date before 1900 must not move to the next day.');
        Assert.AreEqual(230000T, ExpenseTripTimeZone.GetLocalTime(UtcDateTime('1899-12-31T23:00:00Z'), ''), 'A time before 1900 must be the time of the day.');
    end;

    [Test]
    procedure LocalTimeFollowsDaylightSavingTime()
    begin
        // [SCENARIO] The conversion uses the UTC offset that is in effect at the date-time, before and after daylight saving time starts.
        // [GIVEN] Daylight saving time starts in Central Europe on 30 March 2025 at 02:00 local time.
        // [WHEN] Local times on 30 March are converted to and from UTC.
        // [THEN] The offset is one hour before the change and two hours after it.
        Assert.AreEqual(UtcDateTime('2025-03-30T00:30:00Z'), ExpenseTripTimeZone.CreateUtcDateTime(20250330D, 013000T, CentralEuropeTimeZoneTxt), 'Before the change the offset is one hour.');
        Assert.AreEqual(UtcDateTime('2025-03-30T10:00:00Z'), ExpenseTripTimeZone.CreateUtcDateTime(20250330D, 120000T, CentralEuropeTimeZoneTxt), 'After the change the offset is two hours.');
        Assert.AreEqual(UtcDateTime('2025-03-29T23:00:00Z'), ExpenseTripTimeZone.CreateUtcDateTime(20250330D, 000000T, CentralEuropeTimeZoneTxt), 'The local midnight before the change is 23:00 UTC.');
        Assert.AreEqual(235900T, ExpenseTripTimeZone.GetLocalTime(UtcDateTime('2025-03-30T21:59:00Z'), CentralEuropeTimeZoneTxt), 'After the change 21:59 UTC is 23:59 local time.');
    end;

    [Test]
    procedure LocalTimeChangesAtTheUtcInstantOfTheChange()
    begin
        // [SCENARIO] The UTC offset is taken at the UTC instant, so the local time changes exactly when the clocks change.
        // [GIVEN] In Central Europe the clocks change at 01:00 UTC on 30 March 2025 (forward) and 26 October 2025 (back).
        // [WHEN] The UTC date-times one second before and at each change are converted to local time.
        // [THEN] The local time jumps forward by one hour in March and back by one hour in October.
        Assert.AreEqual(015959T, ExpenseTripTimeZone.GetLocalTime(UtcDateTime('2025-03-30T00:59:59Z'), CentralEuropeTimeZoneTxt), 'One second before the change in March the offset is one hour.');
        Assert.AreEqual(030000T, ExpenseTripTimeZone.GetLocalTime(UtcDateTime('2025-03-30T01:00:00Z'), CentralEuropeTimeZoneTxt), 'At the change in March the offset is two hours.');
        Assert.AreEqual(025959T, ExpenseTripTimeZone.GetLocalTime(UtcDateTime('2025-10-26T00:59:59Z'), CentralEuropeTimeZoneTxt), 'One second before the change in October the offset is two hours.');
        Assert.AreEqual(020000T, ExpenseTripTimeZone.GetLocalTime(UtcDateTime('2025-10-26T01:00:00Z'), CentralEuropeTimeZoneTxt), 'At the change in October the offset is one hour.');
    end;

    [Test]
    procedure SkippedLocalMidnightMovesToFirstLocalTimeOfTheDay()
    begin
        // [SCENARIO] A local midnight that daylight saving time skips moves to the first local time of the day.
        // [GIVEN] In the Azores the clocks go from 00:00 to 01:00 on 30 March 2025, so local midnight does not exist.
        // [WHEN] Local midnight on 30 March is converted to UTC.
        // [THEN] The result is 01:00 local time on 30 March, which is 01:00 UTC.
        Assert.AreEqual(UtcDateTime('2025-03-30T01:00:00Z'), ExpenseTripTimeZone.CreateUtcDateTime(20250330D, 000000T, AzoresTimeZoneTxt), 'A skipped midnight must move to the first local time of the day.');
    end;

    [Test]
    procedure SkippedLocalTimeMovesForwardByTheGap()
    begin
        // [SCENARIO] A local time that daylight saving time skips moves forward by the length of the gap, also when the gap is not one hour.
        // [GIVEN] In Central Europe the clocks go from 02:00 to 03:00 on 30 March 2025. On Lord Howe Island they go from 02:00 to 02:30 on 5 October 2025.
        // [WHEN] The skipped local times 02:30 in Central Europe and 02:15 on Lord Howe Island are converted to UTC.
        // [THEN] They move forward by one hour to 03:30 and by 30 minutes to 02:45.
        Assert.AreEqual(UtcDateTime('2025-03-30T01:30:00Z'), ExpenseTripTimeZone.CreateUtcDateTime(20250330D, 023000T, CentralEuropeTimeZoneTxt), 'A skipped local time must move forward by the gap.');
        Assert.AreEqual(UtcDateTime('2025-10-04T15:45:00Z'), ExpenseTripTimeZone.CreateUtcDateTime(20251005D, 021500T, LordHoweTimeZoneTxt), 'A skipped local time must move forward by a 30-minute gap.');
        Assert.AreEqual(024500T, ExpenseTripTimeZone.GetLocalTime(UtcDateTime('2025-10-04T15:45:00Z'), LordHoweTimeZoneTxt), 'After the 30-minute change the offset is 11 hours.');
    end;

    [Test]
    procedure RepeatedLocalTimeUsesFirstOccurrence()
    begin
        // [SCENARIO] A local time that occurs twice when the clocks go back uses its first occurrence.
        // [GIVEN] In Central Europe the clocks go from 03:00 back to 02:00 on 26 October 2025.
        // [WHEN] 02:30 local time on 26 October is converted to UTC.
        // [THEN] The result is the first 02:30, which is 00:30 UTC.
        Assert.AreEqual(UtcDateTime('2025-10-26T00:30:00Z'), ExpenseTripTimeZone.CreateUtcDateTime(20251026D, 023000T, CentralEuropeTimeZoneTxt), 'A repeated local time must use its first occurrence.');
    end;

    [Test]
    procedure TripEndDateUsesEndTimeZone()
    begin
        // [SCENARIO] The trip end date is the local date in the end time zone, or in the start time zone when the end time zone is blank.
        // [GIVEN] Trips that start in Tokyo on 1 March.
        // [WHEN] The trip end date is calculated.
        // [THEN] A trip that ends on 2 March 20:00 UTC with a blank end time zone ends on 3 March, the local date in Tokyo.
        Assert.AreEqual(
            20250303D,
            ExpenseTripTimeZone.GetTripEndDate(UtcDateTime('2025-03-01T10:00:00Z'), UtcDateTime('2025-03-02T20:00:00Z'), TokyoTimeZoneTxt, ''),
            'A blank end time zone must use the start time zone.');
        // [THEN] A trip that ends in Hawaii on 3 March 20:00 UTC ends on 3 March, the local date in Hawaii, not 4 March as in Tokyo.
        Assert.AreEqual(
            20250303D,
            ExpenseTripTimeZone.GetTripEndDate(UtcDateTime('2025-03-01T10:00:00Z'), UtcDateTime('2025-03-03T20:00:00Z'), TokyoTimeZoneTxt, HawaiiTimeZoneTxt),
            'The end date must be the local date in the end time zone.');
        // [THEN] A trip without an end has no end date.
        Assert.AreEqual(0D, ExpenseTripTimeZone.GetTripEndDate(UtcDateTime('2025-03-01T10:00:00Z'), 0DT, TokyoTimeZoneTxt, ''), 'A trip without an end must have no end date.');
    end;

    [Test]
    procedure TripEndDateIsNotBeforeStartDate()
    begin
        // [SCENARIO] The trip end date is never before the trip start date, even when the end time zone is behind the start time zone.
        // [GIVEN] A flight from Tokyo to Hawaii that lands on an earlier local date than it left.
        // [WHEN] The trip end date is calculated.
        // [THEN] The end date is the start date.
        Assert.AreEqual(
            20250302D,
            ExpenseTripTimeZone.GetTripEndDate(UtcDateTime('2025-03-01T23:00:00Z'), UtcDateTime('2025-03-02T02:00:00Z'), TokyoTimeZoneTxt, HawaiiTimeZoneTxt),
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
        TripStart := UtcDateTime('2025-03-01T23:30:00Z');
        TripEnd := UtcDateTime('2025-03-03T09:00:00Z');

        // [WHEN] The per diem is calculated for 2 and 3 March.
        // [THEN] 2 March is the partial first day and 3 March is the partial last day.
        Assert.AreEqual(50, ExpensePerDiemCalculation.CalculatePerDiemForSingleDay(20250302D, 100, TripStart, TripEnd, TokyoTimeZoneTxt, ''), StrSubstNo(PerDiemAmountErr, 20250302D));
        Assert.AreEqual(50, ExpensePerDiemCalculation.CalculatePerDiemForSingleDay(20250303D, 100, TripStart, TripEnd, TokyoTimeZoneTxt, ''), StrSubstNo(PerDiemAmountErr, 20250303D));
    end;

    [Test]
    procedure FullCalendarDayIsFullOnDaylightSavingTimeChange()
    var
        ExpensePerDiemCalculation: Codeunit "Expense Per Diem Calculation";
    begin
        // [SCENARIO] A trip from local midnight to 23:59 is a full calendar day, also on the day daylight saving time starts.
        // [GIVEN] Full Calendar Day calculation with 50 % for partial days.
        SetupPerDiemCalculation(ExpensePerDiemCalculation, "Exp. Full Per Diem Calculation"::"Full Calendar Day", "Expense Partial Day Rules"::"Flat Percentage Of Full Rate", 50, 0, 0);

        // [GIVEN] A trip in Central Europe on 30 March 2025 from 00:00 (UTC+1) to 23:59 (UTC+2).
        // [WHEN] The per diem is calculated for 30 March.
        // [THEN] The full daily rate is paid.
        Assert.AreEqual(
            100,
            ExpensePerDiemCalculation.CalculatePerDiemForSingleDay(
                20250330D, 100, UtcDateTime('2025-03-29T23:00:00Z'), UtcDateTime('2025-03-30T21:59:00Z'), CentralEuropeTimeZoneTxt, ''),
            StrSubstNo(PerDiemAmountErr, 20250330D));
    end;

    [Test]
    procedure FullCalendarDayStartingAtSkippedMidnightIsFull()
    var
        ExpensePerDiemCalculation: Codeunit "Expense Per Diem Calculation";
    begin
        // [SCENARIO] On a day where daylight saving time skips midnight, a trip that starts at the first local time of the day covers the full first day.
        // [GIVEN] Full Calendar Day calculation with 50 % for partial days.
        SetupPerDiemCalculation(ExpensePerDiemCalculation, "Exp. Full Per Diem Calculation"::"Full Calendar Day", "Expense Partial Day Rules"::"Flat Percentage Of Full Rate", 50, 0, 0);

        // [GIVEN] In the Azores the clocks go from 00:00 to 01:00 on 30 March 2025. A trip starts on 30 March at 01:00 and ends on 31 March at 23:59.
        // [WHEN] The per diem is calculated for 30 March.
        // [THEN] The full daily rate is paid.
        Assert.AreEqual(
            100,
            ExpensePerDiemCalculation.CalculatePerDiemForSingleDay(
                20250330D, 100, UtcDateTime('2025-03-30T01:00:00Z'), UtcDateTime('2025-03-31T23:59:00Z'), AzoresTimeZoneTxt, ''),
            StrSubstNo(PerDiemAmountErr, 20250330D));
    end;

    [Test]
    procedure FullCalendarDayEndingAfter2359IsFull()
    var
        ExpensePerDiemCalculation: Codeunit "Expense Per Diem Calculation";
    begin
        // [SCENARIO] A last day that ends at 23:59 or later, for example 23:59:59, is a full calendar day.
        // [GIVEN] Full Calendar Day calculation with 50 % for partial days.
        SetupPerDiemCalculation(ExpensePerDiemCalculation, "Exp. Full Per Diem Calculation"::"Full Calendar Day", "Expense Partial Day Rules"::"Flat Percentage Of Full Rate", 50, 0, 0);

        // [GIVEN] A trip in Tokyo from 1 March 00:00 to 2 March 23:59:59 local time.
        // [WHEN] The per diem is calculated for 2 March.
        // [THEN] The full daily rate is paid.
        Assert.AreEqual(
            100,
            ExpensePerDiemCalculation.CalculatePerDiemForSingleDay(
                20250302D, 100, UtcDateTime('2025-02-28T15:00:00Z'), UtcDateTime('2025-03-02T14:59:59Z'), TokyoTimeZoneTxt, ''),
            StrSubstNo(PerDiemAmountErr, 20250302D));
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
        TripStart := UtcDateTime('2025-06-01T06:00:00Z');
        TripEnd := UtcDateTime('2025-06-02T20:00:00Z');

        // [WHEN] The per diem is calculated for 1 and 2 June.
        // [THEN] Both days are 16 hours long and get no per diem. In UTC they would be 18 and 20 hours long.
        Assert.AreEqual(0, ExpensePerDiemCalculation.CalculatePerDiemForSingleDay(20250601D, 100, TripStart, TripEnd, CentralEuropeTimeZoneTxt, EasternTimeZoneTxt), StrSubstNo(PerDiemAmountErr, 20250601D));
        Assert.AreEqual(0, ExpensePerDiemCalculation.CalculatePerDiemForSingleDay(20250602D, 100, TripStart, TripEnd, CentralEuropeTimeZoneTxt, EasternTimeZoneTxt), StrSubstNo(PerDiemAmountErr, 20250602D));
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
        TripStart := UtcDateTime('2025-03-01T23:30:00Z');
        TripEnd := UtcDateTime('2025-03-02T23:30:00Z');

        // [WHEN] The per diem is calculated for 1 and 2 March.
        // [THEN] The period belongs to 2 March.
        Assert.AreEqual(0, ExpensePerDiemCalculation.CalculatePerDiemForSingleDay(20250301D, 100, TripStart, TripEnd, TokyoTimeZoneTxt, ''), StrSubstNo(PerDiemAmountErr, 20250301D));
        Assert.AreEqual(100, ExpensePerDiemCalculation.CalculatePerDiemForSingleDay(20250302D, 100, TripStart, TripEnd, TokyoTimeZoneTxt, ''), StrSubstNo(PerDiemAmountErr, 20250302D));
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
        TripStart := UtcDateTime('2025-03-01T23:00:00Z');
        TripEnd := UtcDateTime('2025-03-02T10:00:00Z');

        // [WHEN] The per diem is calculated for 1 and 2 March.
        // [THEN] No per diem is paid.
        Assert.AreEqual(0, ExpensePerDiemCalculation.CalculatePerDiemForSingleDay(20250301D, 100, TripStart, TripEnd, TokyoTimeZoneTxt, ''), StrSubstNo(PerDiemAmountErr, 20250301D));
        Assert.AreEqual(0, ExpensePerDiemCalculation.CalculatePerDiemForSingleDay(20250302D, 100, TripStart, TripEnd, TokyoTimeZoneTxt, ''), StrSubstNo(PerDiemAmountErr, 20250302D));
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
        TripStart := UtcDateTime('2025-06-01T20:00:00Z');
        TripEnd := UtcDateTime('2025-06-02T07:00:00Z');

        // [WHEN] The per diem is calculated for 2 June.
        // [THEN] The day counts 11 hours, not the 16 hours since midnight in Tokyo, so no per diem is paid.
        Assert.AreEqual(0, ExpensePerDiemCalculation.CalculatePerDiemForSingleDay(20250602D, 100, TripStart, TripEnd, CentralEuropeTimeZoneTxt, TokyoTimeZoneTxt), StrSubstNo(PerDiemAmountErr, 20250602D));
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
        TripStart := UtcDateTime('2025-03-01T23:00:00Z');
        TripEnd := UtcDateTime('2025-03-03T03:00:00Z');

        // [WHEN] The per diem end date and the per diem for 2 and 3 March are calculated.
        // [THEN] The per diem days end on 3 March, and the trip pays 100 for 2 March and 50 for 3 March.
        Assert.AreEqual(20250303D, ExpensePerDiemCalculation.GetPerDiemEndDate(TripStart, TripEnd, TokyoTimeZoneTxt, HawaiiTimeZoneTxt), 'The per diem days must include the start date of the last period.');
        Assert.AreEqual(100, ExpensePerDiemCalculation.CalculatePerDiemForSingleDay(20250302D, 100, TripStart, TripEnd, TokyoTimeZoneTxt, HawaiiTimeZoneTxt), StrSubstNo(PerDiemAmountErr, 20250302D));
        Assert.AreEqual(50, ExpensePerDiemCalculation.CalculatePerDiemForSingleDay(20250303D, 100, TripStart, TripEnd, TokyoTimeZoneTxt, HawaiiTimeZoneTxt), StrSubstNo(PerDiemAmountErr, 20250303D));
    end;

    [Test]
    procedure RollingPeriodsStartingOnSameLocalDateAreAdded()
    var
        ExpensePerDiemCalculation: Codeunit "Expense Per Diem Calculation";
        TripStart: DateTime;
        TripEnd: DateTime;
    begin
        // [SCENARIO] When the clocks go back, two rolling periods can start on the same local date, and both are paid.
        // Overnight Stay uses the same rolling periods.
        // [GIVEN] 24-hour Rolling Period calculation.
        SetupPerDiemCalculation(ExpensePerDiemCalculation, "Exp. Full Per Diem Calculation"::"24-hour Rolling Period", "Expense Partial Day Rules"::"Based On Eligible Hours", 50, 20, 4);

        // [GIVEN] A 48-hour trip in Central Europe from 26 October 2025 at 00:30 (UTC+2). The second period starts on 26 October at 23:30 (UTC+1).
        TripStart := UtcDateTime('2025-10-25T22:30:00Z');
        TripEnd := UtcDateTime('2025-10-27T22:30:00Z');

        // [WHEN] The per diem is calculated for 26 and 27 October.
        // [THEN] 26 October gets both periods, and 27 October gets none.
        Assert.AreEqual(200, ExpensePerDiemCalculation.CalculatePerDiemForSingleDay(20251026D, 100, TripStart, TripEnd, CentralEuropeTimeZoneTxt, ''), StrSubstNo(PerDiemAmountErr, 20251026D));
        Assert.AreEqual(0, ExpensePerDiemCalculation.CalculatePerDiemForSingleDay(20251027D, 100, TripStart, TripEnd, CentralEuropeTimeZoneTxt, ''), StrSubstNo(PerDiemAmountErr, 20251027D));
    end;

    [Test]
    procedure TimeZoneValidationAllowsBlankAndRejectsUnknownIds()
    var
        SpendRequest: Record "Spend Request";
    begin
        // [SCENARIO] A travel request accepts a blank time zone and rejects a value that is not a Windows time zone ID.
        // [GIVEN] A travel request.
        // [WHEN] The end time zone is set to blank and the start time zone to a value that is not a time zone ID.
        SpendRequest.Validate("End Time Zone", '');
        asserterror SpendRequest.Validate("Start Time Zone", InvalidTimeZoneTxt);

        // [THEN] The blank time zone is kept, and the unknown value is rejected because no time zone matches it.
        Assert.ExpectedErrorCannotFind(Database::"Time Zone");
        Assert.AreEqual('', SpendRequest."End Time Zone", 'A blank time zone must be allowed.');

        // [THEN] A blank time zone has no display name, and a known one has its display name.
        Assert.AreEqual('', ExpenseTripTimeZone.GetTimeZoneDisplayName(''), 'A blank time zone must have no display name.');
        Assert.IsTrue(ExpenseTripTimeZone.GetTimeZoneDisplayName(TokyoTimeZoneTxt).Contains('+09:00'), 'A known time zone must have its display name.');
    end;

    [Test]
    procedure UnknownStoredTimeZoneIsNamedInTheError()
    begin
        // [SCENARIO] A stored time zone that the server doesn't recognize stops the calculation with an error that names the time zone.
        // [GIVEN] A time zone ID that the server doesn't know, for example one that was stored before validation existed.
        // [WHEN] A trip date-time is converted to local time in that time zone.
        asserterror ExpenseTripTimeZone.GetLocalDate(UtcDateTime('2025-03-01T10:00:00Z'), InvalidTimeZoneTxt);

        // [THEN] The error names the time zone.
        Assert.ExpectedError(StrSubstNo(UnknownTimeZoneErr, InvalidTimeZoneTxt));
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
