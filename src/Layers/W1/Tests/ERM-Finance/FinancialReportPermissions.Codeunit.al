codeunit 134936 "Financial Report Permissions"
{
    Subtype = Test;
    TestPermissions = Disabled;
    EventSubscriberInstance = Manual;

    trigger OnRun()
    begin
        BindSubscription(PermissionLifecycleSubscriber);
    end;

    var
        Assert: Codeunit Assert;
        LibraryLowerPermissions: Codeunit "Library - Lower Permissions";
        PermissionsMock: Codeunit System.TestLibraries.Security.AccessControl."Permissions Mock";
        PermissionLifecycleSubscriber: Codeunit "Financial Report Permissions";
        BeforeTestFunctionName: Text[128];
        MockStoppedBeforeTest: Boolean;
        PermissionMockRequiredErr: Label 'The test runner must initialize permission mocking before each test.';
        PermissionMockCleanupErr: Label 'The previous permission scope did not clean up permission mocking.';
        PermissionLifecycleNotObservedErr: Label 'The test runner did not invoke the permission lifecycle callback.';
        StatusWritePermissionErr: Label 'The effective status-write permission is incorrect.';

    [Test]
    procedure PermissionMockInitializedByRunner()
    var
        FinancialReportStatus: Record "Financial Report Status";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] The runner supplies an active permission mock and real permission changes.
        Initialize('PermissionMockInitializedByRunner');

        // [GIVEN] Full financial access permits status writes.
        LibraryLowerPermissions.SetO365Full();
        Assert.IsTrue(FinancialReportStatus.WritePermission(), StatusWritePermissionErr);

        // [WHEN] The test switches to read-only access.
        LibraryLowerPermissions.SetRead();

        // [THEN] Status-write permission is removed.
        Assert.IsFalse(FinancialReportStatus.WritePermission(), StatusWritePermissionErr);
    end;

    [Test]
    procedure PermissionMockRestoresPermissionsAcrossScopes()
    var
        FinancialReportStatus: Record "Financial Report Status";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] A completed scope restores original permissions and cannot contaminate the next scope.
        Initialize('PermissionMockRestoresPermissionsAcrossScopes');

        // [GIVEN] The previous test left no restricted permission assignments.
        Assert.IsTrue(FinancialReportStatus.WritePermission(), StatusWritePermissionErr);
        LibraryLowerPermissions.SetRead();
        Assert.IsFalse(FinancialReportStatus.WritePermission(), StatusWritePermissionErr);

        // [WHEN] The restricted scope ends.
        LibraryLowerPermissions.StopLoggingNAVPermissions();

        // [THEN] Original permissions are restored.
        Assert.IsFalse(PermissionsMock.IsStarted(), PermissionMockCleanupErr);
        Assert.IsTrue(FinancialReportStatus.WritePermission(), StatusWritePermissionErr);

        // [WHEN] A new restricted scope starts.
        LibraryLowerPermissions.StartLoggingNAVPermissions();
        LibraryLowerPermissions.SetRead();

        // [THEN] The new scope independently restricts writes.
        Assert.IsTrue(PermissionsMock.IsStarted(), PermissionMockRequiredErr);
        Assert.IsFalse(FinancialReportStatus.WritePermission(), StatusWritePermissionErr);
    end;

    local procedure Initialize(FunctionName: Text[128])
    begin
        Assert.IsTrue(PermissionsMock.IsStarted(), PermissionMockRequiredErr);
        PermissionLifecycleSubscriber.VerifyBeforeTestFunction(FunctionName);
    end;

    procedure VerifyBeforeTestFunction(FunctionName: Text[128])
    begin
        Assert.AreEqual(FunctionName, BeforeTestFunctionName, PermissionLifecycleNotObservedErr);
        Assert.IsTrue(MockStoppedBeforeTest, PermissionMockCleanupErr);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Test Proxy", 'OnBeforeTestFunctionRun', '', false, false)]
    local procedure ObserveBeforeTestFunction(CodeunitID: Integer; CodeunitName: Text[30]; FunctionName: Text[128]; FunctionTestPermissions: TestPermissions)
    begin
        if CodeunitID <> Codeunit::"Financial Report Permissions" then
            exit;
        BeforeTestFunctionName := FunctionName;
        MockStoppedBeforeTest := not PermissionsMock.IsStarted();
    end;
}
