// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.API.V2.Test;

using Microsoft.API.V2;
using System.Security.AccessControl;
using System.Utilities;

codeunit 139935 "APIV2 Permission About E2E"
{
    Subtype = Test;
    TestHttpRequestPolicy = AllowAllOutboundRequests;
    TestType = IntegrationTest;
    TestPermissions = Disabled;
    RequiredTestIsolation = Disabled;

    var
        Assert: Codeunit Assert;
        LibraryGraphMgt: Codeunit "Library - Graph Mgt";
        LibraryPermissions: Codeunit "Library - Permissions";

    [Test]
    procedure AccessControlsPreserveAboutAcrossRows()
    begin
        VerifyAssignmentResponse(Page::"APIV2 - Access Control", 'accessControls');
    end;

    [Test]
    procedure UserPermissionsClearLegacyAndUnavailableAbout()
    begin
        VerifyAssignmentResponse(Page::"APIV2 - Aut. User Permissions", 'userPermissions');
    end;

    [Test]
    procedure AggregateLegacyRowHasEmptyAbout()
    var
        TenantPermissionSet: Record "Tenant Permission Set";
        NullGuid: Guid;
        Rows: JsonArray;
        Row: JsonToken;
        TargetUrl: Text;
    begin
        CreateTenantPermissionSet(TenantPermissionSet);
        Commit();

        TargetUrl := FilteredUrl(Page::"APIV2 - Permission Sets", 'aggregatePermissionSets', StrSubstNo('roleId eq ''%1''', TenantPermissionSet."Role ID"));
        GetRows(TargetUrl, Rows);
        Assert.AreEqual(1, Rows.Count(), 'The unique tenant permission set must be returned.');
        Rows.Get(0, Row);
        VerifyAbout(Row.AsObject(), NullGuid, '', '');

        TenantPermissionSet.Delete(true);
        Commit();
    end;

    local procedure VerifyAssignmentResponse(ApiPageId: Integer; EntitySetName: Text)
    var
        User: Record User;
        TenantPermissionSet: Record "Tenant Permission Set";
        AccessControl: Record "Access Control";
        CurrentModule: ModuleInfo;
        Rows: JsonArray;
        Row: JsonToken;
        NullGuid: Guid;
        TargetUrl: Text;
    begin
        NavApp.GetCurrentModuleInfo(CurrentModule);
        LibraryPermissions.CreateUser(User, '', false);
        CreateTenantPermissionSet(TenantPermissionSet);
        InsertAssignment(User."User Security ID", 'API ABOUT A BOTH', CurrentModule.Id(), AccessControl.Scope::System);
        InsertAssignment(User."User Security ID", 'API ABOUT B TITLE', CurrentModule.Id(), AccessControl.Scope::System);
        InsertAssignment(User."User Security ID", TenantPermissionSet."Role ID", NullGuid, AccessControl.Scope::Tenant);
        InsertAssignment(User."User Security ID", 'API ABOUT Z MISSING', CurrentModule.Id(), AccessControl.Scope::System);
        Commit();

        TargetUrl := FilteredUrl(ApiPageId, EntitySetName, 'userSecurityId eq ' + LibraryGraphMgt.StripBrackets(Format(User."User Security ID")));
        GetRows(TargetUrl, Rows);
        Assert.AreEqual(4, Rows.Count(), 'About must not hide an unavailable assignment.');
        Rows.Get(0, Row);
        VerifyAbout(Row.AsObject(), CurrentModule.Id(), 'API title', LongAboutText());
        Rows.Get(1, Row);
        VerifyAbout(Row.AsObject(), CurrentModule.Id(), 'API title only', '');
        Rows.Get(2, Row);
        VerifyAbout(Row.AsObject(), NullGuid, '', '');
        Rows.Get(3, Row);
        VerifyAbout(Row.AsObject(), CurrentModule.Id(), '', '');

        AccessControl.SetRange("User Security ID", User."User Security ID");
        AccessControl.DeleteAll(true);
        User.Delete(true);
        TenantPermissionSet.Delete(true);
        Commit();
    end;

    local procedure InsertAssignment(UserId: Guid; RoleId: Code[20]; AppId: Guid; PermissionScope: Option System,Tenant)
    var
        AccessControl: Record "Access Control";
    begin
        AccessControl."User Security ID" := UserId;
        AccessControl."Role ID" := RoleId;
        AccessControl."App ID" := AppId;
        AccessControl.Scope := PermissionScope;
        AccessControl.Insert(true);
    end;

    local procedure CreateTenantPermissionSet(var TenantPermissionSet: Record "Tenant Permission Set")
    begin
        TenantPermissionSet.Init();
        TenantPermissionSet."Role ID" := 'API ABOUT C ' + CopyStr(DelChr(Format(CreateGuid()), '=', '{}-'), 1, 8);
        TenantPermissionSet.Insert(true);
    end;

    local procedure FilteredUrl(ApiPageId: Integer; EntitySetName: Text; FilterText: Text): Text
    var
        Uri: Codeunit Uri;
        UriBuilder: Codeunit "Uri Builder";
    begin
        UriBuilder.Init(LibraryGraphMgt.CreateTargetURL('', ApiPageId, EntitySetName));
        UriBuilder.AddQueryParameter('$filter', FilterText);
        UriBuilder.AddQueryParameter('$orderby', 'roleId');
        UriBuilder.GetUri(Uri);
        exit(Uri.GetAbsoluteUri());
    end;

    local procedure GetRows(TargetUrl: Text; var Rows: JsonArray)
    var
        Response: Text;
        Root: JsonObject;
        Value: JsonToken;
    begin
        LibraryGraphMgt.GetFromWebService(Response, TargetUrl);
        Assert.IsTrue(Root.ReadFrom(Response), 'The response must be JSON.');
        Assert.IsTrue(Root.Get('value', Value), 'The response must contain the collection.');
        Rows := Value.AsArray();
    end;

    local procedure VerifyAbout(Row: JsonObject; ExpectedAppId: Guid; ExpectedTitle: Text; ExpectedText: Text)
    var
        Value: JsonToken;
        ActualAppId: Guid;
    begin
        Assert.IsTrue(Row.Get('appId', Value), 'The response must retain the permission-set app identity.');
        Evaluate(ActualAppId, Value.AsValue().AsText());
        Assert.AreEqual(ExpectedAppId, ActualAppId, 'About must use the assigned app.');
        Assert.IsFalse(Row.Contains('aboutAvailable'), 'The API contract must not add an availability field.');
        Assert.IsTrue(Row.Get('aboutTitle', Value), 'The About title must be exposed.');
        Assert.AreEqual(ExpectedTitle, Value.AsValue().AsText(), 'The complete title must be independent of other rows.');
        Assert.IsTrue(Row.Get('aboutText', Value), 'The About body must be exposed.');
        Assert.AreEqual(ExpectedText, Value.AsValue().AsText(), 'JSON must preserve the complete plain multiline Unicode text.');
    end;

    local procedure LongAboutText(): Text
    var
        CarriageReturn: Char;
        LineFeed: Char;
    begin
        CarriageReturn := 13;
        LineFeed := 10;
        exit(
            'Read the complete permission-set description without shortening it. This first paragraph deliberately extends beyond the historical five hundred character boundary so that a reader using a bounded text variable, a single line read, or a caption fallback cannot pass this scenario. The application must preserve every character returned by the runtime, including punctuation, paragraph boundaries, and text after the boundary. This sentence adds sufficient content to make truncation observable rather than relying on a short representative example.' +
            Format(CarriageReturn) + Format(LineFeed) +
            'Second paragraph: æøå 日本語 Ελληνικά. Plain text, not **Markdown** or <b>HTML</b>.');
    end;
}
