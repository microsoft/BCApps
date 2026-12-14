// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Finance.GeneralLedger.Reports;

using Microsoft.Finance.GeneralLedger.Account;
using Microsoft.Finance.RoleCenters;
using Microsoft.RoleCenters;
using System.TestLibraries.Utilities;

codeunit 148175 "FI G/L Register Reports UI"
{
    Subtype = Test;
    TestPermissions = Disabled;

    trigger OnRun()
    begin
        // [FEATURE] [FI] [G/L Register] [UI]
    end;

    var
        LibraryERM: Codeunit "Library - ERM";
        LibraryApplicationArea: Codeunit "Library - Application Area";
        LibraryVariableStorage: Codeunit "Library - Variable Storage";
        Assert: Codeunit Assert;

    [Test]
    [HandlerFunctions('NewReportRequestPageHandler')]
    procedure EnabledRoleCenterActionsRouteNewReport()
    var
#if not CLEAN30
        FeatureHandler: Codeunit "FI GLRegister Feature Handler";
#endif
        AccountingManagerRoleCenter: TestPage "Accounting Manager Role Center";
        BookkeeperRoleCenter: TestPage "Bookkeeper Role Center";
        CEOAndPresidentRoleCenter: TestPage "CEO and President Role Center";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 653660] Enabled Role Center actions and the Finance Manager launcher route to the replacement report.
        Initialize();

        // [GIVEN] The basic application area and the replacement report are enabled.
        LibraryApplicationArea.EnableBasicSetup();
#if not CLEAN30
        BindFeature(FeatureHandler, true);
#endif
        AccountingManagerRoleCenter.OpenView();
        BookkeeperRoleCenter.OpenView();
        CEOAndPresidentRoleCenter.OpenView();
        Commit();

        // [WHEN] Each accessible Role Center action and the Finance Manager launcher runs.
        RunRoleCenterActionsAndLauncher(AccountingManagerRoleCenter, BookkeeperRoleCenter, CEOAndPresidentRoleCenter);

        // [THEN] All four routes open the replacement report and retain the standard actions.
        VerifyReportRoutes(Report::"FI G/L Register", 4);
        VerifyRoleCenterActions(AccountingManagerRoleCenter, BookkeeperRoleCenter, CEOAndPresidentRoleCenter);
        AccountingManagerRoleCenter.Close();
        BookkeeperRoleCenter.Close();
        CEOAndPresidentRoleCenter.Close();
#if not CLEAN30
        UnbindSubscription(FeatureHandler);
#endif
        LibraryApplicationArea.DisableApplicationAreaSetup();
        LibraryVariableStorage.AssertEmpty();
    end;

    [Test]
    [HandlerFunctions('NewReportRequestPageHandler')]
    procedure EnabledLauncherOpensNewRequestPage()
    var
#if not CLEAN30
        FeatureHandler: Codeunit "FI GLRegister Feature Handler";
#endif
        FIGLRegisterLauncher: Codeunit "FI G/L Register Launcher";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 653660] The enabled launcher opens the replacement report request page.
        Initialize();

        // [GIVEN] The replacement Finnish report is enabled.
#if not CLEAN30
        BindFeature(FeatureHandler, true);
#endif
        Commit();

        // [WHEN] The report launcher runs.
        FIGLRegisterLauncher.Run();

        // [THEN] Only the replacement report request page opens.
        VerifyReportRoutes(Report::"FI G/L Register", 1);
#if not CLEAN30
        UnbindSubscription(FeatureHandler);
#endif
        LibraryVariableStorage.AssertEmpty();
    end;

    [Test]
    procedure EnabledAccountCardKeepsStandardReport()
    var
        GLAccount: Record "G/L Account";
#if not CLEAN30
        FeatureHandler: Codeunit "FI GLRegister Feature Handler";
#endif
        GLAccountCard: TestPage "G/L Account Card";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 653660] The enabled Finnish account-card action does not replace the standard report.
        Initialize();

        // [GIVEN] G/L account A exists and the replacement Finnish report is enabled.
#if not CLEAN30
        BindFeature(FeatureHandler, true);
#endif
        LibraryERM.CreateGLAccount(GLAccount);

        // [WHEN] The G/L Account Card opens for A.
        GLAccountCard.OpenEdit();
        GLAccountCard.GoToRecord(GLAccount);

        // [THEN] The replacement Finnish and standard actions remain visible, without a duplicate legacy action.
        VerifyAccountCardActions(GLAccountCard, true);
        GLAccountCard.Close();
