// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Bank.Payment;

#if not CLEAN30
using Microsoft.Bank.BankAccount;
using Microsoft.Bank.Setup;
#endif
using Microsoft.Finance.GeneralLedger.Journal;
#if not CLEAN30
using System.Environment.Configuration;
using System.TestLibraries.Upgrade;
using System.Upgrade;
#endif

codeunit 148236 "Banking FI Feature Tests"
{
    Subtype = Test;
    TestPermissions = Disabled;
    EventSubscriberInstance = Manual;

#if not CLEAN30
    var
        LibraryBankingFixture: Codeunit "Library - Banking FI";
        LibraryUtility: Codeunit "Library - Utility";

    [Test]
    procedure MigratedPaymentCannotBeExportedFromRetainedLegacyCopy()
    var
#pragma warning disable AL0432
        LegacyPayment: Record "Ref. Payment - Exported";
#pragma warning restore AL0432
        ReplacementPayment: Record "Ref. Payment - Exported FI";
        UpgradeTag: Codeunit "Upgrade Tag";
        Tags: Codeunit "Banking Payments Tags FI";
        Assert: Codeunit Assert;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] Retained legacy data cannot be re-exported after the replacement has transferred the payment.
        RemoveMigrationTag();

        // [GIVEN] A stale legacy row and its already transferred replacement, without executing migration.
#pragma warning disable AL0432
        LegacyPayment."No." := GetAvailablePaymentNo();
        LegacyPayment.Transferred := false;
        LegacyPayment.Insert();
        ReplacementPayment."No." := LegacyPayment."No.";
#pragma warning restore AL0432
        ReplacementPayment.Transferred := true;
        ReplacementPayment.Insert();
        UpgradeTag.SetUpgradeTag(Tags.GetMigrationTag());
        Commit();

        // [WHEN] A caller invokes the legacy table's public export entry point directly.
#pragma warning disable AL0432
        asserterror LegacyPayment.ExportToFile();
#pragma warning restore AL0432

        // [THEN] Rejection occurs before even resolving the old bank setup.
        Assert.ExpectedError('Legacy Finnish banking processing is unavailable after cutover');
        Assert.ExpectedErrorCode('Dialog');
#pragma warning disable AL0432
        LegacyPayment.Get(ReplacementPayment."No.");
        Assert.IsFalse(LegacyPayment.Transferred, 'Rejection must not mutate retained legacy history.');
