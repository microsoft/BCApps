// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Integration.CompanyHub.Test;

using Microsoft.Utilities;
using Mirosoft.Integration.CompanyHub;
using System.TestLibraries.Utilities;

codeunit 142000 "COHUB Environment Link Test"
{
    Subtype = Test;
    TestType = UnitTest;

    var
        Core: Codeunit "COHUB Core";
        Assert: Codeunit "Library Assert";
        ClientBaseTok: Label 'https://hub.example.test/', Locked = true;
        TenantIdTok: Label '11111111-2222-4333-8444-555555555555', Locked = true;

    [Test]
    procedure QueryAndFragmentAreNotPartOfTheRoute()
    begin
        AssertRoute(TenantIdTok + '/?company=Demo?redirectedfromsignup=1', TenantIdTok, 'Production');
        AssertRoute(TenantIdTok + '#bookmark?redirectedfromsignup=1', TenantIdTok, 'Production');
        AssertRoute(TenantIdTok + '/Preview-2?dc=0', TenantIdTok, 'Preview-2');
        AssertRoute('division.example.test/Preview_2/?company=A%26B#top', 'division.example.test', 'Preview_2');
        AssertRoute('division.example.test', 'division.example.test', 'Production');
    end;

    [Test]
    procedure MissingOrMalformedTenantIsNotAnAuthority()
    begin
        AssertInvalidLink(ClientBaseTok);
        AssertInvalidLink(ClientBaseTok + 'Production?company=Demo');
        AssertInvalidLink(ClientBaseTok + '/Sandbox');
        AssertInvalidLink(ClientBaseTok + CopyStr(TenantIdTok, 1, 35));
        AssertInvalidLink(ClientBaseTok + 'tenant-/Production');
        AssertInvalidLink(ClientBaseTok + 'bad-.example/Production');
        AssertInvalidLink(ClientBaseTok + '127.0.0.1/Production');
    end;

    [Test]
    procedure OnlyTheConfiguredClientAndAnUnambiguousRouteAreAccepted()
    begin
        AssertInvalidLink('https://other.example.test/' + TenantIdTok);
        AssertInvalidLink('http://hub.example.test/' + TenantIdTok);
        AssertInvalidLink('https://hub.example.test:8080/' + TenantIdTok);
        AssertInvalidLink(ClientBaseTok + '../' + TenantIdTok);
        AssertInvalidLink(ClientBaseTok + TenantIdTok + '/Preview/extra');
        AssertInvalidLink(ClientBaseTok + TenantIdTok + '/Preview%2Fextra');
        AssertInvalidLink(ClientBaseTok + TenantIdTok + '//');
    end;

    [Test]
    procedure SignupIsAQueryParameterNotPartOfAValueOrBookmark()
    begin
        AssertSignup('example.test/Preview/', 'example.test/Preview?redirectedfromsignup=1');
        AssertSignup('example.test/Preview/?company=A%26B&dc=0#Top', 'example.test/Preview/?company=A%26B&dc=0&redirectedfromsignup=1#Top');
        AssertSignup('example.test?company=Demo?redirectedfromsignup=1', 'example.test?company=Demo&redirectedfromsignup=1');
        AssertSignup('example.test#Top?redirectedfromsignup=1', 'example.test?redirectedfromsignup=1#Top');
        AssertSignup('example.test?redirectedfromsignup=0&company=Demo&RedirectedFromSignup=1', 'example.test?redirectedfromsignup=1&company=Demo');
        AssertSignup('example.test?return=https://example.test/?redirectedfromsignup=1', 'example.test?return=https://example.test/?redirectedfromsignup=1&redirectedfromsignup=1');
        AssertSignup('example.test?redirectedfromsignup=1#Top?redirectedfromsignup=1', 'example.test?redirectedfromsignup=1#Top?redirectedfromsignup=1');
    end;

    [Test]
    procedure BadLinkIsRejectedOnSaveAndBeforeConnectionTest()
    var
        Environment: Record "COHUB Enviroment" temporary;
    begin
        Environment.Link := CopyStr(Core.GetFixedClientUrl() + 'Production', 1, MaxStrLen(Environment.Link));
        asserterror Environment.Validate(Link);
        Assert.ExpectedError('Microsoft Entra tenant ID or domain');

        asserterror Core.ValidateEnviromentUrl(Environment);
        Assert.ExpectedError('Microsoft Entra tenant ID or domain');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure RefreshLogsBadStoredLinkWithoutFailingTheTask()
    var
        Environment: Record "COHUB Enviroment";
        ActivityLog: Record "Activity Log";
        TaskManager: Codeunit "COHUB Url Task Manager";
    begin
        Environment."No." := 'COHUB-BAD-LINK';
        Environment.Link := CopyStr(Core.GetFixedClientUrl() + 'Production', 1, MaxStrLen(Environment.Link));
        Environment.Insert();

        TaskManager.Run(Environment);

        ActivityLog.SetRange("Record ID", Environment.RecordId());
        ActivityLog.SetRange(Status, ActivityLog.Status::Failed);
        ActivityLog.FindLast();
        Assert.IsTrue(ActivityLog."Activity Message".Contains('Edit the Environment Link'), 'Refresh must log how to fix this environment.');
    end;

    local procedure AssertRoute(Path: Text; ExpectedTenant: Text; ExpectedEnvironment: Text)
    var
        Tenant: Text;
        EnvironmentName: Text;
    begin
        Core.ParseEnvironmentLink(ClientBaseTok + Path, ClientBaseTok, Tenant, EnvironmentName);
        Assert.AreEqual(ExpectedTenant, Tenant, 'Unexpected guest tenant.');
        Assert.AreEqual(ExpectedEnvironment, EnvironmentName, 'Unexpected environment in the API route.');
    end;

    local procedure AssertInvalidLink(Link: Text)
    var
        Tenant: Text;
        EnvironmentName: Text;
    begin
        asserterror Core.ParseEnvironmentLink(Link, ClientBaseTok, Tenant, EnvironmentName);
        Assert.ExpectedError('Microsoft Entra tenant ID or domain');
    end;

    local procedure AssertSignup(Path: Text; ExpectedPath: Text)
    var
        Link: Text;
    begin
        Link := Core.GetSignupLink(ClientBaseTok + Path);
        Assert.AreEqual(ClientBaseTok + ExpectedPath, Link, 'Signup must preserve other parameters and the bookmark.');
        Assert.AreEqual(Link, Core.GetSignupLink(Link), 'Normalizing the same link twice must not change it.');
    end;
}
