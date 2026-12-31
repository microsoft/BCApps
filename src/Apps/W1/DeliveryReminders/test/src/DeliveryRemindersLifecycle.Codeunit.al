#pragma warning disable AL0432
// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Purchases.DeliveryReminders;

using Microsoft.Foundation.Reporting;
using Microsoft.Purchases.Document;
using Microsoft.Purchases.Vendor;
using System.Environment.Configuration;
using System.Reflection;
using System.TestLibraries.Upgrade;
using System.Upgrade;
using System.Utilities;

// [FEATURE] [Purchases] [Delivery Reminder] [Lifecycle]
codeunit 148850 "Delivery Reminders Lifecycle"
{
    Subtype = Test;
    TestType = IntegrationTest;
    TestPermissions = Disabled;
    EventSubscriberInstance = Manual;
    RequiredTestIsolation = Codeunit;

    var
        Assert: Codeunit Assert;
        Migration: Codeunit "Delivery Reminders Migration";
        FailInitialization: Boolean;
        InitializationFailedErr: Label 'Delivery reminder initialization failed for testing.', Locked = true;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure DefaultsAreInitializedWithoutDocuments()
    var
        ReportSelections: Record "Report Selections";
    begin
        // [SCENARIO] Migration creates the default report selections and marks initialization complete.
        // [GIVEN] A company without a migration completion tag or replacement report selections.
        Initialize();
        DeleteNewReportSelections();

        // [WHEN] Migrate the company.
        Migration.Migrate();

        // [THEN] Both default reports are configured and migration is complete.
        ReportSelections.Get(Enum::"Report Selection Usage"::"Delivery Reminder Test DR", '1');
        Assert.AreEqual(Report::"Purch. Deliv. Rem. - Test", ReportSelections."Report ID", 'The test report must be initialized.');
        ReportSelections.Get(Enum::"Report Selection Usage"::"Issued Delivery Reminder DR", '1');
        Assert.AreEqual(Report::"Issued Purch. Deliv. Reminder", ReportSelections."Report ID", 'The issued report must be initialized.');
        Assert.IsTrue(Migration.IsComplete(), 'Initialization must complete even without legacy documents.');
#if CLEAN30
        // [THEN] Delivery Reminder application areas are enabled after migration.
        AssertApplicationAreas(true);
#endif
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure FailedInitializationDoesNotMarkMigrationComplete()
    var
        FailureSubscriber: Codeunit "Delivery Reminders Lifecycle";
    begin
        // [SCENARIO] Failed report initialization must not mark the migration complete.
        // [GIVEN] A pending migration whose default report insertion will fail.
        Initialize();
        DeleteNewReportSelections();
        Commit();
        FailureSubscriber.SetFailInitialization();
        BindSubscription(FailureSubscriber);

        // [WHEN] Run migration with the failing initialization subscriber.
        asserterror Migration.Migrate();

        // [THEN] The initialization error is reported and no migration completion tag is written.
        Assert.ExpectedError(InitializationFailedErr);
        UnbindSubscription(FailureSubscriber);
        Assert.IsFalse(Migration.IsComplete(), 'The migration tag must not be written before initialization succeeds.');
    end;

#if not CLEAN30
    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure DataUpdateIsRequiredWithoutLegacyDocuments()
    var
        Feature: Codeunit "Delivery Reminders Feature";
    begin
        // [SCENARIO] The feature requires a data update without relying on the presence of legacy documents.
        // [GIVEN] A company without a migration completion tag.
        Initialize();

        // [WHEN] Check whether the feature requires a data update.
        // [THEN] An update is required and the check does not mark migration complete.
        Assert.IsTrue(Feature.IsDataUpdateRequired(), 'The data update must not depend on the legacy document count.');

        Assert.IsFalse(Migration.IsComplete(), 'Checking whether an update is required must not mark it complete.');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure PendingDACHInstallationDoesNotMigrate()
    var
        FeatureDataUpdateStatus: Record "Feature Data Update Status";
        Management: Codeunit "Delivery Reminders Mgt.";
        FeatureLibrary: Codeunit "DR Test Library";
    begin
        // [SCENARIO] Installation leaves a DACH company dormant while the feature is not enabled.
        // [GIVEN] A DACH company with the feature disabled and no framework data update status.
        Initialize();
        if not Management.IsDACH() then
            exit;
        FeatureLibrary.DisableFeature();
        if FeatureDataUpdateStatus.Get(Management.GetFeatureKeyId(), CompanyName()) then
            FeatureDataUpdateStatus.Delete();

        // [WHEN] Initialize the company during installation.
        Migration.InitializeCompany();

        // [THEN] Migration remains pending and the replacement app and its application areas stay disabled.
        Assert.IsFalse(Migration.IsComplete(), 'A pending DACH feature must not migrate or set a completion tag.');
        Assert.IsFalse(Management.IsEnabled(), 'Pending initialization must not enable the replacement.');
        AssertApplicationAreas(false);
        FeatureLibrary.RestoreFeature();
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure EnabledDACHInstallationCompletesPendingCompanyUpdate()
    var
        FeatureKey: Record "Feature Key";
        FeatureDataUpdateStatus: Record "Feature Data Update Status";
        Management: Codeunit "Delivery Reminders Mgt.";
        FeatureManagementFacade: Codeunit "Feature Management Facade";
        FeatureLibrary: Codeunit "DR Test Library";
    begin
        // [SCENARIO] Installation completes migration and the pending framework update for an opted-in DACH company.
        // [GIVEN] A DACH company with an enabled feature key but a pending data update.
        Initialize();
        if not Management.IsDACH() then
            exit;
        FeatureLibrary.EnableFeature();
        Assert.IsTrue(Management.GetFeatureKey(FeatureKey), 'The feature library must supply the key.');
        FeatureManagementFacade.GetFeatureDataUpdateStatus(FeatureKey, FeatureDataUpdateStatus);
        FeatureDataUpdateStatus."Data Update Required" := true;
        FeatureDataUpdateStatus."Feature Status" := FeatureDataUpdateStatus."Feature Status"::Pending;
        FeatureDataUpdateStatus.Modify();
        Assert.IsFalse(Management.IsEnabled(), 'A simulated enabled key must not bypass pending migration and data update.');

        // [WHEN] Initialize the opted-in company during installation.
        Migration.InitializeCompany();

        // [THEN] The framework update and migration complete, enabling the replacement and its application areas.
        FeatureDataUpdateStatus.Get(Management.GetFeatureKeyId(), CompanyName());
        FeatureDataUpdateStatus.TestField("Feature Status", FeatureDataUpdateStatus."Feature Status"::Complete);
        Assert.IsTrue(Migration.IsComplete(), 'An already opted-in company must migrate during install or upgrade.');
        Assert.IsTrue(Management.IsEnabled(), 'Installation must complete the framework status as well as the migration tag.');
        AssertApplicationAreas(true);
        FeatureLibrary.RestoreFeature();
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure EnabledFeatureRemainsDormantUntilDataUpdateCompletes()
    var
        FeatureKey: Record "Feature Key";
        FeatureDataUpdateStatus: Record "Feature Data Update Status";
        Management: Codeunit "Delivery Reminders Mgt.";
        FeatureManagementFacade: Codeunit "Feature Management Facade";
        FeatureLibrary: Codeunit "DR Test Library";
    begin
        // [SCENARIO] Simulating an enabled feature does not bypass the framework's pending data update.
        Initialize();
        if not Management.IsDACH() then
            exit;

        // [GIVEN] A simulated enabled key whose framework status is still pending.
        FeatureLibrary.EnableFeature();
        Assert.IsTrue(Management.GetFeatureKey(FeatureKey), 'The feature library must supply the key.');
        FeatureManagementFacade.GetFeatureDataUpdateStatus(FeatureKey, FeatureDataUpdateStatus);
        FeatureDataUpdateStatus."Data Update Required" := true;
        FeatureDataUpdateStatus."Feature Status" := FeatureDataUpdateStatus."Feature Status"::Pending;
        FeatureDataUpdateStatus.Modify();

        // [WHEN] The migration finishes without completing the framework data update.
        Migration.Migrate();

        // [THEN] The migration tag alone does not enable the replacement or its application areas.
        Assert.IsTrue(Migration.IsComplete(), 'The migration must be complete for this readiness check.');
        Assert.IsFalse(Management.IsEnabled(), 'An enabled key and migration tag must not bypass a pending data update.');
        AssertApplicationAreas(false);
        FeatureLibrary.RestoreFeature();
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure ActivationRefreshesStoredApplicationAreasAfterTheKeyIsSaved()
    var
        FeatureKey: Record "Feature Key";
        FeatureDataUpdateStatus: Record "Feature Data Update Status";
        ExperienceTierSetup: Record "Experience Tier Setup";
        ApplicationAreaSetup: Record "Application Area Setup";
        Management: Codeunit "Delivery Reminders Mgt.";
        FeatureManagementFacade: Codeunit "Feature Management Facade";
        ApplicationAreaMgmtFacade: Codeunit "Application Area Mgmt. Facade";
        FeatureLibrary: Codeunit "DR Test Library";
    begin
        // [SCENARIO] Saving an enabled feature key refreshes stored application areas after the data update completes.
        // [GIVEN] A DACH company using the Essential experience with the feature disabled.
        Initialize();
        if not Management.IsDACH() then
            exit;
        FeatureLibrary.DisableFeature();
        Assert.IsTrue(Management.GetFeatureKey(FeatureKey), 'The feature library must supply the key.');
        ExperienceTierSetup.Init();
        ExperienceTierSetup."Company Name" := CopyStr(CompanyName(), 1, MaxStrLen(ExperienceTierSetup."Company Name"));
        ExperienceTierSetup.Essential := true;
        if not ExperienceTierSetup.Insert() then
            ExperienceTierSetup.Modify();
        FeatureManagementFacade.GetFeatureDataUpdateStatus(FeatureKey, FeatureDataUpdateStatus);

        // [WHEN] Complete the feature's data update without enabling its key.
        FeatureManagementFacade.UpdateData(FeatureDataUpdateStatus);

        // [THEN] The update is complete but the stored Delivery Reminder application area remains disabled.
        FeatureDataUpdateStatus.TestField("Feature Status", FeatureDataUpdateStatus."Feature Status"::Complete);

        Assert.IsTrue(ApplicationAreaMgmtFacade.GetApplicationAreaSetupRecFromCompany(ApplicationAreaSetup, CompanyName()), 'The experience setup must exist.');
        Assert.IsFalse(ApplicationAreaSetup.DeliveryReminders, 'Data migration alone must not enable the replacement navigation.');

        // [WHEN] Save the enabled feature key.
        FeatureLibrary.EnableFeature();

        // [THEN] The stored company application area is enabled.
        ApplicationAreaSetup.Get(CompanyName(), '', '');
        Assert.IsTrue(ApplicationAreaSetup.DeliveryReminders, 'Saving the enabled key must refresh navigation after the data update completed.');
        FeatureLibrary.RestoreFeature();
    end;
#endif

#if not CLEANSCHEMA33
    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure LegacyTermPreservesIdentityAndDoesNotOverwriteOnRetry()
    var
        Term: Record "Purch. Deliv. Rem. Term";
        TableMetadata: Record "Table Metadata";
        Source: RecordRef;
        SourceField: FieldRef;
        SourceId: Guid;
    begin
        // [SCENARIO] Term migration preserves legacy identity and does not overwrite app-owned edits on retry.
        // [GIVEN] A legacy reminder term and a pending migration.
        Initialize();
        if not TableMetadata.Get(5005276) then
            exit;
        Source.Open(5005276);
        Source.Init();
        SourceField := Source.Field(1);
        SourceField.Value := 'DRMIGTEST';
        SourceField := Source.Field(2);
        SourceField.Value := 'Legacy delivery reminder terms';
        Source.Insert(false);
        SourceField := Source.Field(Source.SystemIdNo);
        SourceId := SourceField.Value;
        Source.Close();

        // [WHEN] Migrate the legacy term.
        Migration.Migrate();

        // [THEN] The replacement term retains the legacy SystemId and description.
        Term.Get('DRMIGTEST');
        Assert.AreEqual(SourceId, Term.SystemId, 'Migration must retain the legacy SystemId.');
        Assert.AreEqual('Legacy delivery reminder terms', Term.Description, 'Normal non-key fields must be copied.');

        // [GIVEN] The migrated term is edited and the migration tag is cleared for a retry.
        Term.Description := 'App-owned change';
        Term.Modify(false);
        Initialize();

        // [WHEN] Retry migration.
        Migration.Migrate();

        // [THEN] The app-owned description is preserved.
        Term.Get('DRMIGTEST');
        Assert.AreEqual('App-owned change', Term.Description, 'Retry must not overwrite an existing destination record.');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure LegacyVendorSetupDoesNotOverwriteAppOwnedSetup()
    var
        Vendor: Record Vendor;
        VendorRef: RecordRef;
        LegacyField: FieldRef;
    begin
        // [SCENARIO] Vendor migration fills blank reminder terms without overwriting app-owned terms.
        // [GIVEN] Two vendors with legacy terms, one with replacement terms already set and one without.
        Initialize();
        VendorRef.Open(Database::Vendor);
        if not VendorRef.FieldExist(5005270) then begin
            VendorRef.Close();
            exit;
        end;
        VendorRef.Close();
        Vendor.Init();
        Vendor."No." := 'DR-MIGRATION-TEST';
        Vendor."Delivery Reminder Terms DR" := 'APP';
        Vendor.Insert(false);
        VendorRef.GetTable(Vendor);
        LegacyField := VendorRef.Field(5005270);
        LegacyField.Value := 'LEGACY';
        VendorRef.Modify();
        VendorRef.Close();
        Vendor.Init();
        Vendor."No." := 'DR-MIGRATION-EMPTY';
        Vendor.Insert(false);
        VendorRef.GetTable(Vendor);
        LegacyField := VendorRef.Field(5005270);
        LegacyField.Value := 'LEGACY';
        VendorRef.Modify();
        VendorRef.Close();

        // [WHEN] Migrate the vendor setup.
        Migration.Migrate();

        // [THEN] Existing replacement terms are retained and only the blank destination receives legacy terms.
        Vendor.Get('DR-MIGRATION-TEST');
        Assert.AreEqual('APP', Vendor."Delivery Reminder Terms DR", 'Existing app-owned setup must be retained.');
        Vendor.Get('DR-MIGRATION-EMPTY');
        Assert.AreEqual('LEGACY', Vendor."Delivery Reminder Terms DR", 'An unset destination field must receive the legacy setup.');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure CopiesLegacyReportChoicesWithoutChangingSource()
    var
        Source: Record "Report Selections";
        Destination: Record "Report Selections";
#if not CLEAN30
        FeatureDataUpdateStatus: Record "Feature Data Update Status";
        Feature: Codeunit "Delivery Reminders Feature";
#endif
    begin
        // [SCENARIO] Report migration maps the standard legacy report and preserves custom choices without changing the source.
        // [GIVEN] Legacy selections for the standard test report and a custom report with a named layout.
        Initialize();
        Source.SetRange(Usage, Enum::"Report Selection Usage".FromInteger(5005272));
        Source.DeleteAll();
        DeleteNewReportSelections();
        Source.Init();
        Source.Usage := Enum::"Report Selection Usage".FromInteger(5005272);
        Source.Sequence := '1';
        Source."Report ID" := 5005272;
        Source.Insert();
        Source.Sequence := '2';
        Source."Report ID" := Report::"Standard Purchase - Order";
        Source."Report Layout Name" := 'Custom layout';
        Source.Insert();

        // [WHEN] Run the feature data update or direct migration.
#if not CLEAN30
        Feature.UpdateData(FeatureDataUpdateStatus);
#else
        Migration.Migrate();
#endif

        // [THEN] The standard report is mapped, the custom report and layout are retained, and the source is unchanged.
        Destination.Get(Enum::"Report Selection Usage"::"Delivery Reminder Test DR", '1');
        Assert.AreEqual(Report::"Purch. Deliv. Rem. - Test", Destination."Report ID", 'The standard legacy report must map to the app report.');
        Destination.Get(Enum::"Report Selection Usage"::"Delivery Reminder Test DR", '2');
        Assert.AreEqual(Report::"Standard Purchase - Order", Destination."Report ID", 'A custom report ID must be retained.');
        Assert.AreEqual('Custom layout', Destination."Report Layout Name", 'A custom layout selection must be retained.');
        Source.Get(Enum::"Report Selection Usage".FromInteger(5005272), '1');
        Assert.AreEqual(5005272, Source."Report ID", 'Migration must leave the legacy report configuration untouched.');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure LegacyReminderLinkErrorNavigatesToMigratedDocument()
    begin
        // [SCENARIO] Legacy header and line links navigate to the migrated reminder, without bypassing the write fence.
        // [GIVEN] A legacy reminder header and line that the shared helper migrates.
        // [WHEN] The helper resolves their migrated-record errors and attempts a legacy link write.
        // [THEN] Navigation targets the migrated reminder, deleted parents offer no action, and legacy writes remain blocked.
        AssertLegacyDocumentLinkNavigation(5005270, Page::"Purch. Deliv. Reminder");
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure LegacyIssuedReminderLinkErrorNavigatesToMigratedDocument()
    begin
        // [SCENARIO] Legacy issued header and line links navigate to the migrated issued reminder.
        // [GIVEN] A legacy issued reminder header and line that the shared helper migrates.
        // [WHEN] The helper resolves their migrated-record errors and attempts a legacy link write.
        // [THEN] Navigation targets the issued reminder, deleted parents offer no action, and legacy writes remain blocked.
        AssertLegacyDocumentLinkNavigation(5005272, Page::"Issued Purch. Deliv. Reminder");
    end;

    local procedure AssertLegacyDocumentLinkNavigation(LegacyHeaderTableId: Integer; ExpectedPageId: Integer)
    var
        TableMetadata: Record "Table Metadata";
        SourceLink: Record "Record Link";
        LegacyHeaderRecordId: RecordId;
        LegacyLineRecordId: RecordId;
        DestinationRecordId: RecordId;
        Source: RecordRef;
        Destination: RecordRef;
        KeyField: FieldRef;
        NavigationErrorInfo: ErrorInfo;
    begin
        // [GIVEN] A legacy document header and line with a shared document number.
        Initialize();
        if not TableMetadata.Get(LegacyHeaderTableId) then
            exit;

        Source.Open(LegacyHeaderTableId);
        Source.Init();
        KeyField := Source.Field(1);
        KeyField.Value := 'DRNAVTEST';
        Source.Insert(false);
        LegacyHeaderRecordId := Source.RecordId();
        Source.Close();
        Source.Open(LegacyHeaderTableId + 1);
        Source.Init();
        KeyField := Source.Field(1);
        KeyField.Value := 'DRNAVTEST';
        KeyField := Source.Field(2);
        KeyField.Value := 10000;
        Source.Insert(false);
        LegacyLineRecordId := Source.RecordId();
        Source.Close();

        // [WHEN] Migrate the document and resolve the legacy header's error information.
        Migration.Migrate();

        Destination.Open(LegacyHeaderTableId - 5005270 + Database::"Purch. Deliv. Rem. Header");
        KeyField := Destination.Field(1);
        KeyField.SetRange('DRNAVTEST');
        Destination.FindFirst();
        DestinationRecordId := Destination.RecordId();
        NavigationErrorInfo := Migration.GetLegacyRecordLinkErrorInfo(LegacyHeaderRecordId);

        // [THEN] Header navigation identifies the migrated document page and record.
        Assert.AreEqual(ExpectedPageId, NavigationErrorInfo.PageNo, 'Header links must navigate to the migrated document page.');
        Assert.AreEqual(DestinationRecordId, NavigationErrorInfo.RecordId, 'Header links must identify the migrated document.');

        // [WHEN] Resolve the legacy line's error information.
        NavigationErrorInfo := Migration.GetLegacyRecordLinkErrorInfo(LegacyLineRecordId);

        // [THEN] Line navigation identifies the migrated parent document.
        Assert.AreEqual(ExpectedPageId, NavigationErrorInfo.PageNo, 'Line links must navigate to the parent document page.');
        Assert.AreEqual(DestinationRecordId, NavigationErrorInfo.RecordId, 'Line links must identify the migrated parent document.');

        // [GIVEN] The migrated parent document has been deleted.
        Destination.Delete(false);
        Destination.Close();

        // [WHEN] Resolve the legacy line's error information again.
        NavigationErrorInfo := Migration.GetLegacyRecordLinkErrorInfo(LegacyLineRecordId);

        // [THEN] No invalid navigation action is offered.
        Assert.AreEqual(0, NavigationErrorInfo.PageNo, 'A deleted parent must not produce an invalid navigation action.');

        // [GIVEN] A new link targeting the legacy line.
        SourceLink.Init();
        SourceLink."Record ID" := LegacyLineRecordId;
        SourceLink.Company := CopyStr(CompanyName(), 1, MaxStrLen(SourceLink.Company));
        // [WHEN] Attempt to insert the legacy link after migration.
        asserterror SourceLink.Insert(false);

        // [THEN] The migrated-record write fence still blocks the insert.
        Assert.ExpectedError('This delivery reminder has moved to the Delivery Reminders app.');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure CopiesNotesToNewRecordIdsWithoutCrossCompanyCopiesOrRetryDuplicates()
    var
        TableMetadata: Record "Table Metadata";
        Term: Record "Purch. Deliv. Rem. Term";
        SourceLink: Record "Record Link";
        OtherCompanyLink: Record "Record Link";
        DestinationLink: Record "Record Link";
        RecordLinkManagement: Codeunit "Record Link Management";
        SourceRecordId: RecordId;
        Source: RecordRef;
        SourceField: FieldRef;
        DestinationLinkId: Integer;
        NavigationErrorInfo: ErrorInfo;
    begin
        // [SCENARIO] Note migration preserves content and ownership, skips other companies, and protects app-owned edits on retry.
        // [GIVEN] A legacy term with a complete note in this company and a matching note belonging to another company.
        Initialize();
        if not TableMetadata.Get(5005276) then
            exit;
        Source.Open(5005276);
        Source.Init();
        SourceField := Source.Field(1);
        SourceField.Value := 'DRLINKTEST';
        Source.Insert(false);
        SourceRecordId := Source.RecordId();
        Source.Close();
        SourceLink.Init();
        SourceLink."Record ID" := SourceRecordId;
        SourceLink.Company := CopyStr(CompanyName(), 1, MaxStrLen(SourceLink.Company));
        SourceLink.Type := SourceLink.Type::Note;
        SourceLink.Description := 'Legacy delivery reminder note';
        SourceLink.URL1 := 'https://example.invalid/delivery-reminder';
        SourceLink.Created := CurrentDateTime();
        SourceLink."User ID" := CopyStr(UserId(), 1, MaxStrLen(SourceLink."User ID"));
        SourceLink.Notify := true;
        RecordLinkManagement.WriteNote(SourceLink, 'Original note content');
        SourceLink.Insert(false);
        OtherCompanyLink := SourceLink;
        OtherCompanyLink."Link ID" := 0;
        OtherCompanyLink.Company := 'OTHER-DR-COMPANY';
        Clear(OtherCompanyLink.SystemId);
        OtherCompanyLink.Insert(false);

        // [WHEN] Migrate the term and its notes.
        Migration.Migrate();

        // [THEN] Navigation targets the migrated term and only the current company's note is copied with its content intact.
        Term.Get('DRLINKTEST');
        NavigationErrorInfo := Migration.GetLegacyRecordLinkErrorInfo(SourceRecordId);
        Assert.AreEqual(Page::"Purch. Deliv. Rem. Terms List", NavigationErrorInfo.PageNo, 'Non-document links must navigate to the migrated record page.');
        Assert.AreEqual(Term.RecordId(), NavigationErrorInfo.RecordId, 'Non-document links must identify the migrated record.');
        DestinationLink.SetRange("Record ID", Term.RecordId());
        Assert.AreEqual(1, DestinationLink.Count(), 'Only links belonging to the current company may be copied.');
        DestinationLink.FindFirst();
        DestinationLink.CalcFields(Note);
        Assert.AreEqual(SourceLink.Company, DestinationLink.Company, 'The company must be retained.');
        Assert.AreEqual(SourceLink.Type, DestinationLink.Type, 'The link type must be retained.');
        Assert.AreEqual(SourceLink.Created, DestinationLink.Created, 'The creation time must be retained.');
        Assert.AreEqual(SourceLink."User ID", DestinationLink."User ID", 'The author must be retained.');
        Assert.AreEqual(SourceLink.Notify, DestinationLink.Notify, 'Notification settings must be retained.');
        Assert.AreEqual(SourceLink.URL1, DestinationLink.URL1, 'The link URL must be retained.');
        Assert.AreEqual(SourceLink.Description, DestinationLink.Description, 'The link description must be retained.');
        Assert.AreEqual('Original note content', RecordLinkManagement.ReadNote(DestinationLink), 'The complete note BLOB must be copied.');
        DestinationLinkId := DestinationLink."Link ID";

        // [GIVEN] The migrated note is edited and the migration tag is cleared for a retry.
        RecordLinkManagement.WriteNote(DestinationLink, 'App-owned note edit');
        DestinationLink.Modify(false);
        Initialize();

        // [WHEN] Retry migration.
        Migration.Migrate();

        // [THEN] No duplicate is created, app-owned edits survive, and the original legacy link is unchanged.
        Assert.AreEqual(1, DestinationLink.Count(), 'Retry must not duplicate migrated links.');
        DestinationLink.Get(DestinationLinkId);
        DestinationLink.CalcFields(Note);
        Assert.AreEqual('App-owned note edit', RecordLinkManagement.ReadNote(DestinationLink), 'Retry must preserve edits to the app-owned note.');
        SourceLink.Get(SourceLink."Link ID");
        Assert.AreEqual(Format(SourceRecordId), Format(SourceLink."Record ID"), 'The original legacy link must not be changed.');

        // [WHEN] Attempt to edit the migrated legacy note.
        SourceLink.Description := 'A stale legacy note edit';
        asserterror SourceLink.Modify(false);

        // [THEN] The migrated-record write fence blocks the edit.
        Assert.ExpectedError('This delivery reminder has moved to the Delivery Reminders app.');
    end;
#endif

    internal procedure SetFailInitialization()
    begin
        FailInitialization := true;
    end;

    local procedure Initialize()
    var
        UpgradeTag: Codeunit "Upgrade Tag";
        Tags: Codeunit "Delivery Reminders Upgrade Tag";
        UpgradeTagLibrary: Codeunit "Upgrade Tag Library";
    begin
        if UpgradeTag.HasUpgradeTag(Tags.GetMigrationTag()) then
            UpgradeTagLibrary.DeleteUpgradeTag(Tags.GetMigrationTag(), CopyStr(CompanyName(), 1, 30));
    end;

    local procedure DeleteNewReportSelections()
    var
        ReportSelections: Record "Report Selections";
    begin
        ReportSelections.SetFilter(Usage, '%1|%2',
            Enum::"Report Selection Usage"::"Delivery Reminder Test DR", Enum::"Report Selection Usage"::"Issued Delivery Reminder DR");
        ReportSelections.DeleteAll();
    end;

    local procedure AssertApplicationAreas(ExpectedEnabled: Boolean)
    var
        TempApplicationAreaSetup: Record "Application Area Setup" temporary;
        ApplicationAreaMgmtFacade: Codeunit "Application Area Mgmt. Facade";
    begin
        ApplicationAreaMgmtFacade.GetBasicApplicationAreas(TempApplicationAreaSetup);
        Assert.AreEqual(ExpectedEnabled, TempApplicationAreaSetup.DeliveryReminders, 'Basic experience must reflect replacement readiness.');
        Clear(TempApplicationAreaSetup);
        ApplicationAreaMgmtFacade.GetEssentialExperienceAppAreas(TempApplicationAreaSetup);
        Assert.AreEqual(ExpectedEnabled, TempApplicationAreaSetup.DeliveryReminders, 'Essential experience must reflect replacement readiness.');
        Clear(TempApplicationAreaSetup);
        ApplicationAreaMgmtFacade.GetPremiumExperienceAppAreas(TempApplicationAreaSetup);
        Assert.AreEqual(ExpectedEnabled, TempApplicationAreaSetup.DeliveryReminders, 'Premium experience must reflect replacement readiness.');
    end;

    [EventSubscriber(ObjectType::Table, Database::"Report Selections", 'OnBeforeInsertEvent', '', false, false)]
    local procedure FailReportInitialization(var Rec: Record "Report Selections"; RunTrigger: Boolean)
    begin
        if FailInitialization and (Rec.Usage = Rec.Usage::"Delivery Reminder Test DR") then
            Error(InitializationFailedErr);
    end;
}
#pragma warning restore AL0432
