// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Test.ExpenseAgent;

using System.Reflection;

codeunit 148379 "EA Reserved Codeunit IDs Test"
{
    Subtype = Test;
    TestType = UnitTest;
    TestPermissions = Disabled;

    var
        Assert: Codeunit Assert;
        // Codeunit IDs declared by the deprecated Expense Agent (<country>) apps in src/Apps/<country>/ExpenseAgent_<country>.
        ReservedCodeunitIdsTok: Label '6913..6921|6977', Locked = true;
        ReservedCodeunitIdUsedErr: Label 'Codeunit %1 "%2" uses an ID reserved for the deprecated Expense Agent (<country>) apps. Use another codeunit ID, see "Reserved codeunit IDs" in the Expense Agent README.', Comment = '%1 = Codeunit ID, %2 = Codeunit name';

    [Test]
    procedure ReservedCodeunitIdsAreNotUsed()
    var
        AllObj: Record AllObj;
    begin
        // [SCENARIO 660280] No codeunit uses an ID of the deprecated Expense Agent (<country>) apps.
        // [GIVEN] Codeunit IDs 6913-6921 and 6977 are declared by the obsolete Expense Agent (<country>) codeunits.
        // [WHEN] Codeunits are looked up by these IDs.
        AllObj.SetRange("Object Type", AllObj."Object Type"::Codeunit);
        AllObj.SetFilter("Object ID", ReservedCodeunitIdsTok);
        AllObj.SetRange(IsObsolete, false);

        // [THEN] None exist, so installs, upgrades and hotfixes do not fail on tenants that still have a country app installed.
        if AllObj.FindFirst() then
            Assert.Fail(StrSubstNo(ReservedCodeunitIdUsedErr, AllObj."Object ID", AllObj."Object Name"));
    end;
}
