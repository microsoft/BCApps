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
        Assert.AreEqual('', ApplicationArea(), 'Each test must start with unrestricted application areas.');
        ChangeStatus.OpenView();
        Assert.AreNotEqual('', ChangeStatus.FirmPlannedStatus.Caption(), 'Manufacturing fields must be available to tests.');
        ChangeStatus.Close();

        ApplicationArea('#Basic');
        Assert.AreEqual('#Basic', ApplicationArea(), 'Tests must still be able to restrict application areas.');
    end;

    [Test]
    [Scope('OnPrem')]
    procedure SessionApplicationAreaDoesNotLeakBetweenTests()
    var
        Routing: TestPage Routing;
    begin
        Assert.AreEqual('', ApplicationArea(), 'A previous test must not restrict application areas for this test.');
        Routing.OpenView();
        Assert.IsTrue(Routing.RoutingLine.Visible(), 'Manufacturing page parts must be available to tests.');
        Assert.IsTrue(Routing."Co&mments".Enabled(), 'Manufacturing actions must be available to tests.');
        Routing.Close();

        ApplicationArea('#Manufacturing');
        Assert.AreEqual('#Manufacturing', ApplicationArea(), 'Tests must still be able to restrict application areas.');
    end;

    [TestDataSource(Codeunit::"Application Area Test Cases", 'ApplicationArea')]
    [Scope('OnPrem')]
    procedure SessionApplicationAreaDoesNotLeakBetweenCases(Context: Interface ITestContext)
    var
        ChangeStatus: TestPage "Change Status on Prod. Order";
    begin
        Assert.AreEqual('', ApplicationArea(), 'Each data-driven test case must start with unrestricted application areas.');
        ChangeStatus.OpenView();
        Assert.AreNotEqual('', ChangeStatus.FirmPlannedStatus.Caption(), 'Manufacturing fields must be available to each test case.');
        ChangeStatus.Close();

        ApplicationArea('#Basic');
        Assert.AreEqual('#Basic', ApplicationArea(), 'Test cases must still be able to restrict application areas.');
    end;
}