#pragma warning restore AL0432
        ReplacementPayment.Get(ReplacementPayment."No.");
        Assert.IsTrue(ReplacementPayment.Transferred, 'The replacement transfer state must remain unchanged.');
    end;

    [Test]
    procedure LegacyExportReportsRejectDirectInvocationAfterCutover()
    var
        UpgradeTag: Codeunit "Upgrade Tag";
        Tags: Codeunit "Banking Payments Tags FI";
        Assert: Codeunit Assert;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] Direct legacy export reports reject a completed banking cutover.

        // [GIVEN] The functional fixture has a completed cutover marker.
        RemoveMigrationTag();
        UpgradeTag.SetUpgradeTag(Tags.GetMigrationTag());
        Commit();

        // [WHEN] Each legacy export report is invoked directly.
        asserterror Report.Run(32000006, false, false);

        // [THEN] Processing is rejected before exporting retained data.
        Assert.ExpectedError('Legacy Finnish banking processing is unavailable after cutover');

        // [WHEN] The next legacy export report is invoked directly.
        asserterror Report.Run(32000004, false, false);

        // [THEN] The same cutover guard rejects processing.
        Assert.ExpectedError('Legacy Finnish banking processing is unavailable after cutover');

        // [WHEN] The legacy SEPA report is invoked directly.
        asserterror Report.Run(13403, false, false);

        // [THEN] The same cutover guard rejects processing.
        Assert.ExpectedError('Legacy Finnish banking processing is unavailable after cutover');

        // [WHEN] The legacy .09 report is invoked directly.
        asserterror Report.Run(13413, false, false);

        // [THEN] The same cutover guard rejects processing.
        Assert.ExpectedError('Legacy Finnish banking processing is unavailable after cutover');
    end;

    [Test]
    procedure LegacyImportAndSuggestionRejectDirectInvocationAfterCutover()
    var
        UpgradeTag: Codeunit "Upgrade Tag";
        Tags: Codeunit "Banking Payments Tags FI";
        Assert: Codeunit Assert;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] Direct legacy import and suggestion reject a completed banking cutover.

        // [GIVEN] The functional fixture has a completed cutover marker.
        RemoveMigrationTag();
        UpgradeTag.SetUpgradeTag(Tags.GetMigrationTag());
        Commit();

        // [WHEN] The legacy import report is invoked directly.
        asserterror Report.Run(32000000, false, false);

        // [THEN] Processing is rejected before importing retained data.
        Assert.ExpectedError('Legacy Finnish banking processing is unavailable after cutover');

        // [WHEN] The legacy suggestion report is invoked directly.
        asserterror Report.Run(32000003, false, false);

        // [THEN] Processing is rejected before suggesting retained payments.
        Assert.ExpectedError('Legacy Finnish banking processing is unavailable after cutover');
    end;

    [Test]
    procedure RepeatedInactiveInstallDoesNotClassifyExistingCompanyAsFresh()
    var
        FeatureKey: Record "Feature Key";
        Status: Record "Feature Data Update Status";
        BeforeStatus: Record "Feature Data Update Status";
        Setup: Record "Reference File Setup FI";
        ExportSetup: Record "Bank Export/Import Setup";
        Bank: Record "Bank Account";
        Install: Codeunit "Banking Payments Install FI";
        UpgradeTag: Codeunit "Upgrade Tag";
        Tags: Codeunit "Banking Payments Tags FI";
        Assert: Codeunit Assert;
        HadStatus: Boolean;
        HadRequest: Boolean;
        ModifiedAt: DateTime;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] Repeated installation preserves an existing inactive company's setup and status.

        // [GIVEN] Company "C" is inactive and has user-owned banking setup.
        if FeatureKey.Get('BankingAndPaymentsFI') then
            FeatureKey.TestField(Enabled, FeatureKey.Enabled::None);
        RemoveMigrationTag();
        HadStatus := BeforeStatus.Get('BankingAndPaymentsFI', CompanyName());
        HadRequest := UpgradeTag.HasUpgradeTag(Tags.GetRequestMarkerTag());
        ExportSetup.Code := 'FI-INACTIVE-EXPORT';
        ExportSetup.Direction := ExportSetup.Direction::Export;
        ExportSetup."Processing Codeunit ID" := 13413;
        ExportSetup.Insert();
        Bank."No." := 'FI-INACTIVE-BANK';
        Bank."Payment Export Format" := ExportSetup.Code;
        Bank.Insert();
        Setup."No." := Bank."No.";
        Setup."File Name" := 'user-owned-reference.xml';
        Setup.Insert();
        ModifiedAt := Setup.SystemModifiedAt;

        // [WHEN] Installation is repeated without a controlled cutover.
        Install.InstallCompany();
        Install.InstallCompany();

        // [THEN] Setup, status and cutover provenance remain unchanged.
        Assert.IsFalse(UpgradeTag.HasUpgradeTag(Tags.GetMigrationTag()), 'An existing inactive company must never receive a fresh-company completion tag.');
        Assert.AreEqual(HadRequest, UpgradeTag.HasUpgradeTag(Tags.GetRequestMarkerTag()), 'Installation must not prepare a cutover.');
        Assert.AreEqual(HadStatus, Status.Get('BankingAndPaymentsFI', CompanyName()), 'Installation must not manufacture a feature status.');
        if HadStatus then
            Assert.AreEqual(BeforeStatus."Feature Status", Status."Feature Status", 'Installation must not complete or reset an existing company.');
        Setup.Get(Bank."No.");
        Assert.AreEqual('user-owned-reference.xml', Setup."File Name", 'Repeated inactive installation must retain reference defaults.');
        Assert.AreEqual(ModifiedAt, Setup.SystemModifiedAt, 'Repeated inactive installation must not stamp existing setup.');
        ExportSetup.Get('FI-INACTIVE-EXPORT');
        Assert.AreEqual(13413, ExportSetup."Processing Codeunit ID", 'An inactive company must keep its legacy .09 exporter until real cutover.');
        Bank.Get('FI-INACTIVE-BANK');
        Assert.AreEqual(ExportSetup.Code, Bank."Payment Export Format", 'Installation must preserve the linked bank format.');
    end;

    [Test]
    procedure PrematureFacadeActivationDoesNotCopyOrComplete()
    var
        Setup: Record "Reference File Setup FI";
        Status: Record "Feature Data Update Status";
        FeatureManagementFacade: Codeunit "Feature Management Facade";
        Update: Codeunit "Banking Payments Update FI";
        UpgradeTag: Codeunit "Upgrade Tag";
        Tags: Codeunit "Banking Payments Tags FI";
        Assert: Codeunit Assert;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] Ordinary framework activation cannot bypass the controlled banking upgrade.

        // [GIVEN] Company "C" has pending status and unchanged replacement setup.
        RemoveMigrationTag();
        Setup."No." := 'FI-PREMATURE';
        Setup."File Name" := 'unchanged.xml';
        Setup.Insert();
        SetPendingStatus(Status);
        Commit();

        // [WHEN] The updater is queried before the controlled upgrade.
        asserterror Update.IsDataUpdateRequired();

        // [THEN] A controlled upgrade is required.
        Assert.ExpectedError('A controlled upgrade is required');

        // [WHEN] The framework attempts the same premature update.
        asserterror FeatureManagementFacade.UpdateData(Status);

        // [THEN] Status rolls back and no migration or business-data copy occurs.
        Assert.ExpectedError('A controlled upgrade is required');
        Status.Get('BankingAndPaymentsFI', CompanyName());
        Assert.AreEqual(Status."Feature Status"::Pending, Status."Feature Status", 'The failed framework update must roll back its Updating status.');
        Assert.IsFalse(UpgradeTag.HasUpgradeTag(Tags.GetMigrationTag()), 'Premature activation must not mark historical data migrated.');
        Setup.Get('FI-PREMATURE');
        Assert.AreEqual('unchanged.xml', Setup."File Name", 'Ordinary activation must not copy or overwrite business data.');
    end;

    [Test]
    procedure InvalidPreparationHasNoCompanySideEffects()
    var
        Status: Record "Feature Data Update Status";
        Update: Codeunit "Banking Payments Update FI";
        UpgradeTag: Codeunit "Upgrade Tag";
        Tags: Codeunit "Banking Payments Tags FI";
        Assert: Codeunit Assert;
        HadRequest: Boolean;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] Invalid or unauthorized preparation has no company-side cutover effects.

        // [GIVEN] Company "C" has pending status and its original request state.
        RemoveMigrationTag();
        SetPendingStatus(Status);
        HadRequest := UpgradeTag.HasUpgradeTag(Tags.GetRequestMarkerTag());
        Commit();

        // [WHEN] Preparation is requested with an invalid version.
        asserterror Update.PrepareControlledUpgrade('not-a-version');

        // [THEN] Execution is rejected without changing status or cutover markers.
        Assert.IsTrue(
            (StrPos(GetLastErrorText(), 'authenticated management session') > 0) or
            (StrPos(GetLastErrorText(), 'four non-negative integers') > 0),
            'Preparation must reject either unauthorized execution or the invalid target before accessing business data.');
        Status.Get('BankingAndPaymentsFI', CompanyName());
        Assert.AreEqual(Status."Feature Status"::Pending, Status."Feature Status", 'Rejected preparation must not complete or reset framework status.');
        Assert.AreEqual(HadRequest, UpgradeTag.HasUpgradeTag(Tags.GetRequestMarkerTag()), 'Rejected preparation must not record a request.');
        Assert.IsFalse(UpgradeTag.HasUpgradeTag(Tags.GetMigrationTag()), 'Preparation is never migration completion.');
    end;

    [Test]
    procedure RequestRejectsSameOlderAndMalformedVersions()
    var
        Update: Codeunit "Banking Payments Update FI";
        Assert: Codeunit Assert;
        Target: Version;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] Requests accept only a higher, correctly formed target version.

        // [GIVEN] The installed version is 29.0.0.0.

        // [WHEN] An equal target is validated.
        asserterror Update.ValidateRequestVersion('29.0.0.0', Version.Create('29.0.0.0'));

        // [THEN] Equal versions are rejected.
        Assert.ExpectedError('must be higher than the installed version');

        // [WHEN] An older target is validated.
        asserterror Update.ValidateRequestVersion('28.9.9.9', Version.Create('29.0.0.0'));

        // [THEN] Older versions are rejected.
        Assert.ExpectedError('must be higher than the installed version');

        // [WHEN] A target with too few components is validated.
        asserterror Update.ValidateRequestVersion('30.0.0', Version.Create('29.0.0.0'));

        // [THEN] The required version shape is enforced.
        Assert.ExpectedError('four non-negative integers');

        // [WHEN] A target with a negative component is validated.
        asserterror Update.ValidateRequestVersion('30.0.-1.0', Version.Create('29.0.0.0'));

        // [THEN] Negative components are rejected.
        Assert.ExpectedError('four non-negative integers');

        // [WHEN] An equivalent higher version spelling is validated.
        Target := Update.ValidateRequestVersion(' 029.00.000.001 ', Version.Create('29.0.0.0'));

        // [THEN] The exact higher version is selected.
        Assert.IsTrue(Target = Version.Create('29.0.0.1'), 'Equivalent version spellings must select the same exact package.');
    end;

    [Test]
    procedure PreparedRequestSelectsOnlyExactUnscheduledTarget()
    var
        Status: Record "Feature Data Update Status";
        Update: Codeunit "Banking Payments Update FI";
        UpgradeTag: Codeunit "Upgrade Tag";
        Tags: Codeunit "Banking Payments Tags FI";
        UpgradeTagLibrary: Codeunit "Upgrade Tag Library";
        Assert: Codeunit Assert;
        Target: Version;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] Only an exact, atomically prepared and unscheduled target is selected.

        // [GIVEN] Company "C" has pending status and a target-version tag.
        RequirePlatformProvisioning();
        RemoveMigrationTag();
        SetPendingStatus(Status);
        Target := Version.Create('99.1.2.3');
        if UpgradeTag.HasUpgradeTag(Tags.GetRequestMarkerTag()) then
            UpgradeTagLibrary.DeleteUpgradeTag(Tags.GetRequestMarkerTag(), CopyStr(CompanyName(), 1, 30));
        if UpgradeTag.HasUpgradeTag(Tags.GetRequestTag(Target)) then
            UpgradeTagLibrary.DeleteUpgradeTag(Tags.GetRequestTag(Target), CopyStr(CompanyName(), 1, 30));
        UpgradeTag.SetUpgradeTag(Tags.GetRequestTag(Target));

        // [WHEN] Selection is attempted without the atomic request marker.

        // [THEN] A version tag alone cannot authorize migration.
        Assert.IsFalse(Update.ShouldMigrateDuringUpgrade(Target), 'A version tag without the atomic request marker is not a prepared request.');

        // [GIVEN] The atomic request marker completes the functional fixture.
        UpgradeTag.SetUpgradeTag(Tags.GetRequestMarkerTag());

        // [WHEN] The exact target and a different target are selected.

        // [THEN] Only the exact unscheduled target is eligible.
        Assert.IsFalse(Update.ShouldMigrateDuringUpgrade(Version.Create('99.1.2.4')), 'A request cannot authorize another package version.');
        Assert.IsTrue(Update.ShouldMigrateDuringUpgrade(Target), 'A matching prepared target must not depend on facade IsEnabled before migration.');

        // [GIVEN] A feature task has been scheduled.
        Status."Task Id" := CreateGuid();
        Status.Modify();

        // [WHEN] The prepared target is selected again.
        asserterror Update.ShouldMigrateDuringUpgrade(Target);

        // [THEN] Scheduled execution is rejected without migration completion.
        Assert.ExpectedError('no scheduled or running feature task');
        Assert.IsFalse(UpgradeTag.HasUpgradeTag(Tags.GetMigrationTag()), 'Selection and validation must not copy or complete the migration.');
    end;

    [Test]
    [CommitBehavior(CommitBehavior::Error)]
    procedure TagReadyFacadeCompletesWithoutRecopyOrOtherCompanyReset()
    var
        Setup: Record "Reference File Setup FI";
        Status: Record "Feature Data Update Status";
        OtherStatus: Record "Feature Data Update Status";
        FeatureManagementFacade: Codeunit "Feature Management Facade";
        Update: Codeunit "Banking Payments Update FI";
        UpgradeTag: Codeunit "Upgrade Tag";
        Tags: Codeunit "Banking Payments Tags FI";
        Assert: Codeunit Assert;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] Framework completion preserves later edits and other companies' completed status.

        // [GIVEN] Company "C" has a completed lifecycle fixture and company "C2" is complete.
        RequirePlatformProvisioning();
        RemoveMigrationTag();
        SetPendingStatus(Status);
        OtherStatus.Init();
        OtherStatus."Feature Key" := 'BankingAndPaymentsFI';
        OtherStatus."Company Name" := 'FI-CUTOVER-OTHER';
        OtherStatus."Data Update Required" := true;
        OtherStatus."Feature Status" := OtherStatus."Feature Status"::Complete;
        OtherStatus.Insert();
        Setup."No." := 'FI-TAG-READY';
        Setup."File Name" := 'lifecycle-snapshot.xml';
        Setup.Insert();
        // The fixture represents a completed lifecycle; this test never executes DataTransfer.
        UpgradeTag.SetUpgradeTag(Tags.GetMigrationTag());
        Assert.IsTrue(Update.IsDataUpdateRequired(), 'A lifecycle tag does not itself finish the framework status.');

        // [WHEN] The framework completes company "C".
        FeatureManagementFacade.UpdateData(Status);

        // [THEN] Company "C" is enabled and company "C2" remains complete.
        Status.Get('BankingAndPaymentsFI', CompanyName());
        Assert.AreEqual(Status."Feature Status"::Complete, Status."Feature Status", 'Only the public framework updater completes the status.');
        Assert.IsTrue(FeatureManagementFacade.IsEnabled('BankingAndPaymentsFI'), 'The completed company must be enabled before cutover returns.');
        OtherStatus.Get('BankingAndPaymentsFI', 'FI-CUTOVER-OTHER');
        Assert.AreEqual(OtherStatus."Feature Status"::Complete, OtherStatus."Feature Status", 'Completing one company must not reset other migrated companies.');

        // [GIVEN] Replacement setup is edited after completion.
        Setup."File Name" := 'later-edit.xml';
        Setup.Modify();

        // [WHEN] Framework completion is repeated.
        FeatureManagementFacade.UpdateData(Status);

        // [THEN] Later edits are preserved and a later upgrade cannot recopy legacy data.
        Assert.IsFalse(Update.ShouldMigrateDuringUpgrade(Version.Create('99.1.2.3')), 'A later upgrade must not recopy a completed company.');
        Setup.Get('FI-TAG-READY');
        Assert.AreEqual('later-edit.xml', Setup."File Name", 'Repeated completion must preserve replacement edits.');
        Status.Get('BankingAndPaymentsFI', CompanyName());

        // [GIVEN] Status is inconsistent with the retained completion marker.
        Status."Feature Status" := Status."Feature Status"::Pending;
        Status.Modify();

        // [WHEN] A controlled upgrade is selected.

        // [THEN] The inconsistent state is rejected without erasing migration evidence.
        Assert.IsFalse(TrySelectControlledUpgrade(Version.Create('99.1.2.3')), 'An inconsistent status must reject the upgrade without rolling back the test baseline.');
        Assert.ExpectedError('inconsistent migration and feature status');
        Assert.IsTrue(UpgradeTag.HasUpgradeTag(Tags.GetMigrationTag()), 'A reset must not erase migration evidence or permit recopying.');
    end;

    local procedure GetAvailablePaymentNo(): Integer
    var
