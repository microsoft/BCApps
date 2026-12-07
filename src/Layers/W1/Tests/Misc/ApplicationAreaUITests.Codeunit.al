// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Test.Foundation.ApplicationArea;

using Microsoft.Manufacturing.Document;
using Microsoft.Manufacturing.Routing;
using System.Test;

codeunit 139207 "Application Area UI Tests"
{
    Subtype = Test;
    TestPermissions = NonRestrictive;

    trigger OnRun()
    begin
        // [FEATURE] [Application Area] [UI]
    end;

    var
        Assert: Codeunit Assert;

    [Test]
    [Scope('OnPrem')]
    procedure SessionApplicationAreaStartsUnrestricted()
    var
        ChangeStatus: TestPage "Change Status on Prod. Order";
    begin
        // [SCENARIO] Native tests can access manufacturing controls and then restrict application areas explicitly.
        // [GIVEN] The native lifecycle has initialized the test procedure.
        // [THEN] The session starts without an application area restriction.
        Assert.AreEqual('', ApplicationArea(), 'Each test must start with unrestricted application areas.');
        // [WHEN] A manufacturing page is opened.
        ChangeStatus.OpenView();
        // [THEN] Manufacturing controls are available.
        Assert.AreNotEqual('', ChangeStatus.FirmPlannedStatus.Caption(), 'Manufacturing fields must be available to tests.');
        ChangeStatus.Close();

        // [WHEN] The test restricts the session to basic application areas.
        ApplicationArea('#Basic');
        // [THEN] The explicit restriction is retained.
        Assert.AreEqual('#Basic', ApplicationArea(), 'Tests must still be able to restrict application areas.');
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

        // [WHEN] The procedure sets its own application area restriction.
        ApplicationArea('#Manufacturing');
        // [THEN] The restriction remains active within this procedure.
        Assert.AreEqual('#Manufacturing', ApplicationArea(), 'Tests must still be able to restrict application areas.');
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
        Assert.AreNotEqual('', ChangeStatus.FirmPlannedStatus.Caption(), 'Manufacturing fields must be available to each test case.');
        ChangeStatus.Close();

        // [WHEN] The case sets its own application area restriction.
        ApplicationArea('#Basic');
        // [THEN] The restriction is retained within the case.
        Assert.AreEqual('#Basic', ApplicationArea(), 'Test cases must still be able to restrict application areas.');
    end;
}
