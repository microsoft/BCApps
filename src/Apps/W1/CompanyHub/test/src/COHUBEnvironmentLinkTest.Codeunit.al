// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Integration.CompanyHub.Test;

using Microsoft.Utilities;
using Mirosoft.Integration.CompanyHub;
using System.TestLibraries.Security.AccessControl;
using System.TestLibraries.Utilities;

// [FEATURE] [Company Hub] [Environment Links]
codeunit 142000 "COHUB Environment Link Test"
{
    Subtype = Test;
    TestType = UnitTest;

    var
        Core: Codeunit "COHUB Core";
        Assert: Codeunit "Library Assert";
        LibraryUtility: Codeunit "Library - Utility";
        PermissionsMock: Codeunit "Permissions Mock";
        CompanyHubRoleTok: Label 'D365 COMPANY HUB', Locked = true;
        ClientBaseTok: Label 'https://hub.example.test/', Locked = true;
        TenantIdTok: Label '11111111-2222-4333-8444-555555555555', Locked = true;

    [Test]
    procedure QueryAndFragmentAreNotPartOfTheRoute()
    begin
        // [SCENARIO] Client navigation parameters do not change the guest tenant or environment.
        // [GIVEN] Tenant-qualified links with optional environment names, queries and bookmarks.
        // [WHEN] Each link is parsed for the API.
        // [THEN] Only its tenant and environment are returned; an omitted environment means Production.
        AssertRoute(TenantIdTok + '/?company=Demo?redirectedfromsignup=1', TenantIdTok, 'Production');
        AssertRoute(TenantIdTok + '#bookmark?redirectedfromsignup=1', TenantIdTok, 'Production');
        AssertRoute(TenantIdTok + '/Preview-2?dc=0', TenantIdTok, 'Preview-2');
        AssertRoute('division.example.test/Preview_2/?company=A%26B#top', 'division.example.test', 'Preview_2');
        AssertRoute('division.example.test', 'division.example.test', 'Production');
    end;

    [Test]
    procedure MissingOrMalformedTenantIsNotAnAuthority()
    begin
        // [SCENARIO] An environment name, malformed identifier or IP address cannot act as the guest tenant.
        // [GIVEN] Links on the configured host without a valid explicit tenant.
        // [WHEN] Company Hub parses each link.
        // [THEN] It reports that a tenant ID or domain is required.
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
        // [SCENARIO] Neither a foreign origin nor ambiguous path segments can select the API route.
        // [GIVEN] Links with a different origin, extra segments, or encoded separators.
        // [WHEN] Company Hub parses each link.
        // [THEN] Every link is rejected instead of selecting another destination.
        AssertInvalidLink('https://other.example.test/' + TenantIdTok);
        AssertInvalidLink('http://hub.example.test/' + TenantIdTok);
        AssertInvalidLink('https://hub.example.test:8080/' + TenantIdTok);
        AssertInvalidLink(ClientBaseTok + '../' + TenantIdTok);
        AssertInvalidLink(ClientBaseTok + TenantIdTok + '/Preview/extra');
        AssertInvalidLink(ClientBaseTok + TenantIdTok + '/Preview%2Fextra');
        AssertInvalidLink(ClientBaseTok + TenantIdTok + '//');
    end;

    [Test]
    procedure SignupOnBareEnvironmentPath()
    begin
        // [SCENARIO] Add the signup flag to a bare environment path.
        // [GIVEN] A path ending with a slash and no query.
        // [WHEN] The link is normalized.
        // [THEN] Signup is its only query parameter.
        AssertSignup('example.test/Preview/', 'example.test/Preview?redirectedfromsignup=1');
    end;

    [Test]
    procedure SignupPreservesExistingQueryAndBookmark()
    begin
        // [SCENARIO] Preserve a company query and bookmark when adding signup.
        // [GIVEN] An escaped company name, another parameter, and a bookmark.
        // [WHEN] The link is normalized.
        // [THEN] Both query values keep their original encoding and the bookmark stays last.
        AssertSignup('example.test/Preview/?company=A%26B&dc=0#Top', 'example.test/Preview/?company=A%26B&dc=0&redirectedfromsignup=1#Top');
    end;

    [Test]
    procedure SignupRepairsLegacyCompanySuffix()
    begin
        // [SCENARIO] Recover the signup suffix appended to a company query by older versions.
        // [GIVEN] A second question mark after the company value.
        // [WHEN] The link is normalized.
        // [THEN] The company and signup become separate query parameters.
        AssertSignup('example.test?company=Demo?redirectedfromsignup=1', 'example.test?company=Demo&redirectedfromsignup=1');
    end;

    [Test]
    procedure SignupRepairsLegacyBookmarkSuffix()
    begin
        // [SCENARIO] Recover a signup flag appended after a simple bookmark.
        // [GIVEN] A bookmark ending with the legacy suffix and no outer signup flag.
        // [WHEN] The link is normalized.
        // [THEN] The flag precedes the original bookmark.
        AssertSignup('example.test#Top?redirectedfromsignup=1', 'example.test?redirectedfromsignup=1#Top');
    end;

    [Test]
    procedure SignupReplacesDuplicateFlags()
    begin
        // [SCENARIO] Keep one enabled signup flag.
        // [GIVEN] Two signup parameters with different casing and values.
        // [WHEN] The link is normalized.
        // [THEN] A single enabled flag remains without changing the company.
        AssertSignup('example.test?redirectedfromsignup=0&company=Demo&RedirectedFromSignup=1', 'example.test?redirectedfromsignup=1&company=Demo');
    end;

    [Test]
    procedure SignupPreservesAbsoluteReturnUrl()
    begin
        // [SCENARIO] A nested absolute URL can have its own signup parameter.
        // [GIVEN] A return parameter containing an absolute URL.
        // [WHEN] The outer link is normalized.
        // [THEN] It gains a signup flag without removing the nested one.
        AssertSignup('example.test?return=https://example.test/?redirectedfromsignup=1', 'example.test?return=https://example.test/?redirectedfromsignup=1&redirectedfromsignup=1');
    end;

    [Test]
    procedure SignupPreservesRootRelativeReturnUrl()
    begin
        // [SCENARIO] Preserve the query on a root-relative return path.
        // [GIVEN] A return parameter beginning with /reports.
        // [WHEN] The outer link is normalized.
        // [THEN] The entire return value is retained.
        AssertSignup('example.test?return=/reports?redirectedfromsignup=1', 'example.test?return=/reports?redirectedfromsignup=1&redirectedfromsignup=1');
    end;

    [Test]
    procedure SignupPreservesPathRelativeReturnUrl()
    begin
        // [SCENARIO] A relative redirect need not start with a slash.
        // [GIVEN] A next parameter containing a relative URL with its own query.
        // [WHEN] The outer link is normalized.
        // [THEN] The relative URL is not mistaken for a legacy suffix.
        AssertSignup('example.test?next=reports?redirectedfromsignup=1', 'example.test?next=reports?redirectedfromsignup=1&redirectedfromsignup=1');
    end;

    [Test]
    procedure SignupPreservesBookmarkOnNormalizedLink()
    begin
        // [SCENARIO] A normalized link may contain literal signup text in its bookmark.
        // [GIVEN] An existing outer signup flag and a bookmark ending in identical text.
        // [WHEN] The link is normalized again.
        // [THEN] The bookmark remains unchanged.
        AssertSignup('example.test?redirectedfromsignup=1#Top?redirectedfromsignup=1', 'example.test?redirectedfromsignup=1#Top?redirectedfromsignup=1');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure DuplicateComparisonIgnoresOnlyTheTrailingPathSlash()
    var
        Existing: Record "COHUB Enviroment";
        Candidate: Record "COHUB Enviroment";
    begin
        // [SCENARIO] Duplicate detection ignores a trailing path slash, but not a different destination.
        // [GIVEN] A stored link whose path ends in a slash.
        PermissionsMock.Assign(CompanyHubRoleTok);
        Existing."No." := LibraryUtility.GenerateRandomCode20(Existing.FieldNo("No."), Database::"COHUB Enviroment");
        Existing.Link := ClientBaseTok + 'example.test/Preview/?dc=0&redirectedfromsignup=1#Top';
        Existing.Insert();

        Candidate."No." := LibraryUtility.GenerateRandomCode20(Candidate.FieldNo("No."), Database::"COHUB Enviroment");
        Candidate.Link := ClientBaseTok + 'example.test/Preview?dc=0&redirectedfromsignup=1#Top';
        // [WHEN] The same destination is checked without the slash.
        asserterror Core.VerifyForDuplicates(Candidate);
        // [THEN] Only the equivalent link is a duplicate; different environment, query and bookmark values are accepted.
        Assert.ExpectedError('already exists');
        Candidate.Link := ClientBaseTok + 'example.test/Production/?dc=0&redirectedfromsignup=1#Top';
        Core.VerifyForDuplicates(Candidate);
        Candidate.Link := ClientBaseTok + 'example.test/Preview/?dc=1&redirectedfromsignup=1#Top';
        Core.VerifyForDuplicates(Candidate);
        Candidate.Link := ClientBaseTok + 'example.test/Preview/?dc=0&redirectedfromsignup=1#Other';
        Core.VerifyForDuplicates(Candidate);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure DuplicateLookupIncludesUnnormalizedStoredLinks()
    var
        Existing: Record "COHUB Enviroment";
        Candidate: Record "COHUB Enviroment";
    begin
        // [SCENARIO] Route filtering must find an older stored link without treating the route alone as a duplicate.
        // [GIVEN] A stored link with leading whitespace, mixed case, and the old signup suffix.
        PermissionsMock.Assign(CompanyHubRoleTok);
        Existing."No." := LibraryUtility.GenerateRandomCode20(Existing.FieldNo("No."), Database::"COHUB Enviroment");
        Existing.Link := '  ' + ClientBaseTok + 'EXAMPLE.test/Preview_2/?company=Demo?redirectedfromsignup=1';
        Existing.Insert();
        Candidate."No." := LibraryUtility.GenerateRandomCode20(Candidate.FieldNo("No."), Database::"COHUB Enviroment");
        // [WHEN] A different record uses the equivalent normalized link.
        Candidate.Link := ClientBaseTok + 'example.test/preview_2?company=Demo&redirectedfromsignup=1';
        asserterror Core.VerifyForDuplicates(Candidate);
        // [THEN] It is a duplicate, but the same record and a shorter route with the same prefix are not.
        Assert.ExpectedError('already exists');
        Core.VerifyForDuplicates(Existing);
        Candidate.Link := ClientBaseTok + 'example.test/preview?company=Demo&redirectedfromsignup=1';
        Core.VerifyForDuplicates(Candidate);
    end;

    [Test]
    procedure CachedTaskCanOnlyBeCompletedAtItsSource()
    var
        TempUserTask: Record "COHUB User Task" temporary;
        APIRequest: Codeunit "COHUB API Request";
        PreviewCompany: Text;
        ProductionCompany: Text;
    begin
        // [SCENARIO] A cached task ID cannot be completed against a different company URL.
        // [GIVEN] The same company name in Preview and Production and a task selected in Preview.
        PreviewCompany := ClientBaseTok + 'v2.0/example.test/Preview/ODataV4/Company(''Demo'')';
        ProductionCompany := ClientBaseTok + 'v2.0/example.test/Production/ODataV4/Company(''Demo'')';
        TempUserTask.ID := 17;

        // [WHEN] Completion is attempted without a source or with a different source.
        asserterror APIRequest.GetTaskCompletionUrl(PreviewCompany, TempUserTask);
        Assert.ExpectedError('Refresh the company tasks');
        TempUserTask."Source Company Hash" := TempUserTask.GetSourceCompanyHash(PreviewCompany);
        asserterror APIRequest.GetTaskCompletionUrl(ProductionCompany, TempUserTask);
        Assert.ExpectedError('Refresh the company tasks');
        // [THEN] Only the original source yields a task completion URL.
        Assert.AreEqual(PreviewCompany + '/UserTaskSetComplete(17)/NAV.SetComplete',
          APIRequest.GetTaskCompletionUrl(PreviewCompany, TempUserTask), 'The selected task belongs to Preview.');
    end;

    [Test]
    [HandlerFunctions('RefreshFailedMessageHandler')]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure FailedRecoveryDoesNotBindLegacyTaskToCurrentLink()
    var
        Environment: Record "COHUB Enviroment";
        CompanyEndpoint: Record "COHUB Company Endpoint";
        UserTask: Record "COHUB User Task";
        TaskManager: Codeunit "COHUB Comp. Url Task Manager";
        TaskError: ErrorInfo;
    begin
        // [SCENARIO] Recovering a legacy task does not invent its source or retry completion.
        // [GIVEN] A cached task without a source and an environment link that fails validation before authentication.
        PermissionsMock.Assign(CompanyHubRoleTok);
        Environment."No." := LibraryUtility.GenerateRandomCode20(Environment.FieldNo("No."), Database::"COHUB Enviroment");
        Environment.Link := CopyStr(Core.GetFixedClientUrl() + 'Production', 1, MaxStrLen(Environment.Link));
        Environment.Insert();
        CompanyEndpoint."Enviroment No." := Environment."No.";
        CompanyEndpoint."Company Name" := 'Demo';
        CompanyEndpoint."Assigned To" := UserSecurityId();
        CompanyEndpoint.Insert();
        UserTask."Enviroment No." := CompanyEndpoint."Enviroment No.";
        UserTask."Company Name" := CompanyEndpoint."Company Name";
        UserTask."Assigned To" := CompanyEndpoint."Assigned To";
        UserTask.ID := 17;
        UserTask.Insert();
        TaskError.SystemId := UserTask.SystemId;

        // [WHEN] The user chooses the error's refresh action.
        TaskManager.RefreshTasksFromError(TaskError);

        // [THEN] Failure is reported and the task remains incomplete with no trusted source.
        UserTask.GetBySystemId(TaskError.SystemId);
        UserTask.TestField("Source Company Hash", '');
        UserTask.TestField("Percent Complete", 0);
    end;

    [MessageHandler]
    procedure RefreshFailedMessageHandler(MessageText: Text[1024])
    begin
        Assert.IsTrue(MessageText.Contains('could not be refreshed'), 'The user must be told that refresh failed.');
    end;

    [Test]
    procedure BadLinkIsRejectedOnSave()
    var
        TempEnvironment: Record "COHUB Enviroment" temporary;
    begin
        // [SCENARIO] Saving an environment-only link reports the missing tenant.
        // [GIVEN] A link naming only the environment.
        TempEnvironment.Link := CopyStr(Core.GetFixedClientUrl() + 'Production', 1, MaxStrLen(TempEnvironment.Link));
        // [WHEN] The link field is validated.
        asserterror TempEnvironment.Validate(Link);
        // [THEN] The user is told to include a tenant.
        Assert.ExpectedError('Microsoft Entra tenant ID or domain');
    end;

    [Test]
    procedure BadLinkIsRejectedBeforeConnectionTest()
    var
        TempEnvironment: Record "COHUB Enviroment" temporary;
    begin
        // [SCENARIO] Testing a stored invalid link fails before sign-in.
        // [GIVEN] A stored link naming only the environment.
        TempEnvironment.Link := CopyStr(Core.GetFixedClientUrl() + 'Production', 1, MaxStrLen(TempEnvironment.Link));
        // [WHEN] Test the connection is invoked.
        asserterror Core.ValidateEnviromentUrl(TempEnvironment);
        // [THEN] It reports the missing tenant without attempting authentication.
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
        // [SCENARIO] One invalid stored environment must not stop scheduled refresh.
        // [GIVEN] A stored link that omits its tenant.
        PermissionsMock.Assign(CompanyHubRoleTok);
        Environment."No." := LibraryUtility.GenerateRandomCode20(Environment.FieldNo("No."), Database::"COHUB Enviroment");
        Environment.Link := CopyStr(Core.GetFixedClientUrl() + 'Production', 1, MaxStrLen(Environment.Link));
        Environment.Insert();

        // [WHEN] The refresh task processes that environment.
        TaskManager.Run(Environment);

        // [THEN] The task returns normally and its Activity Log entry explains how to fix the link.
        ActivityLog.SetRange("Record ID", Environment.RecordId());
        ActivityLog.FindLast();
        ActivityLog.TestField(Status, ActivityLog.Status::Failed);
        Assert.IsTrue(ActivityLog."Activity Message".Contains('Edit the Environment Link'), 'Refresh must log how to fix this environment.');
    end;

    local procedure AssertRoute(Path: Text; ExpectedTenant: Text; ExpectedEnvironment: Text)
    var
        Tenant: Text;
        EnvironmentName: Text;
    begin
        Assert.IsTrue(Core.TryParseEnvironmentLink(ClientBaseTok + Path, ClientBaseTok, Tenant, EnvironmentName), 'Expected a valid environment link.');
        Assert.AreEqual(ExpectedTenant, Tenant, 'Unexpected guest tenant.');
        Assert.AreEqual(ExpectedEnvironment, EnvironmentName, 'Unexpected environment in the API route.');
    end;

    local procedure AssertInvalidLink(Link: Text)
    var
        Tenant: Text;
        EnvironmentName: Text;
    begin
        Assert.IsFalse(Core.TryParseEnvironmentLink(Link, ClientBaseTok, Tenant, EnvironmentName), 'Expected an invalid environment link.');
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