#if not CLEAN30
        UnbindSubscription(FeatureHandler);
#endif
        LibraryVariableStorage.AssertEmpty();
    end;

#if not CLEAN30
    [Test]
    [HandlerFunctions('LegacyReportRequestPageHandler')]
    procedure DisabledRoleCenterActionsRouteLegacyReport()
    var
        FeatureHandler: Codeunit "FI GLRegister Feature Handler";
        AccountingManagerRoleCenter: TestPage "Accounting Manager Role Center";
        BookkeeperRoleCenter: TestPage "Bookkeeper Role Center";
        CEOAndPresidentRoleCenter: TestPage "CEO and President Role Center";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 653660] Disabled Role Center actions and the Finance Manager launcher retain the legacy report.
        Initialize();

        // [GIVEN] The basic application area is enabled and the Finnish feature is disabled.
        LibraryApplicationArea.EnableBasicSetup();
        BindFeature(FeatureHandler, false);
        AccountingManagerRoleCenter.OpenView();
        BookkeeperRoleCenter.OpenView();
        CEOAndPresidentRoleCenter.OpenView();
        Commit();

        // [WHEN] Each accessible Role Center action and the Finance Manager launcher runs.
        RunRoleCenterActionsAndLauncher(AccountingManagerRoleCenter, BookkeeperRoleCenter, CEOAndPresidentRoleCenter);

        // [THEN] All four routes open the legacy report without duplicate actions.
#pragma warning disable AL0432
        VerifyReportRoutes(Report::"G/L Register FI", 4);
#pragma warning restore AL0432
        VerifyRoleCenterActions(AccountingManagerRoleCenter, BookkeeperRoleCenter, CEOAndPresidentRoleCenter);
        AccountingManagerRoleCenter.Close();
        BookkeeperRoleCenter.Close();
        CEOAndPresidentRoleCenter.Close();
        UnbindSubscription(FeatureHandler);
        LibraryApplicationArea.DisableApplicationAreaSetup();
        LibraryVariableStorage.AssertEmpty();
    end;

    [Test]
    procedure DisabledAccountCardKeepsLegacyReport()
    var
        GLAccount: Record "G/L Account";
        FeatureHandler: Codeunit "FI GLRegister Feature Handler";
        GLAccountCard: TestPage "G/L Account Card";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 653660] The disabled account card retains both legacy Finnish and standard reports.
        Initialize();

        // [GIVEN] G/L account A exists and the Finnish feature is disabled.
        BindFeature(FeatureHandler, false);
        LibraryERM.CreateGLAccount(GLAccount);

        // [WHEN] The G/L Account Card opens for A.
        GLAccountCard.OpenEdit();
        GLAccountCard.GoToRecord(GLAccount);

        // [THEN] The legacy Finnish and standard actions remain visible, while the replacement is hidden.
        VerifyAccountCardActions(GLAccountCard, false);
        GLAccountCard.Close();
        UnbindSubscription(FeatureHandler);
        LibraryVariableStorage.AssertEmpty();
    end;

    [Test]
    [HandlerFunctions('LegacyReportRequestPageHandler')]
    procedure DisabledLauncherOpensLegacyRequestPage()
    var
        FeatureHandler: Codeunit "FI GLRegister Feature Handler";
        FIGLRegisterLauncher: Codeunit "FI G/L Register Launcher";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 653660] The disabled launcher retains the legacy report request page.
        Initialize();

        // [GIVEN] The Finnish feature is disabled.
        BindFeature(FeatureHandler, false);
        Commit();

        // [WHEN] The report launcher runs.
        FIGLRegisterLauncher.Run();

        // [THEN] Only the legacy report request page opens.
#pragma warning disable AL0432
        VerifyReportRoutes(Report::"G/L Register FI", 1);
#pragma warning restore AL0432
        UnbindSubscription(FeatureHandler);
        LibraryVariableStorage.AssertEmpty();
    end;
#endif

    local procedure Initialize()
    begin
        LibraryVariableStorage.Clear();
    end;

#if not CLEAN30
    local procedure BindFeature(var FeatureHandler: Codeunit "FI GLRegister Feature Handler"; Enabled: Boolean)
    begin
        FeatureHandler.SetEnabled(Enabled);
        BindSubscription(FeatureHandler);
    end;
