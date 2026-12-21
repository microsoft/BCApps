// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.ExpenseAgent;

/// <summary>
/// Calculates per diem amounts for the days of a trip.
/// </summary>
codeunit 6911 "Expense Per Diem Calculation"
{
    var
        ExpenseAgentSetup: Record "Expense Agent Setup";
        ExpenseTripTimeZone: Codeunit "Expense Trip Time Zone";

    internal procedure SetExpenseAgentSetup(NewExpenseAgentSetup: Record "Expense Agent Setup")
    begin
        ExpenseAgentSetup := NewExpenseAgentSetup;
    end;

    /// <summary>
    /// Gets the last local date that can get a per diem amount. With rolling periods, the last period can start on a later
    /// local date in the start time zone than the local date where a westbound trip ends.
    /// </summary>
    internal procedure GetPerDiemEndDate(TripStartDateTime: DateTime; TripEndDateTime: DateTime; StartTimeZone: Text; EndTimeZone: Text): Date
    var
        TripEndDate: Date;
        LastPeriodStartDate: Date;
    begin
        TripEndDate := ExpenseTripTimeZone.GetTripEndDate(TripStartDateTime, TripEndDateTime, StartTimeZone, EndTimeZone);
        if (TripStartDateTime = 0DT) or (TripEndDateTime = 0DT) then
            exit(TripEndDate);
        if not (ExpenseAgentSetup."Full Per-Diem Calculation" in [ExpenseAgentSetup."Full Per-Diem Calculation"::"24-hour Rolling Period", ExpenseAgentSetup."Full Per-Diem Calculation"::"Overnight Stay"]) then
            exit(TripEndDate);

        LastPeriodStartDate := GetLastRollingPeriodStartDate(TripStartDateTime, TripEndDateTime, StartTimeZone);
        if LastPeriodStartDate > TripEndDate then
            exit(LastPeriodStartDate);
        exit(TripEndDate);
    end;

    /// <summary>
    /// Calculates the per diem amount for a single day of a trip, based on the full per diem calculation method in the setup and the start and end of the trip.
    /// The trip start and end are interpreted in UTC.
    /// </summary>
    /// <param name="CurrentDate">The day to calculate the per diem amount for.</param>
    /// <param name="BaseRate">The full daily per diem rate.</param>
    /// <param name="TripStartDateTime">The date and time when the trip starts.</param>
    /// <param name="TripEndDateTime">The date and time when the trip ends.</param>
    /// <returns>The per diem amount for the day.</returns>
    procedure CalculatePerDiemForSingleDay(
        CurrentDate: Date;
        BaseRate: Decimal;
        TripStartDateTime: DateTime;
        TripEndDateTime: DateTime): Decimal
    begin
        exit(CalculatePerDiemForSingleDay(CurrentDate, BaseRate, TripStartDateTime, TripEndDateTime, '', ''));
    end;

    /// <summary>
    /// Calculates the per diem amount for a single day of a trip, based on the full per diem calculation method in the setup and the start and end of the trip.
    /// The calendar days of the trip are the local days in the time zones where the trip starts and ends.
    /// </summary>
    /// <param name="CurrentDate">The local day to calculate the per diem amount for.</param>
    /// <param name="BaseRate">The full daily per diem rate.</param>
    /// <param name="TripStartDateTime">The date and time (UTC) when the trip starts.</param>
    /// <param name="TripEndDateTime">The date and time (UTC) when the trip ends.</param>
    /// <param name="StartTimeZone">The Windows time zone ID where the trip starts. A blank value means UTC.</param>
    /// <param name="EndTimeZone">The Windows time zone ID where the trip ends. A blank value means the start time zone.</param>
    /// <returns>The per diem amount for the day.</returns>
    procedure CalculatePerDiemForSingleDay(
        CurrentDate: Date;
        BaseRate: Decimal;
        TripStartDateTime: DateTime;
        TripEndDateTime: DateTime;
        StartTimeZone: Text;
        EndTimeZone: Text): Decimal
    var
        PerDiemAmount: Decimal;
    begin
        EndTimeZone := ExpenseTripTimeZone.GetEndTimeZone(StartTimeZone, EndTimeZone);
        PerDiemAmount := CalculatePerDiemAmount(CurrentDate, BaseRate, TripStartDateTime, TripEndDateTime, StartTimeZone, EndTimeZone);
        OnAfterCalculatePerDiemForSingleDay(CurrentDate, BaseRate, TripStartDateTime, TripEndDateTime, ExpenseAgentSetup, PerDiemAmount, StartTimeZone, EndTimeZone);
        exit(PerDiemAmount);
    end;

    local procedure CalculatePerDiemAmount(
        CurrentDate: Date;
        BaseRate: Decimal;
        TripStartDateTime: DateTime;
        TripEndDateTime: DateTime;
        StartTimeZone: Text;
        EndTimeZone: Text): Decimal
    begin
        case ExpenseAgentSetup."Full Per-Diem Calculation" of
            ExpenseAgentSetup."Full Per-Diem Calculation"::None:
                exit(0);
            ExpenseAgentSetup."Full Per-Diem Calculation"::"Full Calendar Day":
                exit(CalculateFullCalendarDayAmount(CurrentDate, BaseRate, TripStartDateTime, TripEndDateTime, StartTimeZone, EndTimeZone));
            ExpenseAgentSetup."Full Per-Diem Calculation"::"24-hour Rolling Period":
                exit(Calculate24HourRollingDayAmount(CurrentDate, BaseRate, TripStartDateTime, TripEndDateTime, StartTimeZone));
            ExpenseAgentSetup."Full Per-Diem Calculation"::"Overnight Stay":
                exit(CalculateOvernightStayDayAmount(CurrentDate, BaseRate, TripStartDateTime, TripEndDateTime, StartTimeZone, EndTimeZone));
        end;
    end;

    local procedure CalculateFullCalendarDayAmount(
        CurrentDate: Date;
        BaseRate: Decimal;
        TripStartDateTime: DateTime;
        TripEndDateTime: DateTime;
        StartTimeZone: Text;
        EndTimeZone: Text): Decimal
    var
        TripStartDate, TripEndDate : Date;
        DayStartDateTime, DayEndDateTime : DateTime;
        IsFirstDay, IsLastDay, IsFullCalendarDay : Boolean;
        HoursInDay: Decimal;
    begin
        TripStartDate := ExpenseTripTimeZone.GetLocalDate(TripStartDateTime, StartTimeZone);
        TripEndDate := ExpenseTripTimeZone.GetTripEndDate(TripStartDateTime, TripEndDateTime, StartTimeZone, EndTimeZone);

        IsFirstDay := CurrentDate = TripStartDate;
        IsLastDay := CurrentDate = TripEndDate;

        // A day is full when the trip covers it from local midnight to 23:59. On a day where daylight saving time skips midnight, the day starts at its first local time.
        IsFullCalendarDay := true;
        if IsFirstDay and (TripStartDateTime <> ExpenseTripTimeZone.CreateUtcDateTime(CurrentDate, 000000T, StartTimeZone)) then
            IsFullCalendarDay := false;
        if IsLastDay and (ExpenseTripTimeZone.GetLocalTime(TripEndDateTime, EndTimeZone) < 235900T) then
            IsFullCalendarDay := false;

        // The first day ends at the local midnight where the trip starts, and the last day begins at the local midnight where the trip ends.
        DayStartDateTime := TripStartDateTime;
        if not IsFirstDay then
            DayStartDateTime := ExpenseTripTimeZone.CreateUtcDateTime(CurrentDate, 000000T, EndTimeZone);
        DayEndDateTime := TripEndDateTime;
        if not IsLastDay then
            DayEndDateTime := ExpenseTripTimeZone.CreateUtcDateTime(CurrentDate + 1, 000000T, StartTimeZone);

        // When the trip crosses time zones, a local day can begin before the trip starts or end after the trip ends.
        if DayStartDateTime < TripStartDateTime then begin
            DayStartDateTime := TripStartDateTime;
            IsFullCalendarDay := false;
        end;
        if DayEndDateTime > TripEndDateTime then begin
            DayEndDateTime := TripEndDateTime;
            IsFullCalendarDay := false;
        end;

        if IsFullCalendarDay then
            exit(BaseRate);

        HoursInDay := GetElapsedHours(DayStartDateTime, DayEndDateTime);

        if HoursInDay < (ExpenseAgentSetup."Min Hours for Partial Per Diem" - GetToleranceInHours(ExpenseAgentSetup."Min Hours for Partial Per Diem")) then
            exit(0);

        if ExpenseAgentSetup."Partial Day Rules" = ExpenseAgentSetup."Partial Day Rules"::"Flat Percentage Of Full Rate" then
            exit(CalculatePartialDayAmount(BaseRate));

        exit(0);
    end;

    local procedure Calculate24HourRollingDayAmount(
        CurrentDate: Date;
        BaseRate: Decimal;
        TripStartDateTime: DateTime;
        TripEndDateTime: DateTime;
        StartTimeZone: Text): Decimal
    begin
        exit(CalculateRollingPeriodsDayAmount(CurrentDate, BaseRate, TripStartDateTime, TripEndDateTime, StartTimeZone, true));
    end;

    local procedure CalculateOvernightStayDayAmount(
        CurrentDate: Date;
        BaseRate: Decimal;
        TripStartDateTime: DateTime;
        TripEndDateTime: DateTime;
        StartTimeZone: Text;
        EndTimeZone: Text): Decimal
    var
        TripStartDate, TripEndDate : Date;
    begin
        // Only trips that span several local calendar dates are eligible.
        TripStartDate := ExpenseTripTimeZone.GetLocalDate(TripStartDateTime, StartTimeZone);
        TripEndDate := GetPerDiemEndDate(TripStartDateTime, TripEndDateTime, StartTimeZone, EndTimeZone);

        if TripStartDate = TripEndDate then
            exit(0);

        exit(CalculateRollingPeriodsDayAmount(CurrentDate, BaseRate, TripStartDateTime, TripEndDateTime, StartTimeZone, false));
    end;

    local procedure CalculateRollingPeriodsDayAmount(
        CurrentDate: Date;
        BaseRate: Decimal;
        TripStartDateTime: DateTime;
        TripEndDateTime: DateTime;
        StartTimeZone: Text;
        PayFullRateFor24Hours: Boolean): Decimal
    var
        PeriodStartTime, PeriodEndTime : DateTime;
        PeriodStartDate: Date;
        FirstPeriod: Integer;
        DayAmount: Decimal;
    begin
        // Each 24-hour period belongs to the local calendar day, in the start time zone, where it starts.
        // When the clocks go back, two periods can start on the same local day, so the amounts of all periods are added.
        // A daylight saving time change moves the local start date of a period by at most one day,
        // so the scan starts one period before the current date.
        FirstPeriod := CurrentDate - ExpenseTripTimeZone.GetLocalDate(TripStartDateTime, StartTimeZone) - 1;
        if FirstPeriod < 0 then
            FirstPeriod := 0;
        PeriodStartTime := TripStartDateTime + FirstPeriod * MillisecondsPerDay();
        if (FirstPeriod > 0) and (PeriodStartTime >= TripEndDateTime) then
            exit(0);

        repeat
            PeriodEndTime := PeriodStartTime + MillisecondsPerDay();
            if PeriodEndTime > TripEndDateTime then
                PeriodEndTime := TripEndDateTime;

            PeriodStartDate := ExpenseTripTimeZone.GetLocalDate(PeriodStartTime, StartTimeZone);
            if PeriodStartDate = CurrentDate then
                DayAmount += CalculateRollingPeriodAmount(BaseRate, GetElapsedHours(PeriodStartTime, PeriodEndTime), PayFullRateFor24Hours);

            PeriodStartTime := PeriodStartTime + MillisecondsPerDay();
        until (PeriodStartTime >= TripEndDateTime) or (PeriodStartDate > CurrentDate);

        exit(DayAmount);
    end;

    local procedure CalculateRollingPeriodAmount(BaseRate: Decimal; PeriodDurationHours: Decimal; PayFullRateFor24Hours: Boolean): Decimal
    begin
        if PayFullRateFor24Hours and (PeriodDurationHours >= (24 - GetToleranceInHours(24))) then
            exit(BaseRate);
        if PeriodDurationHours >= (ExpenseAgentSetup."Minimum Hours for Per Diem" - GetToleranceInHours(ExpenseAgentSetup."Minimum Hours for Per Diem")) then
            exit(BaseRate);
        if (ExpenseAgentSetup."Partial Day Rules" = ExpenseAgentSetup."Partial Day Rules"::"Based On Eligible Hours") and
                (PeriodDurationHours >= (ExpenseAgentSetup."Min Hours for Partial Per Diem" - GetToleranceInHours(ExpenseAgentSetup."Min Hours for Partial Per Diem"))) then
            exit(CalculatePartialDayAmount(BaseRate));
        exit(0);
    end;

    local procedure GetLastRollingPeriodStartDate(TripStartDateTime: DateTime; TripEndDateTime: DateTime; StartTimeZone: Text): Date
    var
        TripDurationMs: BigInteger;
    begin
        TripDurationMs := TripEndDateTime - TripStartDateTime;
        if TripDurationMs <= 0 then
            exit(ExpenseTripTimeZone.GetLocalDate(TripStartDateTime, StartTimeZone));
        exit(ExpenseTripTimeZone.GetLocalDate(TripStartDateTime + ((TripDurationMs - 1) div MillisecondsPerDay()) * MillisecondsPerDay(), StartTimeZone));
    end;

    local procedure MillisecondsPerDay(): BigInteger
    begin
        exit(86400000);
    end;

    local procedure GetElapsedHours(FromDateTime: DateTime; ToDateTime: DateTime): Decimal
    begin
        if ToDateTime <= FromDateTime then
            exit(0);
        exit(Round((ToDateTime - FromDateTime) / (60 * 60 * 1000), 0.01));
    end;

    local procedure CalculatePartialDayAmount(BaseRate: Decimal): Decimal
    var
        PartialDayAmount: Decimal;
    begin
        PartialDayAmount := BaseRate * ExpenseAgentSetup."Percentage For Partial Day" / 100;
        if ExpenseAgentSetup."Partial Day Rounding Precision" <> 0 then
            PartialDayAmount := Round(PartialDayAmount, ExpenseAgentSetup."Partial Day Rounding Precision");
        exit(PartialDayAmount);
    end;

    local procedure GetToleranceInHours(Hours: Decimal): Decimal
    begin
        if Hours <> 0 then
            exit(Hours * 0.01); // 1% tolerance to avoid comparison issues ex- 5.98 Hours with 6 Hours
    end;

    /// <summary>
    /// Raised after the per diem amount for a single day of a trip is calculated, before meal reductions are applied.
    /// </summary>
    /// <remarks>
    /// Use this event to apply country-specific or company-specific per diem rules, for example a different partial-day rule. The event is raised for every calculation method, including when the method is None.
    /// </remarks>
    /// <param name="CurrentDate">The day that the per diem amount is calculated for.</param>
    /// <param name="BaseRate">The full daily per diem rate.</param>
    /// <param name="TripStartDateTime">The date and time when the trip starts.</param>
    /// <param name="TripEndDateTime">The date and time when the trip ends.</param>
    /// <param name="ExpenseAgentSetup">The expense management setup that holds the per diem calculation settings.</param>
    /// <param name="PerDiemAmount">The calculated per diem amount for the day. Change this value to override the amount.</param>
    /// <param name="StartTimeZone">The Windows time zone ID where the trip starts. A blank value means UTC.</param>
    /// <param name="EndTimeZone">The Windows time zone ID where the trip ends.</param>
    [CommitBehavior(CommitBehavior::Ignore)]
    [IntegrationEvent(false, false)]
    local procedure OnAfterCalculatePerDiemForSingleDay(CurrentDate: Date; BaseRate: Decimal; TripStartDateTime: DateTime; TripEndDateTime: DateTime; ExpenseAgentSetup: Record "Expense Agent Setup"; var PerDiemAmount: Decimal; StartTimeZone: Text; EndTimeZone: Text)
    begin
    end;
}