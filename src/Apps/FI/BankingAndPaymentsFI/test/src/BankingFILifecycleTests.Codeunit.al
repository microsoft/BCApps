// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Bank.Payment;

using Microsoft.Bank.BankAccount;
using Microsoft.Bank.Setup;
using System.Environment.Configuration;
using System.Integration;
using System.TestLibraries.Upgrade;
using System.Upgrade;

codeunit 148247 "Banking FI Lifecycle Tests"
{
    Subtype = Test;
    TestPermissions = Disabled;

    var
        Assert: Codeunit Assert;
        UpgradeTag: Codeunit "Upgrade Tag";
        Tags: Codeunit "Banking Payments Tags FI";
        UpgradeTagLibrary: Codeunit "Upgrade Tag Library";
        LibraryERM: Codeunit "Library - ERM";
        LibrarySetupStorage: Codeunit "Library - Setup Storage";
        IsInitialized: Boolean;

#if not CLEANSCHEMA33
    [Test]
    procedure ConflictingReplacementFieldIsNotOverwritten()
    var
        Migrate: Codeunit "Banking Payments Migrate FI";
        Reference: RecordRef;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] Preflight rejects a non-default replacement value different from the retained source.
        Initialize();

        // [GIVEN] A temporary payment term with different old and replacement discount policies.
        CreatePaymentTerms(Reference, false, true);

        // [WHEN] The standard-field migration destination is checked.
        asserterror Migrate.ValidateFieldDestination(Reference, 32000001, 13516);

        // [THEN] The conflict is explicit and neither value was changed.
        Assert.ExpectedError('field 13516 conflicts');
        Assert.ExpectedErrorCode('Dialog');
        VerifyPaymentTerms(Reference, false, true);
    end;

    [Test]
    procedure IdenticalReplacementFieldCanBeMigrated()
    var
        Migrate: Codeunit "Banking Payments Migrate FI";
        Reference: RecordRef;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] Preflight accepts an independently populated matching replacement.
        Initialize();

        // [GIVEN] Matching non-default old and replacement policies.
        CreatePaymentTerms(Reference, true, true);

        // [WHEN] The standard-field migration destination is checked.
        Migrate.ValidateFieldDestination(Reference, 32000001, 13516);

        // [THEN] Validation leaves both values intact.
        VerifyPaymentTerms(Reference, true, true);
    end;

    [Test]
    procedure DefaultReplacementFieldRemainsAvailableForMigration()
    var
        Migrate: Codeunit "Banking Payments Migrate FI";
        Reference: RecordRef;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] Preflight permits a default replacement without prematurely copying the legacy value.
        Initialize();

        // [GIVEN] A non-default legacy policy and a default replacement.
        CreatePaymentTerms(Reference, true, false);

        // [WHEN] The standard-field migration destination is checked.
        Migrate.ValidateFieldDestination(Reference, 32000001, 13516);

        // [THEN] Only the real lifecycle may perform the subsequent copy.
        VerifyPaymentTerms(Reference, true, false);
    end;