#pragma warning disable AL0432
        LegacyPayment: Record "Ref. Payment - Exported";
#pragma warning restore AL0432
        ReplacementPayment: Record "Ref. Payment - Exported FI";
        PaymentNo: Integer;
        ReplacementPaymentNo: Integer;
    begin
#pragma warning disable AL0432
        LegacyPayment.LockTable();
        PaymentNo := LibraryUtility.GetNewRecNo(LegacyPayment, LegacyPayment.FieldNo("No."));
#pragma warning restore AL0432
        ReplacementPayment.LockTable();
        ReplacementPaymentNo := LibraryUtility.GetNewRecNo(ReplacementPayment, ReplacementPayment.FieldNo("No."));
        if ReplacementPaymentNo > PaymentNo then
            PaymentNo := ReplacementPaymentNo;
        exit(PaymentNo);
    end;

    [TryFunction]
    local procedure TrySelectControlledUpgrade(Target: Version)
    var
        Update: Codeunit "Banking Payments Update FI";
    begin
        Update.ShouldMigrateDuringUpgrade(Target);
    end;

    local procedure SetPendingStatus(var Status: Record "Feature Data Update Status")
    begin
        if not Status.Get('BankingAndPaymentsFI', CompanyName()) then begin
            Status.Init();
            Status."Feature Key" := 'BankingAndPaymentsFI';
            Status."Company Name" := CopyStr(CompanyName(), 1, MaxStrLen(Status."Company Name"));
            Status.Insert();
        end;
        Status."Data Update Required" := true;
        Status."Feature Status" := Status."Feature Status"::Pending;
        Status."Background Task" := false;
        Clear(Status."Task Id");
        Status."Session Id" := -1;
        Status."Server Instance Id" := -1;
        Status.Modify();
    end;

    local procedure RemoveMigrationTag()
    var
        UpgradeTag: Codeunit "Upgrade Tag";
        Tags: Codeunit "Banking Payments Tags FI";
        UpgradeTagLibrary: Codeunit "Upgrade Tag Library";
    begin
        if UpgradeTag.HasUpgradeTag(Tags.GetMigrationTag()) then
            UpgradeTagLibrary.DeleteUpgradeTag(Tags.GetMigrationTag(), CopyStr(CompanyName(), 1, 30));
    end;

    local procedure RequirePlatformProvisioning()
    var
        FeatureKey: Record "Feature Key";
    begin
        LibraryBankingFixture.SetCompletedFeatureFixture();
        FeatureKey.Get('BankingAndPaymentsFI');
        FeatureKey.TestField(Enabled, FeatureKey.Enabled::"All Users");
        FeatureKey.TestField("Data Update Required", true);
    end;

    [Test]
    procedure DisabledFeatureDoesNotValidateReplacementFields()
    var
        Journal: Record "Gen. Journal Line";
        LibraryBanking: Codeunit "Library - Banking FI";
        Assert: Codeunit Assert;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] Disabled functional validation leaves replacement payment-message text unchanged.

        // [GIVEN] The manually bound feature fixture returns disabled.
        LibraryBanking.SetCompletedFeatureFixture();
        LibraryBanking.SetFeatureEnabled(false);
        BindSubscription(LibraryBanking);

        // [WHEN] Invalid reference text is validated as a payment message.
        Journal.Validate("Payment Message", 'invalid-checksum');

        // [THEN] Disabled replacement validation preserves the supplied text.
        Assert.AreEqual('invalid-checksum', Journal."Payment Message", 'Replacement validation must be inert while disabled.');
        UnbindSubscription(LibraryBanking);
    end;
#endif

    [Test]
    procedure EnabledFeatureValidatesReplacementFields()
    var
        Journal: Record "Gen. Journal Line";
#if not CLEAN30
        LibraryBanking: Codeunit "Library - Banking FI";
#endif
        Assert: Codeunit Assert;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] Enabled replacement validation rejects an invalid payment reference.

        // [GIVEN] Replacement validation is enabled for the functional fixture.
#if not CLEAN30
        LibraryBanking.SetCompletedFeatureFixture();
        LibraryBanking.SetFeatureEnabled(true);
        BindSubscription(LibraryBanking);
#endif

        // [WHEN] Invalid reference text is validated as a payment message.
        asserterror Journal.Validate("Payment Message", '2687451');

        // [THEN] The reference checksum error is returned.
        Assert.ExpectedError('Incorrect reference number.');
#if not CLEAN30
        UnbindSubscription(LibraryBanking);
#endif
    end;
}
