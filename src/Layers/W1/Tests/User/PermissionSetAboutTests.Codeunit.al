namespace Microsoft.Security.AccessControl.Test;

using System.Security.AccessControl;
using System.Security.User;

codeunit 135802 "Permission Set About Tests"
{
    Subtype = Test;
    TestPermissions = Restrictive;

    var
        Assert: Codeunit Assert;
        LibraryLowerPermissions: Codeunit "Library - Lower Permissions";
        ExpectedTitle: Text;
        ExpectedText: Text;
        NoInformationLbl: Label 'No additional information is provided for this permission set.';
        PermissionSetUnavailableErr: Label 'This permission set is no longer available. Refresh the Permission Sets page and try again.';

    [Test]
    procedure ReaderPreservesCompleteText()
    var
        PermissionSetBuffer: Record "Permission Set Buffer";
        PermissionPagesMgt: Codeunit "Permission Pages Mgt.";
        AboutTitle: Text;
        AboutText: Text;
    begin
        LibraryLowerPermissions.SetRead();
        FindPermissionSet(PermissionSetBuffer, 'ABOUT READER BOTH');
        Assert.IsTrue(PermissionPagesMgt.ReadPermissionSetAbout(PermissionSetBuffer, AboutTitle, AboutText), 'The permission set must exist.');
        Assert.AreEqual('About reader title', AboutTitle, 'The runtime title must not be replaced by the caption.');
        Assert.AreEqual(LongAboutText(), AboutText, 'The complete multiline Unicode body must be preserved.');
        Assert.IsTrue(StrLen(AboutText) > 500, 'The fixture must exercise text longer than 500 characters.');
    end;

    [Test]
    procedure ReaderClearsValuesBetweenReads()
    var
        PermissionSetBuffer: Record "Permission Set Buffer";
        PermissionPagesMgt: Codeunit "Permission Pages Mgt.";
        AboutTitle: Text;
        AboutText: Text;
    begin
        LibraryLowerPermissions.SetRead();
        FindPermissionSet(PermissionSetBuffer, 'ABOUT READER BOTH');
        Assert.IsTrue(PermissionPagesMgt.ReadPermissionSetAbout(PermissionSetBuffer, AboutTitle, AboutText), 'Both properties must be readable.');

        FindPermissionSet(PermissionSetBuffer, 'ABOUT READER TITLE');
        Assert.IsTrue(PermissionPagesMgt.ReadPermissionSetAbout(PermissionSetBuffer, AboutTitle, AboutText), 'Title-only must be readable.');
        Assert.AreEqual('Title only', AboutTitle, 'The title must remain independent.');
        Assert.AreEqual('', AboutText, 'The previous body must be cleared.');

        FindPermissionSet(PermissionSetBuffer, 'ABOUT READER BODY');
        Assert.IsTrue(PermissionPagesMgt.ReadPermissionSetAbout(PermissionSetBuffer, AboutTitle, AboutText), 'Body-only must be readable.');
        Assert.AreEqual('', AboutTitle, 'The previous title must be cleared.');
        Assert.AreEqual('Body only', AboutText, 'The body must remain independent.');

        FindPermissionSet(PermissionSetBuffer, 'ABOUT READER LEGACY');
        Assert.IsTrue(PermissionPagesMgt.ReadPermissionSetAbout(PermissionSetBuffer, AboutTitle, AboutText), 'A legacy permission set still exists.');
        Assert.AreEqual('', AboutTitle, 'A legacy caption must not become an About title.');
        Assert.AreEqual('', AboutText, 'A legacy permission set must have no About body.');
    end;

    [Test]
    procedure ReaderUsesFullIdentity()
    var
        PermissionSetBuffer: Record "Permission Set Buffer";
        TenantPermissionSet: Record "Tenant Permission Set";
        PermissionPagesMgt: Codeunit "Permission Pages Mgt.";
        AboutTitle: Text;
        AboutText: Text;
        AppID: Guid;
        OriginalScope: Option;
    begin
        LibraryLowerPermissions.SetSecurity();
        FindPermissionSet(PermissionSetBuffer, 'ABOUT READER BOTH');
        AppID := PermissionSetBuffer."App ID";
        OriginalScope := PermissionSetBuffer.Scope;
        TenantPermissionSet."Role ID" := PermissionSetBuffer."Role ID";
        TenantPermissionSet.Insert();

        Assert.IsTrue(PermissionPagesMgt.ReadPermissionSetAbout(PermissionSetBuffer, AboutTitle, AboutText), 'The packaged row must be found.');
        Assert.AreEqual(LongAboutText(), AboutText, 'The packaged row must retain its body.');

        if PermissionSetBuffer.Scope = PermissionSetBuffer.Scope::System then
            PermissionSetBuffer.Scope := PermissionSetBuffer.Scope::Tenant
        else
            PermissionSetBuffer.Scope := PermissionSetBuffer.Scope::System;
        Assert.IsFalse(PermissionPagesMgt.ReadPermissionSetAbout(PermissionSetBuffer, AboutTitle, AboutText), 'A different scope must not match the same app and role ID.');

        PermissionSetBuffer.Scope := PermissionSetBuffer.Scope::Tenant;
        Clear(PermissionSetBuffer."App ID");
        Assert.IsTrue(PermissionPagesMgt.ReadPermissionSetAbout(PermissionSetBuffer, AboutTitle, AboutText), 'The same role ID in tenant scope must be found independently.');
        Assert.AreEqual('', AboutTitle, 'Tenant data must not borrow a packaged title.');
        Assert.AreEqual('', AboutText, 'Tenant data must not borrow a packaged body.');

        PermissionSetBuffer."App ID" := CreateGuid();
        Assert.IsFalse(PermissionPagesMgt.ReadPermissionSetAbout(PermissionSetBuffer, AboutTitle, AboutText), 'A different app must not match the same tenant role ID.');
        Assert.AreEqual('', AboutTitle, 'An unavailable app must clear the title.');
        Assert.AreEqual('', AboutText, 'An unavailable app must clear the body.');

        PermissionSetBuffer.Scope := OriginalScope;
        PermissionSetBuffer."App ID" := AppID;
        Assert.IsTrue(PermissionPagesMgt.ReadPermissionSetAbout(PermissionSetBuffer, AboutTitle, AboutText), 'The packaged row must still be readable after other identities.');
        Assert.AreEqual(LongAboutText(), AboutText, 'Repeated reads must not retain values from another identity.');
        TenantPermissionSet.Delete();
    end;

    [Test]
    procedure MissingAndBlankRowsDoNotReuseValues()
    var
        PermissionSetBuffer: Record "Permission Set Buffer";
        PermissionPagesMgt: Codeunit "Permission Pages Mgt.";
        AboutTitle: Text;
        AboutText: Text;
    begin
        LibraryLowerPermissions.SetRead();
        AboutTitle := 'Stale title';
        AboutText := 'Stale body';
        PermissionSetBuffer."Role ID" := 'ABOUT MISSING';
        Assert.IsFalse(PermissionPagesMgt.ReadPermissionSetAbout(PermissionSetBuffer, AboutTitle, AboutText), 'An unavailable row must not be reported as empty metadata.');
        Assert.AreEqual('', AboutTitle, 'An unavailable row must clear the title.');
        Assert.AreEqual('', AboutText, 'An unavailable row must clear the body.');
        asserterror PermissionPagesMgt.ShowPermissionSetAbout(PermissionSetBuffer);
        Assert.ExpectedError(PermissionSetUnavailableErr);

        Clear(PermissionSetBuffer);
        AboutTitle := 'Stale title';
        AboutText := 'Stale body';
        Assert.IsFalse(PermissionPagesMgt.ReadPermissionSetAbout(PermissionSetBuffer, AboutTitle, AboutText), 'A blank row cannot be opened.');
        Assert.AreEqual('', AboutTitle, 'A blank row must clear the title.');
        Assert.AreEqual('', AboutText, 'A blank row must clear the body.');
    end;

    [Test]
    [HandlerFunctions('AboutPageHandler')]
    procedure SelectedRowActionIsReadOnly()
    var
        PermissionSetBuffer: Record "Permission Set Buffer";
        TenantPermissionSet: Record "Tenant Permission Set";
        PermissionSets: TestPage "Permission Sets";
    begin
        LibraryLowerPermissions.SetRead();
        Assert.IsFalse(TenantPermissionSet.WritePermission(), 'The test must run without permission-set write authorization.');
        FindPermissionSet(PermissionSetBuffer, 'ABOUT READER BOTH');
        ExpectedTitle := 'About reader title';
        ExpectedText := LongAboutText();
        PermissionSets.OpenView();
        PermissionSets.Filter.SetFilter("Role ID", PermissionSetBuffer."Role ID");
        Assert.IsTrue(PermissionSets.First(), 'The packaged fixture must be listed.');
        Assert.IsTrue(PermissionSets.AboutPermissionSet.Enabled(), 'About must be enabled for an existing read-only row.');
        PermissionSets.AboutPermissionSet.Invoke();
        PermissionSets.Close();
    end;

    [Test]
    [HandlerFunctions('EmptyAboutPageHandler')]
    procedure LegacyRowShowsLocalizedEmptyState()
    var
        PermissionSetBuffer: Record "Permission Set Buffer";
        PermissionPagesMgt: Codeunit "Permission Pages Mgt.";
    begin
        LibraryLowerPermissions.SetRead();
        FindPermissionSet(PermissionSetBuffer, 'ABOUT READER LEGACY');
        PermissionPagesMgt.ShowPermissionSetAbout(PermissionSetBuffer);
    end;

    [Test]
    procedure PageValuesAreIndependentAndReplacePreviousValues()
    var
        PermissionSetAbout: Page "Permission Set About";
        AboutPage: TestPage "Permission Set About";
    begin
        LibraryLowerPermissions.SetRead();
        PermissionSetAbout.SetAbout('Old title', LongAboutText());
        PermissionSetAbout.SetAbout('Title only', '');
        AboutPage.Trap();
        PermissionSetAbout.Run();
        AboutPage.AboutTitle.AssertEquals('Title only');
        AboutPage.AboutText.AssertEquals('');
        Assert.IsFalse(AboutPage.NoInformation.Visible(), 'Title-only is not an empty state.');
        AboutPage.Close();

        Clear(PermissionSetAbout);
        PermissionSetAbout.SetAbout('', 'Body only');
        AboutPage.Trap();
        PermissionSetAbout.Run();
        AboutPage.AboutTitle.AssertEquals('');
        AboutPage.AboutText.AssertEquals('Body only');
        Assert.IsFalse(AboutPage.NoInformation.Visible(), 'Body-only is not an empty state.');
        AboutPage.Close();
    end;

    [Test]
    procedure NewRowDisablesAboutAction()
    var
        PermissionSets: TestPage "Permission Sets";
    begin
        LibraryLowerPermissions.SetSecurity();
        PermissionSets.OpenEdit();
        PermissionSets.New();
        Assert.IsFalse(PermissionSets.AboutPermissionSet.Enabled(), 'A new blank row must not offer About.');
        PermissionSets.Close();
    end;

    [Test]
    procedure SharedReaderClearsValuesForUnavailableIdentity()
    var
        PermissionSetBuffer: Record "Permission Set Buffer";
        PermissionSetAbout: Codeunit "Permission Set About";
        AboutTitle: Text;
        AboutText: Text;
    begin
        LibraryLowerPermissions.SetRead();
        FindPermissionSet(PermissionSetBuffer, 'ABOUT READER BOTH');
        Assert.IsTrue(PermissionSetAbout.Read(PermissionSetBuffer.Scope, PermissionSetBuffer."App ID", PermissionSetBuffer."Role ID", AboutTitle, AboutText), 'The shared reader must resolve the complete identity.');
        Assert.AreEqual('About reader title', AboutTitle, 'The shared reader must preserve the title.');
        Assert.AreEqual(LongAboutText(), AboutText, 'The shared reader must preserve the complete body.');

        Assert.IsFalse(PermissionSetAbout.Read(PermissionSetBuffer.Scope, CreateGuid(), PermissionSetBuffer."Role ID", AboutTitle, AboutText), 'The shared reader must not fall back to another app.');
        Assert.AreEqual('', AboutTitle, 'The shared reader must clear a previous title.');
        Assert.AreEqual('', AboutText, 'The shared reader must clear a previous body.');
        asserterror PermissionSetAbout.Show(PermissionSetBuffer.Scope, CreateGuid(), PermissionSetBuffer."Role ID");
        Assert.ExpectedError(PermissionSetUnavailableErr);
    end;

    [Test]
    [HandlerFunctions('AboutPageHandler')]
    procedure LookupActionReadsEachSelectedIdentityWithoutWrites()
    var
        PermissionSetBuffer: Record "Permission Set Buffer";
        TenantPermissionSet: Record "Tenant Permission Set";
        PermissionSetLookup: TestPage "Lookup Permission Set";
    begin
        LibraryLowerPermissions.SetRead();
        Assert.IsFalse(TenantPermissionSet.WritePermission(), 'The lookup must not require permission-set write authorization.');
        PermissionSetLookup.OpenView();
        FindPermissionSet(PermissionSetBuffer, 'ABOUT READER BOTH');
        PermissionSetLookup.Filter.SetFilter("Role ID", PermissionSetBuffer."Role ID");
        Assert.IsTrue(PermissionSetLookup.First(), 'The lookup must list the fixture.');
        ExpectedTitle := 'About reader title';
        ExpectedText := LongAboutText();
        PermissionSetLookup.AboutPermissionSet.Invoke();
        PermissionSetLookup."Role ID".AssertEquals(PermissionSetBuffer."Role ID");

        FindPermissionSet(PermissionSetBuffer, 'ABOUT READER TITLE');
        PermissionSetLookup.Filter.SetFilter("Role ID", PermissionSetBuffer."Role ID");
        Assert.IsTrue(PermissionSetLookup.First(), 'The lookup must list the title-only fixture.');
        ExpectedTitle := 'Title only';
        ExpectedText := '';
        PermissionSetLookup.AboutPermissionSet.Invoke();

        FindPermissionSet(PermissionSetBuffer, 'ABOUT READER BODY');
        PermissionSetLookup.Filter.SetFilter("Role ID", PermissionSetBuffer."Role ID");
        Assert.IsTrue(PermissionSetLookup.First(), 'The lookup must list the body-only fixture.');
        ExpectedTitle := '';
        ExpectedText := 'Body only';
        PermissionSetLookup.AboutPermissionSet.Invoke();
        PermissionSetLookup.Close();
    end;

    [Test]
    [HandlerFunctions('EmptyAboutPageHandler')]
    procedure LookupLegacyRowShowsEmptyState()
    var
        PermissionSetBuffer: Record "Permission Set Buffer";
        PermissionSetLookup: TestPage "Lookup Permission Set";
    begin
        LibraryLowerPermissions.SetRead();
        FindPermissionSet(PermissionSetBuffer, 'ABOUT READER LEGACY');
        PermissionSetLookup.OpenView();
        PermissionSetLookup.Filter.SetFilter("Role ID", PermissionSetBuffer."Role ID");
        Assert.IsTrue(PermissionSetLookup.First(), 'The legacy fixture must be listed.');
        PermissionSetLookup.AboutPermissionSet.Invoke();
        PermissionSetLookup.Close();
    end;

    [Test]
    procedure EmptyLookupDoesNotOpenAbout()
    var
        TenantPermissionSet: Record "Tenant Permission Set";
        PermissionSetLookup: TestPage "Lookup Permission Set";
    begin
        LibraryLowerPermissions.SetRead();
        Assert.IsFalse(TenantPermissionSet.WritePermission(), 'The empty lookup must be safe without permission-set write authorization.');
        PermissionSetLookup.OpenView();
        PermissionSetLookup.Filter.SetFilter("Role ID", 'ABOUT MISSING');
        Assert.IsFalse(PermissionSetLookup.First(), 'The filtered lookup must be empty.');
        PermissionSetLookup.AboutPermissionSet.Invoke();
        Assert.IsFalse(PermissionSetLookup.First(), 'The empty action must not change the lookup selection.');
        PermissionSetLookup.Close();
    end;

    [Test]
    [HandlerFunctions('AboutPageHandler')]
    procedure BaseAppLookupPreservesSelectedIdentity()
    var
        PermissionSetBuffer: Record "Permission Set Buffer";
        PermissionSetList: TestPage "Permission Set List";
    begin
        LibraryLowerPermissions.SetRead();
        FindPermissionSet(PermissionSetBuffer, 'ABOUT READER BOTH');
        ExpectedTitle := 'About reader title';
        ExpectedText := LongAboutText();
        PermissionSetList.OpenView();
        PermissionSetList.Filter.SetFilter("Role ID", PermissionSetBuffer."Role ID");
        Assert.IsTrue(PermissionSetList.First(), 'The BaseApp lookup must list the fixture.');
        PermissionSetList.AboutPermissionSet.Invoke();
        PermissionSetList.PermissionSet.AssertEquals(PermissionSetBuffer."Role ID");
        PermissionSetList.Close();
    end;

    [Test]
    [HandlerFunctions('AboutPageHandler')]
    procedure AssignmentActionUsesFullIdentityWithoutWrites()
    var
        AccessControl: Record "Access Control";
        PermissionSetBuffer: Record "Permission Set Buffer";
        TenantPermissionSet: Record "Tenant Permission Set";
        UserPermissionSets: TestPage "User Permission Sets";
    begin
        LibraryLowerPermissions.SetSecurity();
        FindPermissionSet(PermissionSetBuffer, 'ABOUT READER BOTH');
        AccessControl."User Security ID" := UserSecurityId();
        AccessControl.Scope := PermissionSetBuffer.Scope;
        AccessControl."App ID" := PermissionSetBuffer."App ID";
        AccessControl."Role ID" := PermissionSetBuffer."Role ID";
        AccessControl.Insert();

        LibraryLowerPermissions.SetRead();
        Assert.IsFalse(TenantPermissionSet.WritePermission(), 'Reading assignment About must not require permission-set writes.');
        ExpectedTitle := 'About reader title';
        ExpectedText := LongAboutText();
        UserPermissionSets.OpenView();
        UserPermissionSets.GoToRecord(AccessControl);
        UserPermissionSets.AboutPermissionSet.Invoke();
        UserPermissionSets.PermissionSet.AssertEquals(AccessControl."Role ID");
        UserPermissionSets.Close();
    end;

    [Test]
    [HandlerFunctions('AboutPageHandler')]
    procedure AssignmentPartsFollowOverviewPermissionIdentity()
    var
        PermissionSetBuffer: Record "Permission Set Buffer";
        PermissionsOverview: TestPage "Permissions Overview";
    begin
        LibraryLowerPermissions.SetSecurity();
        PermissionsOverview.OpenView();
        FindPermissionSet(PermissionSetBuffer, 'ABOUT READER BOTH');
        PermissionsOverview.Filter.SetFilter("Role ID", PermissionSetBuffer."Role ID");
        Assert.IsTrue(PermissionsOverview.First(), 'The fixture must have an expanded permission row.');
        ExpectedTitle := 'About reader title';
        ExpectedText := LongAboutText();
        PermissionsOverview.AboutPermissionSet.Invoke();
        PermissionsOverview.PermissionSetUsers.AboutPermissionSet.Invoke();
        PermissionsOverview.PermissionSetSecurityGroups.AboutPermissionSet.Invoke();

        FindPermissionSet(PermissionSetBuffer, 'ABOUT READER TITLE');
        PermissionsOverview.Filter.SetFilter("Role ID", PermissionSetBuffer."Role ID");
        Assert.IsTrue(PermissionsOverview.First(), 'The title-only fixture must have an expanded permission row.');
        ExpectedTitle := 'Title only';
        ExpectedText := '';
        PermissionsOverview.PermissionSetUsers.AboutPermissionSet.Invoke();
        PermissionsOverview.PermissionSetSecurityGroups.AboutPermissionSet.Invoke();
        PermissionsOverview.Close();
    end;

    [Test]
    procedure ChangedSetMissingSourceReportsUnavailable()
    var
        PermissionSetLink: Record "Permission Set Link";
        ChangedPermissionSetList: TestPage "Changed Permission Set List";
    begin
        LibraryLowerPermissions.SetOutsideO365Scope();
        PermissionSetLink."Permission Set ID" := 'ABOUT MISSING';
        PermissionSetLink."Linked Permission Set ID" := 'ABOUT COPY';
        PermissionSetLink.Insert();
        LibraryLowerPermissions.SetRead();
        Assert.IsFalse(PermissionSetLink.WritePermission(), 'Inspecting a changed permission set must not require link write authorization.');

        ChangedPermissionSetList.OpenView();
        ChangedPermissionSetList.GoToRecord(PermissionSetLink);
        asserterror ChangedPermissionSetList.AboutPermissionSet.Invoke();
        Assert.ExpectedError(PermissionSetUnavailableErr);
        ChangedPermissionSetList.Close();
    end;

    [Test]
    [HandlerFunctions('EmptyAboutPageHandler')]
    procedure ChangedSetCopiedAboutUsesTenantIdentity()
    var
        PermissionSetBuffer: Record "Permission Set Buffer";
        PermissionSetLink: Record "Permission Set Link";
        TenantPermissionSet: Record "Tenant Permission Set";
        ChangedPermissionSetList: TestPage "Changed Permission Set List";
    begin
        LibraryLowerPermissions.SetOutsideO365Scope();
        FindPermissionSet(PermissionSetBuffer, 'ABOUT READER BOTH');
        TenantPermissionSet."Role ID" := PermissionSetBuffer."Role ID";
        TenantPermissionSet.Insert();
        PermissionSetLink."Permission Set ID" := PermissionSetBuffer."Role ID";
        PermissionSetLink."Linked Permission Set ID" := TenantPermissionSet."Role ID";
        PermissionSetLink.Insert();
        LibraryLowerPermissions.SetRead();
        Assert.IsFalse(TenantPermissionSet.WritePermission(), 'Inspecting the copied permission set must not require permission-set write authorization.');

        ChangedPermissionSetList.OpenView();
        ChangedPermissionSetList.GoToRecord(PermissionSetLink);
        ChangedPermissionSetList.AboutCopiedPermissionSet.Invoke();
        ChangedPermissionSetList.Close();
    end;

    [ModalPageHandler]
    procedure AboutPageHandler(var AboutPage: TestPage "Permission Set About")
    begin
        AboutPage.AboutTitle.AssertEquals(ExpectedTitle);
        AboutPage.AboutText.AssertEquals(ExpectedText);
        Assert.IsFalse(AboutPage.AboutTitle.Editable(), 'The About title must be read-only.');
        Assert.IsFalse(AboutPage.AboutText.Editable(), 'The About body must be read-only.');
        Assert.IsFalse(AboutPage.NoInformation.Visible(), 'Populated metadata must not show the empty state.');
    end;

    [ModalPageHandler]
    procedure EmptyAboutPageHandler(var AboutPage: TestPage "Permission Set About")
    begin
        AboutPage.AboutTitle.AssertEquals('');
        AboutPage.AboutText.AssertEquals('');
        Assert.IsTrue(AboutPage.NoInformation.Visible(), 'Legacy metadata must show the empty state.');
        AboutPage.NoInformation.AssertEquals(NoInformationLbl);
    end;

    local procedure FindPermissionSet(var PermissionSetBuffer: Record "Permission Set Buffer"; RoleID: Code[20])
    var
        AggregatePermissionSet: Record "Aggregate Permission Set";
        CurrentModule: ModuleInfo;
    begin
        NavApp.GetCurrentModuleInfo(CurrentModule);
        AggregatePermissionSet.SetRange("App ID", CurrentModule.Id());
        AggregatePermissionSet.SetRange("Role ID", RoleID);
        AggregatePermissionSet.FindFirst();
        PermissionSetBuffer.TransferFields(AggregatePermissionSet);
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