#endif

    [Test]
    procedure InstallationDuringCloudReplicationDoesNotCompleteMigration()
    var
        Setup: Record "Reference File Setup FI";
        Install: Codeunit "Banking Payments Install FI";
        Identity: Guid;
        ModifiedAt: DateTime;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] Installing or reinstalling while cloud migration is enabled cannot freeze replicated data early.
        Initialize();

        // [GIVEN] Cloud replication and an existing replacement setup.
        EnableCloudReplication();
        CreateSetup(Setup);
        Identity := Setup.SystemId;
        ModifiedAt := Setup.SystemModifiedAt;

        // [WHEN] Installation is invoked repeatedly before the native cloud data upgrade.
        Install.InstallCompany();
        Install.InstallCompany();

        // [THEN] No completion marker or business-data change is introduced.
        VerifyUnchangedSetup(Setup, Identity, ModifiedAt);
    end;

    [Test]
    procedure CloudFinalizationCannotRunFromNormalContext()
    var
        Setup: Record "Reference File Setup FI";
        Migrate: Codeunit "Banking Payments Migrate FI";
        Identity: Guid;
        ModifiedAt: DateTime;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] Replication alone cannot authorize ordinary code to mark cloud migration complete.
        Initialize();

        // [GIVEN] Cloud replication and existing replacement data.
        EnableCloudReplication();
        CreateSetup(Setup);
        Identity := Setup.SystemId;
        ModifiedAt := Setup.SystemModifiedAt;

        // [WHEN] A normal session attempts cloud finalization.
        asserterror Migrate.CompleteCloudMigration();

        // [THEN] The lifecycle guard rejects the call before writes or completion.
        Assert.ExpectedError('during an actual app install or upgrade');
        Assert.ExpectedErrorCode('Dialog');
        VerifyUnchangedSetup(Setup, Identity, ModifiedAt);
    end;

    [Test]
    procedure Version30CloudSourceMustHaveIndependentCompletionEvidence()
    var
        Migrate: Codeunit "Banking Payments Migrate FI";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] Version 30 sources cannot rely on legacy move mappings or a restored target tag.
        Initialize();

        // [GIVEN] A version 30 source without independently replicated completion.

        // [WHEN] Source eligibility is checked.
        asserterror Migrate.ValidateCloudSource(30, false);

        // [THEN] Cutover must first complete on the source.
        Assert.ExpectedError('Complete Finnish banking cutover');
        Assert.ExpectedErrorCode('Dialog');
        Assert.IsFalse(UpgradeTag.HasUpgradeTag(Tags.GetMigrationTag()), 'Source validation must not manufacture completion.');
    end;

    [Test]
    procedure UnknownCloudSourceVersionFailsClosed()
    var
        Migrate: Codeunit "Banking Payments Migrate FI";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] An unknown source version cannot choose a migration strategy.
        Initialize();

        // [GIVEN] Source version information is unavailable.

        // [WHEN] Source eligibility is checked.
        asserterror Migrate.ValidateCloudSource(0, true);

        // [THEN] The missing source context is explicit.
        Assert.ExpectedError('Cannot verify the Finnish banking cloud migration source');
        Assert.ExpectedErrorCode('Dialog');
        Assert.IsFalse(UpgradeTag.HasUpgradeTag(Tags.GetMigrationTag()), 'Unknown provenance must not manufacture completion.');
    end;

    [Test]
    procedure LegacyCloudSourceDoesNotRequireDelocalizationTag()
    var
        Migrate: Codeunit "Banking Payments Migrate FI";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] A pre-delocalization source can use the registered legacy-to-extension mappings.
        Initialize();

        // [GIVEN] A pre-version-30 source without a delocalization marker.

        // [WHEN] Source eligibility is checked.
        Migrate.ValidateCloudSource(29, false);

        // [THEN] Validation permits the strategy but does not complete migration.
        Assert.IsFalse(UpgradeTag.HasUpgradeTag(Tags.GetMigrationTag()), 'Validation is not a native lifecycle operation.');
    end;

    [Test]
    procedure CompletedCloudSourceCanUseItsExistingSchema()
    var
        Migrate: Codeunit "Banking Payments Migrate FI";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] A completed version 30 source can retain its already-delocalized data.
        Initialize();

        // [GIVEN] Independently replicated, non-skipped completion has been verified by the cloud provider.

        // [WHEN] Source eligibility is checked.
        Migrate.ValidateCloudSource(30, true);

        // [THEN] Validation alone still cannot stamp a local migration tag.
        Assert.IsFalse(UpgradeTag.HasUpgradeTag(Tags.GetMigrationTag()), 'Only native finalization may complete the lifecycle.');
    end;