#endif

    local procedure RunRoleCenterActionsAndLauncher(var AccountingManagerRoleCenter: TestPage "Accounting Manager Role Center"; var BookkeeperRoleCenter: TestPage "Bookkeeper Role Center"; var CEOAndPresidentRoleCenter: TestPage "CEO and President Role Center")
    var
        FIGLRegisterLauncher: Codeunit "FI G/L Register Launcher";
    begin
        AccountingManagerRoleCenter.FIGLRegister.Invoke();
        BookkeeperRoleCenter.FIGLRegister.Invoke();
        CEOAndPresidentRoleCenter.FIGLRegister.Invoke();
        // TestPage cannot expose Finance Manager Sections actions; coverage uses the verified codeunit binding.
        FIGLRegisterLauncher.Run();
    end;

    local procedure VerifyReportRoutes(ReportId: Integer; ExpectedCount: Integer)
    var
        RouteIndex: Integer;
    begin
        for RouteIndex := 1 to ExpectedCount do
            Assert.AreEqual(ReportId, LibraryVariableStorage.DequeueInteger(), 'Each route must open the report selected by the feature state.');
    end;

    local procedure VerifyRoleCenterActions(var AccountingManagerRoleCenter: TestPage "Accounting Manager Role Center"; var BookkeeperRoleCenter: TestPage "Bookkeeper Role Center"; var CEOAndPresidentRoleCenter: TestPage "CEO and President Role Center")
    begin
        Assert.IsTrue(AccountingManagerRoleCenter.FIGLRegister.Visible(), 'Accounting Manager must show the replacement Finnish action.');
        Assert.IsTrue(AccountingManagerRoleCenter."Balance Comp. - Prev. Y&ear".Visible(), 'Accounting Manager must retain its standard balance report.');
        Assert.IsTrue(BookkeeperRoleCenter.FIGLRegister.Visible(), 'Bookkeeper must show the replacement Finnish action.');
        Assert.IsTrue(BookkeeperRoleCenter."Balance C&omp. . Prev. Year".Visible(), 'Bookkeeper must retain its standard balance report.');
        Assert.IsTrue(CEOAndPresidentRoleCenter.FIGLRegister.Visible(), 'CEO and President must show the replacement Finnish action.');
        Assert.IsTrue(CEOAndPresidentRoleCenter."&Fiscal Year Balance".Visible(), 'CEO and President must retain its standard balance report.');
#if not CLEAN30
#pragma warning disable AL0432
        Assert.IsFalse(AccountingManagerRoleCenter."G/L &Register FI".Visible(), 'Accounting Manager must hide the legacy Finnish action.');
        Assert.IsFalse(BookkeeperRoleCenter."G/L Register FI".Visible(), 'Bookkeeper must hide the legacy Finnish action.');
        Assert.IsFalse(CEOAndPresidentRoleCenter."G/L &Register FI".Visible(), 'CEO and President must hide the legacy Finnish action.');
#pragma warning restore AL0432
#endif
    end;

    local procedure VerifyAccountCardActions(var GLAccountCard: TestPage "G/L Account Card"; FeatureEnabled: Boolean)
    begin
        Assert.AreEqual(FeatureEnabled, GLAccountCard.FIGLRegister.Visible(), 'The replacement Finnish action must follow the feature state.');
        Assert.IsTrue(GLAccountCard.Action1900210206.Visible(), 'The standard G/L Register action must remain visible.');
#if not CLEAN30
#pragma warning disable AL0432
        Assert.AreEqual(not FeatureEnabled, GLAccountCard."G/L Register FI".Visible(), 'The legacy Finnish action must have complementary visibility.');
#pragma warning restore AL0432
#endif
    end;

    [RequestPageHandler]
    procedure NewReportRequestPageHandler(var FIGLRegister: TestRequestPage "FI G/L Register")
    begin
        LibraryVariableStorage.Enqueue(Report::"FI G/L Register");
        FIGLRegister.Cancel().Invoke();
    end;

#if not CLEAN30
#pragma warning disable AL0432
    [RequestPageHandler]
    procedure LegacyReportRequestPageHandler(var GLRegisterFI: TestRequestPage "G/L Register FI")
    begin
        LibraryVariableStorage.Enqueue(Report::"G/L Register FI");
        GLRegisterFI.Cancel().Invoke();
    end;
#pragma warning restore AL0432
#endif
}
