// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Integration.Shopify.Test;

using Microsoft.Integration.Shopify;
using System.TestLibraries.Utilities;

/// <summary>
/// Codeunit Shpfy GraphQL Rate Limit Test (ID 135611).
/// </summary>
codeunit 139571 "Shpfy GraphQL Rate Limit Test"
{
    Subtype = Test;

    var
        LibraryAssert: Codeunit "Library Assert";

    [Test]
    procedure UnitTestWaitForRequestAvailable()
    var
        GraphQLRateLimit: Codeunit "Shpfy GraphQL Rate Limit";
        EndTime: DateTime;
        ResponseTime: DateTime;
        StartTime: DateTime;
        WaitTime: Duration;
        JThrottleStatus: JsonObject;
        JThrottleStatusTxt: Label '{"maximumAvailable": 1000, "restoreRate": 50, "currentlyAvailable": %1}', Comment = '%1 = currentAvailable', Locked = true;
    begin
        // [SCENARIO] Set the availability to 1000. Then wait for the availability.
        // [GIVEN] Set currentAvailable = 1000 in the JThottleStatus
        JThrottleStatus.ReadFrom(StrSubstNo(JThrottleStatusTxt, 1000));
        GraphQLRateLimit.SetQueryCost(JThrottleStatus.AsToken());
        // [WHEN] Invoke WaitFromRequestAvailable(0)
        StartTime := CurrentDateTime;
        GraphQLRateLimit.WaitForRequestAvailable(0);
        EndTime := CurrentDateTime;
        WaitTime := EndTime - StartTime;
        // [THEN] WaitTime < 1000 (less then 1 sec.)
        LibraryAssert.IsTrue(WaitTime < 1000, 'currentlyAvailable = 1000, WaitForRequestAvailable(0)');

        // [SCENARIO] Set the availability to 850. Then wait for the availability for an expected cost of 950.
        // [GIVEN] Set currentAvailable = 850 in the JThottleStatus. A wait that ignores it would take 19 sec. instead of 2.
        JThrottleStatus.ReadFrom(StrSubstNo(JThrottleStatusTxt, 850));
        ResponseTime := CurrentDateTime;
        GraphQLRateLimit.SetQueryCost(JThrottleStatus.AsToken());
        // [WHEN] Invoke WaitFromRequestAvailable(950)
        StartTime := CurrentDateTime;
        GraphQLRateLimit.WaitForRequestAvailable(950);
        EndTime := CurrentDateTime;
        WaitTime := EndTime - StartTime;
        // [THEN] The wait ends 2 sec. after the throttle response. On a busy machine it can end later, but not a full wait later.
        LibraryAssert.IsTrue(EndTime - ResponseTime >= 1900, 'currentlyAvailable = 850, WaitForRequestAvailable(950) ended too early');
        LibraryAssert.IsTrue(WaitTime < 4000, 'currentlyAvailable = 850, WaitForRequestAvailable(950) waited too long');
    end;

    [Test]
    procedure UnitTestWaitForRequestAvailableAfterElapsedTime()
    var
        GraphQLRateLimit: Codeunit "Shpfy GraphQL Rate Limit";
        EndTime: DateTime;
        ResponseTime: DateTime;
        StartTime: DateTime;
        WaitTime: Duration;
        JThrottleStatus: JsonObject;
        JThrottleStatusTxt: Label '{"maximumAvailable": 1000, "restoreRate": 50, "currentlyAvailable": %1}', Comment = '%1 = currentAvailable', Locked = true;
    begin
        // [SCENARIO] Part of the required restore time elapses between the throttle response and the next request.
        // WaitForRequestAvailable must wait only the remaining time - not skip the wait, and not restart the full wait.
        // [GIVEN] currentAvailable = 800, restoreRate = 50 (an expected cost of 950 needs 3 sec. to restore, or 19 sec. if currentAvailable is ignored)
        JThrottleStatus.ReadFrom(StrSubstNo(JThrottleStatusTxt, 800));
        ResponseTime := CurrentDateTime;
        GraphQLRateLimit.SetQueryCost(JThrottleStatus.AsToken());
        // [GIVEN] 2 sec. elapse before the next request is issued
        Sleep(2000);
        // [WHEN] Invoke WaitForRequestAvailable(950)
        StartTime := CurrentDateTime;
        GraphQLRateLimit.WaitForRequestAvailable(950);
        EndTime := CurrentDateTime;
        WaitTime := EndTime - StartTime;
        // [THEN] The wait ends 3 sec. after the throttle response, so it is not skipped. Sleep takes longer on a busy machine, so the remaining time is not exactly 1 sec.
        LibraryAssert.IsTrue(EndTime - ResponseTime >= 2900, 'currentlyAvailable = 800, WaitForRequestAvailable(950) after 2 sec. elapsed ended too early');
        // [THEN] It waits only the remaining time, not the full 3 sec.
        LibraryAssert.IsTrue(WaitTime < 3000, 'currentlyAvailable = 800, WaitForRequestAvailable(950) after 2 sec. elapsed waited the full time');
    end;
}