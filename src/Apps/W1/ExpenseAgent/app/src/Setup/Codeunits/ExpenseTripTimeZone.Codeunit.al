// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.ExpenseAgent;

using System.DateTime;
using System.Environment.Configuration;

/// <summary>
/// Converts trip date-times, which are stored in UTC, to and from the local time of a trip time zone.
/// A blank time zone means UTC. The results don't depend on the time zone of the current session.
/// </summary>
/// <remarks>
/// DT2Date, DT2Time and CreateDateTime use the time zone of the session, and Type Helper.ConvertDateTimeFromUTCToTimeZone
/// converts from the client time zone and uses the base UTC offset, which ignores daylight saving time.
/// So the conversions here count milliseconds from a UTC epoch and add the offset that is in effect at the UTC instant.
/// </remarks>
codeunit 7452 "Expense Trip Time Zone"
{
    Access = Internal;

    var
        EpochDateTime: DateTime;
        EpochInitialized: Boolean;
        EpochDateTimeTxt: Label '1900-01-01T00:00:00Z', Locked = true;
        EpochDate: Date;
        UnknownTimeZoneErr: Label 'The time zone %1 is not recognized. Choose a valid start or end time zone for the trip.', Comment = '%1 = Time zone ID, for example Romance Standard Time';

    /// <summary>
    /// Gets the local date of a UTC date-time in a time zone.
    /// </summary>
    procedure GetLocalDate(UtcDateTime: DateTime; TimeZoneId: Text): Date
    var
        LocalMilliseconds: BigInteger;
        DaysFromEpoch: Integer;
    begin
        if UtcDateTime = 0DT then
            exit(0D);

        InitializeEpoch();
        LocalMilliseconds := GetLocalMilliseconds(UtcDateTime, TimeZoneId);
        DaysFromEpoch := LocalMilliseconds div MillisecondsPerDay();
        // div truncates toward zero, so a date before the epoch needs one day less.
        if LocalMilliseconds mod MillisecondsPerDay() < 0 then
            DaysFromEpoch -= 1;
        exit(EpochDate + DaysFromEpoch);
    end;

    /// <summary>
    /// Gets the local time of a UTC date-time in a time zone.
    /// </summary>
    procedure GetLocalTime(UtcDateTime: DateTime; TimeZoneId: Text): Time
    var
        MillisecondsInDay: Integer;
    begin
        if UtcDateTime = 0DT then
            exit(0T);

        MillisecondsInDay := GetLocalMilliseconds(UtcDateTime, TimeZoneId) mod MillisecondsPerDay();
        if MillisecondsInDay < 0 then
            MillisecondsInDay += MillisecondsPerDay();
        exit(000000T + MillisecondsInDay);
    end;

    /// <summary>
    /// Creates the UTC date-time of a local date and time in a time zone.
    /// </summary>
    procedure CreateUtcDateTime(LocalDate: Date; LocalTime: Time; TimeZoneId: Text): DateTime
    var
        LocalAsUtcDateTime: DateTime;
        EarlierOffsetDateTime: DateTime;
        LaterOffsetDateTime: DateTime;
        MillisecondsFromEpoch: BigInteger;
    begin
        if LocalDate = 0D then
            exit(0DT);
        if LocalTime = 0T then
            LocalTime := 000000T;

        InitializeEpoch();
        MillisecondsFromEpoch := (LocalDate - EpochDate) * MillisecondsPerDay();
        MillisecondsFromEpoch += LocalTime - 000000T;
        LocalAsUtcDateTime := EpochDateTime + MillisecondsFromEpoch;

        // Around a daylight saving time change the local time maps to the offset before or after the change.
        EarlierOffsetDateTime := LocalAsUtcDateTime - GetUtcOffset(LocalAsUtcDateTime - MillisecondsPerDay(), TimeZoneId);
        LaterOffsetDateTime := LocalAsUtcDateTime - GetUtcOffset(LocalAsUtcDateTime + MillisecondsPerDay(), TimeZoneId);
        if GetLocalMilliseconds(EarlierOffsetDateTime, TimeZoneId) = MillisecondsFromEpoch then
            exit(EarlierOffsetDateTime);
        if GetLocalMilliseconds(LaterOffsetDateTime, TimeZoneId) = MillisecondsFromEpoch then
            exit(LaterOffsetDateTime);

        // The local time is skipped when the clocks go forward, so the first local time after the gap is used.
        if EarlierOffsetDateTime > LaterOffsetDateTime then
            exit(EarlierOffsetDateTime);
        exit(LaterOffsetDateTime);
    end;

    /// <summary>
    /// Gets the time zone of the trip end. A blank end time zone means the trip ends in the start time zone.
    /// </summary>
    procedure GetEndTimeZone(StartTimeZoneId: Text; EndTimeZoneId: Text): Text
    begin
        if EndTimeZoneId <> '' then
            exit(EndTimeZoneId);
        exit(StartTimeZoneId);
    end;

    /// <summary>
    /// Gets the local date where the trip ends. A trip that crosses time zones westwards can end on an earlier local date
    /// than it started, so the end date is never before the start date.
    /// </summary>
    procedure GetTripEndDate(TripStartDateTime: DateTime; TripEndDateTime: DateTime; StartTimeZoneId: Text; EndTimeZoneId: Text): Date
    var
        TripStartDate: Date;
        TripEndDate: Date;
    begin
        if TripEndDateTime = 0DT then
            exit(0D);

        TripStartDate := GetLocalDate(TripStartDateTime, StartTimeZoneId);
        TripEndDate := GetLocalDate(TripEndDateTime, GetEndTimeZone(StartTimeZoneId, EndTimeZoneId));
        if TripEndDate < TripStartDate then
            exit(TripStartDate);
        exit(TripEndDate);
    end;

    /// <summary>
    /// Validates a time zone and replaces it with the matching time zone ID. A blank time zone is kept.
    /// </summary>
    procedure ValidateTimeZone(var TimeZoneId: Text[180])
    var
        TimeZoneSelection: Codeunit "Time Zone Selection";
    begin
        if TimeZoneId = '' then
            exit;
        TimeZoneSelection.ValidateTimeZone(TimeZoneId);
    end;

    /// <summary>
    /// Lets the user select a time zone.
    /// </summary>
    procedure LookupTimeZone(var TimeZoneId: Text[180]): Boolean
    var
        TimeZoneSelection: Codeunit "Time Zone Selection";
    begin
        exit(TimeZoneSelection.LookupTimeZone(TimeZoneId));
    end;

    /// <summary>
    /// Gets the display name of a time zone, for example "(UTC+01:00) Brussels, Copenhagen, Madrid, Paris". Blank for a blank time zone.
    /// </summary>
    procedure GetTimeZoneDisplayName(TimeZoneId: Text[180]): Text[250]
    var
        TimeZoneSelection: Codeunit "Time Zone Selection";
    begin
        // The system lookup matches a blank ID to the first time zone, so blank is handled here.
        if TimeZoneId = '' then
            exit('');
        exit(TimeZoneSelection.GetTimeZoneDisplayName(TimeZoneId));
    end;

    /// <summary>
    /// Gets the time zone from the settings of the current user. Blank if the user has not set a time zone.
    /// </summary>
    procedure GetCurrentUserTimeZone(): Text[180]
    var
        TempUserSettings: Record "User Settings" temporary;
        UserSettings: Codeunit "User Settings";
    begin
        UserSettings.GetUserSettings(UserSecurityId(), TempUserSettings);
        exit(TempUserSettings."Time Zone");
    end;

    /// <summary>
    /// Gets the time zone to fill in when a user enters a trip date-time on a page. Date-times entered on a page are in the
    /// user's time zone, so a newly set date-time with a blank time zone gets the user's time zone. Otherwise blank.
    /// </summary>
    procedure GetDefaultTimeZone(PreviousDateTime: DateTime; NewDateTime: DateTime; CurrentTimeZoneId: Text[180]): Text[180]
    begin
        if (PreviousDateTime <> 0DT) or (NewDateTime = 0DT) or (CurrentTimeZoneId <> '') then
            exit('');
        exit(GetCurrentUserTimeZone());
    end;

    local procedure GetLocalMilliseconds(UtcDateTime: DateTime; TimeZoneId: Text): BigInteger
    var
        MillisecondsFromEpoch: BigInteger;
        UtcOffset: BigInteger;
    begin
        InitializeEpoch();
        MillisecondsFromEpoch := UtcDateTime - EpochDateTime;
        UtcOffset := GetUtcOffset(UtcDateTime, TimeZoneId);
        exit(MillisecondsFromEpoch + UtcOffset);
    end;

    local procedure GetUtcOffset(UtcDateTime: DateTime; TimeZoneId: Text): Duration
    var
        UtcOffset: Duration;
    begin
        if TimeZoneId = '' then
            exit(0);
        // A stored time zone that the server doesn't know must not fall back to UTC, because that would change the per diem.
        if not TryGetUtcOffset(UtcDateTime, TimeZoneId, UtcOffset) then
            Error(UnknownTimeZoneErr, TimeZoneId);
        exit(UtcOffset);
    end;

    [TryFunction]
    local procedure TryGetUtcOffset(UtcDateTime: DateTime; TimeZoneId: Text; var UtcOffset: Duration)
    var
        TimeZone: Codeunit "Time Zone";
    begin
        UtcOffset := TimeZone.GetTimezoneOffset(UtcDateTime, TimeZoneId);
    end;

    local procedure InitializeEpoch()
    begin
        if EpochInitialized then
            exit;

        Evaluate(EpochDateTime, EpochDateTimeTxt, 9);
        EpochDate := 19000101D;
        EpochInitialized := true;
    end;

    local procedure MillisecondsPerDay(): BigInteger
    begin
        exit(86400000);
    end;
}
