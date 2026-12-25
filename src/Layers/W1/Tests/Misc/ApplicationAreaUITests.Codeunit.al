// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Test.Foundation.ApplicationArea;

using Microsoft.Manufacturing.Document;
using Microsoft.Manufacturing.Routing;
using System.Test;

codeunit 139207 "Application Area UI Tests"
// [FEATURE] [Application Area] [UI]
{
    Subtype = Test;
    TestPermissions = NonRestrictive;

    var
        Assert: Codeunit Assert;

    [Test]
    [Scope('OnPrem')]
    procedure SessionApplicationAreaStartsUnrestricted()
    var
        ChangeStatus: TestPage "Change Status on Prod. Order";
    begin
        // [SCENARIO] Native tests start unrestricted and can access manufacturing controls.
        // [GIVEN] The native lifecycle has initialized the test procedure.
        // [THEN] The session starts without an application area restriction.
        Assert.AreEqual('', ApplicationArea(), 'Each test must start with unrestricted application areas.');
        // [WHEN] A manufacturing page is opened.
        ChangeStatus.OpenView();
        // [THEN] Manufacturing controls are available.
        Assert.IsTrue(ChangeStatus.FirmPlannedStatus.Visible(), 'Manufacturing fields must be available to tests.');
        ChangeStatus.Close();

        // Leave a restriction for the next procedure boundary to reset.
        ApplicationArea('#Basic');
    end;

    [Test]
    [Scope('OnPrem')]
    procedure SessionApplicationAreaDoesNotLeakBetweenTests()
    var
        Routing: TestPage Routing;
    begin
        // [SCENARIO] A preceding procedure's application area restriction does not hide manufacturing page elements.
        // [GIVEN] The native lifecycle has initialized another test procedure.
        // [THEN] No previous session restriction remains.
        Assert.AreEqual('', ApplicationArea(), 'A previous test must not restrict application areas for this test.');
        // [WHEN] The routing page is opened.
        Routing.OpenView();
        // [THEN] Manufacturing parts and actions are available.
        Assert.IsTrue(Routing.RoutingLine.Visible(), 'Manufacturing page parts must be available to tests.');
        Assert.IsTrue(Routing."Co&mments".Enabled(), 'Manufacturing actions must be available to tests.');
        Routing.Close();

        // Leave a restriction for the next procedure boundary to reset.
        ApplicationArea('#Manufacturing');
    end;

    [TestDataSource(Codeunit::"Application Area Test Cases", 'ApplicationArea')]
    [Scope('OnPrem')]
    procedure SessionApplicationAreaDoesNotLeakBetweenCases(Context: Interface ITestContext)
    var
        ChangeStatus: TestPage "Change Status on Prod. Order";
    begin
        // [SCENARIO] Each data-driven case can access manufacturing controls regardless of the previous case's restriction.
        // [GIVEN] The provider has supplied a case after native lifecycle initialization.
        // [THEN] The case starts without an application area restriction.
        Assert.AreEqual('', ApplicationArea(), 'Each data-driven test case must start with unrestricted application areas.');
        // [WHEN] The case opens a manufacturing page.
        ChangeStatus.OpenView();
        // [THEN] Manufacturing controls are available.
        Assert.IsTrue(ChangeStatus.FirmPlannedStatus.Visible(), 'Manufacturing fields must be available to each test case.');
        ChangeStatus.Close();

        // Leave a restriction for the next case boundary to reset.
        ApplicationArea('#Basic');
    end;

    [Test]
    [Scope('OnPrem')]
    procedure SessionApplicationAreaCanBeRestrictedExplicitly()
    begin
        // [SCENARIO] A test can explicitly restrict application areas after lifecycle initialization.
        // [GIVEN] The native lifecycle has initialized the test procedure.
        // [WHEN] The test restricts the session to basic application areas.
        ApplicationArea('#Basic');
        // [THEN] The explicit restriction remains active within the procedure.
        Assert.AreEqual('#Basic', ApplicationArea(), 'Tests must still be able to restrict application areas.');
    end;
}