#if CLEANSCHEMA33
    [Test]
    procedure MissingLegacySchemaIsNotClassifiedAsAnEmptyCompany()
    var
        Migrate: Codeunit "Banking Payments Migrate FI";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] Schema retirement without proven migration fails closed rather than manufacturing a fresh-company tag.
        Initialize();

        // [GIVEN] An untagged company running without the retained legacy schema.

        // [WHEN] Local migration schema preflight is requested.
        asserterror Migrate.ValidateLegacySchema();

        // [THEN] Missing schema is reported and no completion marker is written.
        Assert.ExpectedError('Restore the retained schema');
        Assert.ExpectedErrorCode('Dialog');
        Assert.IsFalse(UpgradeTag.HasUpgradeTag(Tags.GetMigrationTag()), 'Schema absence must not imply migration completion.');
    end;
#endif

    local procedure Initialize()
    var
        IntelligentCloud: Record "Intelligent Cloud";
    begin
        if not IntelligentCloud.Get() then
            IntelligentCloud.Insert();
        LibrarySetupStorage.Restore();
        if not IsInitialized then begin
            LibrarySetupStorage.Save(Database::"Intelligent Cloud");
            IsInitialized := true;
        end;
        IntelligentCloud.Get();
        IntelligentCloud.Enabled := false;
        IntelligentCloud.Modify();
        if UpgradeTag.HasUpgradeTag(Tags.GetMigrationTag()) then
            UpgradeTagLibrary.DeleteUpgradeTag(Tags.GetMigrationTag(), CopyStr(CompanyName(), 1, 30));
    end;

#if not CLEANSCHEMA33
    local procedure CreatePaymentTerms(var Reference: RecordRef; LegacyValue: Boolean; ReplacementValue: Boolean)
    var
        Field: FieldRef;
    begin
        Reference.Open(3, true);
        Reference.Init();
        Field := Reference.Field(1);
        Field.Value := 'FICUTOVER';
        Field := Reference.Field(32000001);
        Field.Value := LegacyValue;
        Field := Reference.Field(13516);
        Field.Value := ReplacementValue;
        Reference.Insert();
    end;

    local procedure VerifyPaymentTerms(Reference: RecordRef; LegacyValue: Boolean; ReplacementValue: Boolean)
    begin
        Reference.Reset();
        Assert.IsTrue(Reference.FindFirst(), 'Preflight must preserve the temporary source row.');
        Assert.AreEqual(LegacyValue, Reference.Field(32000001).Value, 'Preflight must preserve the retained value.');
        Assert.AreEqual(ReplacementValue, Reference.Field(13516).Value, 'Preflight must preserve the replacement value.');
    end;
#endif

    local procedure EnableCloudReplication()
    var
        IntelligentCloud: Record "Intelligent Cloud";
    begin
        IntelligentCloud.Get();
        IntelligentCloud.Enabled := true;
        IntelligentCloud.Modify();
    end;

    local procedure CreateSetup(var Setup: Record "Reference File Setup FI")
    var
        BankAccount: Record "Bank Account";
    begin
        LibraryERM.CreateBankAccount(BankAccount);
        Setup."No." := BankAccount."No.";
        Setup."File Name" := 'preserve-cloud-data.xml';
        Setup.Insert();
    end;

    local procedure VerifyUnchangedSetup(var Setup: Record "Reference File Setup FI"; Identity: Guid; ModifiedAt: DateTime)
    begin
        Setup.Get(Setup."No.");
        Assert.AreEqual('preserve-cloud-data.xml', Setup."File Name", 'Lifecycle guards must preserve replacement data.');
        Assert.AreEqual(Identity, Setup.SystemId, 'Lifecycle guards must preserve identity.');
        Assert.AreEqual(Format(ModifiedAt, 0, 9), Format(Setup.SystemModifiedAt, 0, 9), 'Lifecycle guards must preserve the full audit timestamp.');
        Assert.IsFalse(UpgradeTag.HasUpgradeTag(Tags.GetMigrationTag()), 'A deferred/rejected operation must not complete migration.');
    end;
}
