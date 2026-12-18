// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Bank.Payment;

using Microsoft.Bank.DirectDebit;
using Microsoft.Bank.Reports;
using Microsoft.Bank.Setup;
using Microsoft.Foundation.Reporting;
using System.Environment.Configuration;
using System.Reflection;
using System.Security.Encryption;
using System.TestLibraries.Upgrade;
using System.Upgrade;
using System.Utilities;

codeunit 148235 "Banking FI Migration Tests"
{
    Subtype = Test;
    TestPermissions = Disabled;
    EventSubscriberInstance = Manual;

    var
        Assert: Codeunit Assert;

    [Test]
    procedure CompletedMigrationDoesNotOverwriteLaterEdits()
    var
        Setup: Record "Reference File Setup FI";
        UpgradeTag: Codeunit "Upgrade Tag";
        Tags: Codeunit "Banking Payments Tags FI";
        Migrate: Codeunit "Banking Payments Migrate FI";
    begin
        Setup."No." := 'FI-MIGRATION-EDIT';
        Setup."File Name" := 'later-edit.xml';
        Setup.Insert();
        if not UpgradeTag.HasUpgradeTag(Tags.GetMigrationTag()) then
            UpgradeTag.SetUpgradeTag(Tags.GetMigrationTag());
        Migrate.MigrateDuringLifecycle();
        Setup.Get('FI-MIGRATION-EDIT');
        Assert.AreEqual('later-edit.xml', Setup."File Name", 'A repeated migration must preserve subsequent replacement edits.');
    end;

    [Test]
    procedure ConflictingSetupAbortsBeforeTagging()
    var
        Setup: Record "Reference File Setup FI";
        UpgradeTag: Codeunit "Upgrade Tag";
        Tags: Codeunit "Banking Payments Tags FI";
        UpgradeTagLibrary: Codeunit "Upgrade Tag Library";
        Source: RecordRef;
        Target: RecordRef;
        SourceField: FieldRef;
    begin
        if UpgradeTag.HasUpgradeTag(Tags.GetMigrationTag()) then
            UpgradeTagLibrary.DeleteUpgradeTag(Tags.GetMigrationTag(), CopyStr(CompanyName(), 1, 30));
        Source.Open(32000000, true);
        Source.Init();
        SourceField := Source.Field(1);
        SourceField.Value := 'FI-MIGRATE-CONFLICT';
        SourceField := Source.Field(21);
        SourceField.Value := 'legacy.xml';
        Source.Insert(false);
        Setup."No." := 'FI-MIGRATE-CONFLICT';
        Setup."File Name" := 'replacement.xml';
        Setup.Insert();
        Target.GetTable(Setup);
        Assert.IsFalse(TryValidateMatchingRow(Source, Target), 'Conflicting replacement data must be rejected.');
        Assert.ExpectedError('conflicts with existing replacement data');
        Source.Close();
        Assert.IsFalse(UpgradeTag.HasUpgradeTag(Tags.GetMigrationTag()), 'A conflicting migration must not set the completed tag.');
        Setup.Get('FI-MIGRATE-CONFLICT');
        Assert.AreEqual('replacement.xml', Setup."File Name", 'Conflicting replacement data must not be overwritten.');
        Setup.Delete();
    end;

#if not CLEAN30
    [Test]
    procedure MatchingRowsIgnoreUnmappedPartnerFields()
    var
        Migrate: Codeunit "Banking Payments Migrate FI";
        Source: RecordRef;
        Target: RecordRef;
        Field: FieldRef;
        SystemFieldId: Integer;
    begin
        Source.Open(32000000, true);
        Source.Init();
        Field := Source.Field(1);
        Field.Value := 'FI-PARTNER-FIELD';
        Field := Source.Field(21);
        Field.Value := 'legacy.xml';
        Field := Source.Field(148248);
        Field.Value := 'partner-owned data';
        Source.Insert(false);

        Target.Open(Database::"Reference File Setup FI", true);
        Target.Init();
        Field := Target.Field(1);
        Field.Value := 'FI-PARTNER-FIELD';
        Field := Target.Field(21);
        Field.Value := 'legacy.xml';
        for SystemFieldId := 2000000000 to 2000000004 do begin
            Field := Target.Field(SystemFieldId);
            Field.Value := Source.Field(SystemFieldId).Value;
        end;

        Migrate.ValidateMatchingRow(Source, Target);

        Field := Source.Field(148248);
        Assert.AreEqual('partner-owned data', Format(Field.Value), 'Migration validation must preserve unmapped partner data in the retained source.');
        Target.Close();
        Source.Close();
    end;
#endif

    [Test]
    procedure EqualBusinessFieldsWithDifferentSystemIdConflict()
    var
        TempSourceSetup: Record "Reference File Setup FI" temporary;
        TempTargetSetup: Record "Reference File Setup FI" temporary;
        Migrate: Codeunit "Banking Payments Migrate FI";
        Source: RecordRef;
        Target: RecordRef;
        TargetSystemId: Guid;
    begin
        TempSourceSetup."No." := 'FI-AUDIT-CONFLICT';
        TempSourceSetup.SystemId := CreateGuid();
        TempSourceSetup.Insert(false, true);
        TempTargetSetup."No." := TempSourceSetup."No.";
        TempTargetSetup.SystemId := CreateGuid();
        TempTargetSetup.Insert(false, true);
        TargetSystemId := TempTargetSetup.SystemId;
        Source.GetTable(TempSourceSetup);
        Target.GetTable(TempTargetSetup);
        asserterror Migrate.ValidateMatchingRow(Source, Target);
        Assert.ExpectedError('field 2000000000 conflicts');
        TempTargetSetup.Get(TempSourceSetup."No.");
        Assert.AreEqual(TargetSystemId, TempTargetSetup.SystemId, 'An identity conflict must not overwrite the target.');
    end;

    [Test]
    procedure DifferentAuditStampConflictsEvenWhenIdentityMatches()
    var
        TempSetup: Record "Reference File Setup FI" temporary;
        Migrate: Codeunit "Banking Payments Migrate FI";
        Source: RecordRef;
        Target: RecordRef;
        AuditField: FieldRef;
    begin
        TempSetup."No." := 'FI-AUDIT-STAMP';
        TempSetup.Insert();
        Source.GetTable(TempSetup);
        Target.GetTable(TempSetup);
        Migrate.ValidateMatchingRow(Source, Target);
        AuditField := Target.Field(2000000003);
        if TempSetup.SystemModifiedAt = 0DT then
            AuditField.Value := CreateDateTime(20260101D, 120000T)
        else
            AuditField.Value := TempSetup.SystemModifiedAt + 1000;
        asserterror Migrate.ValidateMatchingRow(Source, Target);
        Assert.ExpectedError('field 2000000003 conflicts');
    end;

    [Test]
    procedure OrdinaryExecutionCannotCopyHistoricalData()
    var
        UpgradeTag: Codeunit "Upgrade Tag";
        Tags: Codeunit "Banking Payments Tags FI";
        UpgradeTagLibrary: Codeunit "Upgrade Tag Library";
    begin
        if UpgradeTag.HasUpgradeTag(Tags.GetMigrationTag()) then
            UpgradeTagLibrary.DeleteUpgradeTag(Tags.GetMigrationTag(), CopyStr(CompanyName(), 1, 30));
        Assert.IsFalse(TryMigrateDuringLifecycle(), 'Ordinary execution must not authorize migration.');
        Assert.ExpectedError('only be copied during an actual app install or upgrade');
        Assert.IsFalse(UpgradeTag.HasUpgradeTag(Tags.GetMigrationTag()), 'Ordinary execution cannot claim a lifecycle migration.');
    end;

    [Test]
    procedure SharedBuiltInSelectionPlanPreservesScopeAndChoice()
    var
        TempSource: Record "Report Layout Selection" temporary;
        TempPlanned: Record "Report Layout Selection" temporary;
        Migrate: Codeunit "Banking Payments Migrate FI";
    begin
        CreateBuiltInSelection(TempSource, '');
        Migrate.PlanBuiltInLayoutSelection(TempSource, Report::"Payment FI", TempPlanned);
        Assert.AreEqual(Report::"Payment FI", TempPlanned."Report ID", 'The counterpart must refer to the replacement report.');
        Assert.AreEqual('', TempPlanned."Company Name", 'A shared selection must not become a current-company override.');
        Assert.AreEqual(TempSource.Type, TempPlanned.Type, 'The same built-in format must be selected, not the replacement default.');
        Assert.AreEqual(TempSource."Report Name", TempPlanned."Report Name", 'Historical stored names must survive the copy.');
        TempSource.Get(32000005, '');
        Assert.AreEqual(32000005, TempSource."Report ID", 'Planning must leave the shared legacy selection available.');
        Assert.IsTrue(IsNullGuid(TempPlanned.SystemId), 'A second key in the same table cannot reuse the legacy identity.');
    end;

    [Test]
    procedure CompanyBuiltInSelectionPlanPreservesScopeAndAudit()
    var
        TempSource: Record "Report Layout Selection" temporary;
        TempPlanned: Record "Report Layout Selection" temporary;
        Migrate: Codeunit "Banking Payments Migrate FI";
    begin
        CreateBuiltInSelection(TempSource, CopyStr(CompanyName(), 1, 30));
        Migrate.PlanBuiltInLayoutSelection(TempSource, Report::"Payment FI", TempPlanned);
        Assert.AreEqual(TempSource."Company Name", TempPlanned."Company Name", 'A company override must not become shared.');
        Assert.AreEqual(TempSource.SystemCreatedAt, TempPlanned.SystemCreatedAt, 'Planning must preserve the historical creation time.');
        Assert.AreEqual(TempSource.SystemModifiedBy, TempPlanned.SystemModifiedBy, 'Planning must preserve the historical modifying user.');
        Migrate.PlanBuiltInLayoutSelection(TempSource, Report::"Payment FI", TempPlanned);
        TempSource.Get(32000005, TempSource."Company Name");
        Assert.AreEqual(TempSource.SystemModifiedAt, TempPlanned.SystemModifiedAt, 'Repeated planning must not stamp or modify the source.');
    end;

    [Test]
    procedure CustomChoiceCannotBeConvertedToBuiltIn()
    var
        TempSource: Record "Report Layout Selection" temporary;
        TempPlanned: Record "Report Layout Selection" temporary;
        Migrate: Codeunit "Banking Payments Migrate FI";
    begin
        CreateBuiltInSelection(TempSource, '');
        TempSource.Type := TempSource.Type::"Custom Layout";
        TempSource."Custom Report Layout Code" := 'FI-CUSTOM-CHOICE';
        TempSource.Modify();
        asserterror Migrate.PlanBuiltInLayoutSelection(TempSource, Report::"Payment FI", TempPlanned);
        Assert.ExpectedError('approved audit-preserving layout-content and selection mapping');
        TempSource.Get(32000005, '');
        Assert.AreEqual('FI-CUSTOM-CHOICE', TempSource."Custom Report Layout Code", 'An unsupported custom choice must not be cleared.');
        Assert.AreEqual(TempSource.Type::"Custom Layout", TempSource.Type, 'Failure must not silently substitute RDLC.');
    end;

    [Test]
    procedure MissingBuiltInFormatCannotFallBackToDefault()
    var
        TempSource: Record "Report Layout Selection" temporary;
        TempPlanned: Record "Report Layout Selection" temporary;
        Migrate: Codeunit "Banking Payments Migrate FI";
    begin
        CreateBuiltInSelection(TempSource, '');
        TempSource.Type := TempSource.Type::"Word (built-in)";
        TempSource.Modify();
        asserterror Migrate.PlanBuiltInLayoutSelection(TempSource, Report::"Payment FI", TempPlanned);
        Assert.ExpectedError('has no Word layout');
        TempSource.Get(32000005, '');
        Assert.AreEqual(TempSource.Type::"Word (built-in)", TempSource.Type, 'The missing format must not change the stored legacy choice.');
    end;

    [Test]
    procedure IdenticalSelectionCounterpartIsRepeatSafeWithNewIdentity()
    var
        TempSource: Record "Report Layout Selection" temporary;
        TempPlanned: Record "Report Layout Selection" temporary;
        TempTarget: Record "Report Layout Selection" temporary;
        Migrate: Codeunit "Banking Payments Migrate FI";
        TargetSystemId: Guid;
    begin
        CreateBuiltInSelection(TempSource, '');
        Migrate.PlanBuiltInLayoutSelection(TempSource, Report::"Payment FI", TempPlanned);
        TempTarget := TempPlanned;
        TempTarget.SystemId := CreateGuid();
        TempTarget.Insert(false, true);
        TargetSystemId := TempTarget.SystemId;
        Migrate.ValidateMatchingLayoutSelection(TempPlanned, TempTarget);
        Migrate.ValidateMatchingLayoutSelection(TempPlanned, TempTarget);
        TempTarget.Get(Report::"Payment FI", '');
        Assert.AreEqual(TargetSystemId, TempTarget.SystemId, 'Repeat validation must retain the distinct counterpart identity.');
        TempSource.Get(32000005, '');
        Assert.AreNotEqual(TempSource.SystemId, TempTarget.SystemId, 'The old shared selection must retain its own immutable identity.');
    end;

    [Test]
    procedure ConflictingSelectionCounterpartIsNotOverwritten()
    var
        TempSource: Record "Report Layout Selection" temporary;
        TempPlanned: Record "Report Layout Selection" temporary;
        TempTarget: Record "Report Layout Selection" temporary;
        Migrate: Codeunit "Banking Payments Migrate FI";
    begin
        CreateBuiltInSelection(TempSource, '');
        Migrate.PlanBuiltInLayoutSelection(TempSource, Report::"Payment FI", TempPlanned);
        TempTarget := TempPlanned;
        TempTarget.Type := TempTarget.Type::"Custom Layout";
        TempTarget."Custom Report Layout Code" := 'FI-EXISTING-CHOICE';
        TempTarget.Insert();
        asserterror Migrate.ValidateMatchingLayoutSelection(TempPlanned, TempTarget);
        Assert.ExpectedError('conflicts with existing replacement data');
        TempTarget.Get(Report::"Payment FI", '');
        Assert.AreEqual('FI-EXISTING-CHOICE', TempTarget."Custom Report Layout Code", 'A conflicting target must retain its custom choice.');
        TempSource.Get(32000005, '');
        Assert.AreEqual(TempSource.Type::"RDLC (built-in)", TempSource.Type, 'A target conflict must not alter the legacy choice.');
    end;

    [Test]
    procedure SelectionCounterpartWithDifferentAuditIsRejected()
    var
        TempSource: Record "Report Layout Selection" temporary;
        TempPlanned: Record "Report Layout Selection" temporary;
        TempTarget: Record "Report Layout Selection" temporary;
        Migrate: Codeunit "Banking Payments Migrate FI";
    begin
        CreateBuiltInSelection(TempSource, '');
        Migrate.PlanBuiltInLayoutSelection(TempSource, Report::"Payment FI", TempPlanned);
        TempTarget := TempPlanned;
        TempTarget.SystemModifiedAt := TempPlanned.SystemModifiedAt + 1000;
        TempTarget.Insert();
        asserterror Migrate.ValidateMatchingLayoutSelection(TempPlanned, TempTarget);
        Assert.ExpectedError('field 2000000003 conflicts');
        TempTarget.Get(Report::"Payment FI", '');
        Assert.AreEqual(TempPlanned.SystemModifiedAt + 1000, TempTarget.SystemModifiedAt, 'Validation must not restore audit fields through a record write.');
    end;

    [Test]
    procedure SharedClassicRdlcPreservesContentAndOriginalOnRetry()
    begin
        VerifyCompatibleClassicLayout('', 32000005, Report::"Payment FI");
    end;

    [Test]
    procedure CompanyImportedPaymentsRdlcPreservesContentAndScope()
    begin
        VerifyCompatibleClassicLayout(CopyStr(CompanyName(), 1, 30), 32000001, Report::"Ref. Payment Imported FI");
    end;

    [Test]
    procedure DifferentCustomXmlBytesRejectExistingCounterpart()
    var
        Source: Record "Custom Report Layout";
        TempPlanned: Record "Custom Report Layout" temporary;
        Target: Record "Custom Report Layout";
        Migrate: Codeunit "Banking Payments Migrate FI";
        Output: OutStream;
        OriginalHash: Text;
        TargetHash: Text;
    begin
        CreateCompatibleClassicLayout(Source, '', 32000005, Report::"Payment FI");
        OriginalHash := GetLayoutHash(Source, Source.FieldNo("Custom XML Part"));
        Migrate.PlanCustomReportLayout(Source, Report::"Payment FI", TempPlanned);
        Target := TempPlanned;
        Target."Custom XML Part".CreateOutStream(Output, TextEncoding::UTF8);
        Output.WriteText('<changedx-custom-xml />');
        Target.Insert(false);
        TargetHash := GetLayoutHash(Target, Target.FieldNo("Custom XML Part"));
        Assert.IsFalse(TryValidateReportLayouts(32000005, Report::"Payment FI"), 'Conflicting layout XML must be rejected.');
        Assert.ExpectedError('field 12 conflicts');
        Source.Get(Source.Code);
        Target.Get(Target.Code);
        Assert.AreEqual(OriginalHash, GetLayoutHash(Source, Source.FieldNo("Custom XML Part")), 'A conflict must not alter the original XML bytes.');
        Assert.AreEqual(TargetHash, GetLayoutHash(Target, Target.FieldNo("Custom XML Part")), 'A conflict must not overwrite the target XML, even when its length matches.');
        Source.Delete(false);
        Target.Delete(false);
    end;

    [Test]
    procedure DifferentRdlcBytesRejectExistingCounterpart()
    var
        Source: Record "Custom Report Layout";
        TempPlanned: Record "Custom Report Layout" temporary;
        Target: Record "Custom Report Layout";
        Migrate: Codeunit "Banking Payments Migrate FI";
        Output: OutStream;
        OriginalHash: Text;
    begin
        CreateCompatibleClassicLayout(Source, '', 32000005, Report::"Payment FI");
        OriginalHash := GetLayoutHash(Source, Source.FieldNo(Layout));
        Migrate.PlanCustomReportLayout(Source, Report::"Payment FI", TempPlanned);
        Target := TempPlanned;
        Target.Layout.CreateOutStream(Output, TextEncoding::UTF8);
        Output.WriteText('existing replacement content');
        Target.Insert(false);
        Assert.IsFalse(TryValidateReportLayouts(32000005, Report::"Payment FI"), 'Conflicting RDLC content must be rejected.');
        Assert.ExpectedError('field 7 conflicts');
        Source.Get(Source.Code);
        Assert.AreEqual(OriginalHash, GetLayoutHash(Source, Source.FieldNo(Layout)), 'A content conflict must preserve the original RDLC.');
        Source.Delete(false);
        Target.Delete(false);
    end;

    [Test]
    procedure MissingExtensionColumnCannotPassDatasetValidation()
    var
        Source: Record "Custom Report Layout";
        Target: Record "Custom Report Layout";
        Migrate: Codeunit "Banking Payments Migrate FI";
        Content: BigText;
        Input: InStream;
        Output: OutStream;
        LayoutText: Text;
        OriginalHash: Text;
        OriginalModifiedAt: DateTime;
    begin
        CreateCompatibleClassicLayout(Source, '', 32000005, Report::"Payment FI");
        Source.Layout.CreateInStream(Input, TextEncoding::UTF8);
        Content.Read(Input);
        Content.GetSubText(LayoutText, 1);
        LayoutText := LayoutText.Replace('No_BankAccount', 'RemovedLegacyExtensionColumn');
        Source.Layout.CreateOutStream(Output, TextEncoding::UTF8);
        Output.WriteText(LayoutText);
        Source.Modify(false);
        Source.Get(Source.Code);
        OriginalHash := GetLayoutHash(Source, Source.FieldNo(Layout));
        OriginalModifiedAt := Source.SystemModifiedAt;
        Assert.IsFalse(TryValidateReportLayouts(32000005, Report::"Payment FI"), 'An unknown dataset field must be rejected.');
        Assert.ExpectedError('RemovedLegacyExtensionColumn');
        Assert.ExpectedError('Original content and selections are unchanged');
        Assert.IsFalse(Target.Get(Migrate.GetMappedLayoutCode(Source)), 'Preflight must not leave a replacement for an incompatible dataset.');
        Source.Get(Source.Code);
        Assert.AreEqual(OriginalHash, GetLayoutHash(Source, Source.FieldNo(Layout)), 'Validation must not remove unavailable extension fields from the original.');
        Assert.AreEqual(OriginalModifiedAt, Source.SystemModifiedAt, 'Validation must not update the original audit stamp.');
        Source.Delete(false);
    end;

    [Test]
    procedure ProcessingOnlyReportCannotAcquireAnUnprovenLayout()
    var
        Source: Record "Custom Report Layout";
        TempPlanned: Record "Custom Report Layout" temporary;
    begin
        CreateCompatibleClassicLayout(Source, '', 13403, Report::"Payment FI");
        Assert.IsFalse(TryPlanCustomReportLayout(Source, Report::"Export SEPA Payment File FI", TempPlanned), 'An unsupported report pair must be rejected.');
        Assert.ExpectedError('This release cannot complete cutover with unsupported layout originals or selections');
        Source.Get(Source.Code);
        Assert.AreEqual(13403, Source."Report ID", 'An unsupported report pair must retain its original layout.');
        Source.Delete(false);
    end;

    [Test]
    procedure ClassicPrintAndEmailBodySelectionsUseTheSameMapping()
    var
        Layout: Record "Custom Report Layout";
        TempSource: Record "Report Selections" temporary;
        TempPlanned: Record "Report Selections" temporary;
        Migrate: Codeunit "Banking Payments Migrate FI";
    begin
        CreateCompatibleClassicLayout(Layout, '', 32000005, Report::"Payment FI");
        TempSource.Usage := TempSource.Usage::"P.Order";
        TempSource.Sequence := '7';
        TempSource."Report ID" := 32000005;
        TempSource."Custom Report Layout Code" := Layout.Code;
        TempSource."Use for Email Body" := true;
        TempSource."Use for Email Attachment" := false;
        TempSource."Email Body Layout Type" := TempSource."Email Body Layout Type"::"Custom Report Layout";
        TempSource."Email Body Layout Code" := Layout.Code;
        TempSource.Insert(false);
        Migrate.PlanReportSelection(TempSource, Report::"Payment FI", TempPlanned);
        Assert.AreEqual(Report::"Payment FI", TempPlanned."Report ID", 'The stored report and layout references must be mapped together.');
        Assert.AreEqual(Migrate.GetMappedLayoutCode(Layout), TempPlanned."Custom Report Layout Code", 'Print must use the deterministic counterpart.');
        Assert.AreEqual(TempPlanned."Custom Report Layout Code", TempPlanned."Email Body Layout Code", 'The body must not silently fall back to a built-in layout.');
        Assert.IsTrue(TempPlanned."Use for Email Body", 'Body selection flags must remain unchanged.');
        Assert.IsFalse(TempPlanned."Use for Email Attachment", 'A disabled attachment must not be enabled.');
        Assert.AreEqual(TempSource.SystemId, TempPlanned.SystemId, 'The same company-specific selector keeps its identity.');
        Assert.AreEqual(Layout.Code, TempSource."Email Body Layout Code", 'Planning must leave the legacy choice unchanged.');
    end;

    [Test]
    procedure CustomerAndVendorOverridesPreserveContactsAndEmailChoices()
    begin
        VerifyCustomSelectorPlan(18);
        VerifyCustomSelectorPlan(23);
    end;

    [Test]
    procedure SharedSelectionCannotUseAnotherCompanysLayout()
    var
        Layout: Record "Custom Report Layout";
        TempSource: Record "Report Layout Selection" temporary;
        TempPlanned: Record "Report Layout Selection" temporary;
        Migrate: Codeunit "Banking Payments Migrate FI";
    begin
        CreateCompatibleClassicLayout(Layout, CopyStr(CompanyName(), 1, 30), 32000005, Report::"Payment FI");
        CreateBuiltInSelection(TempSource, '');
        TempSource.Type := TempSource.Type::"Custom Layout";
        TempSource."Custom Report Layout Code" := Layout.Code;
        TempSource.Modify(false);
        asserterror Migrate.PlanLayoutSelection(TempSource, Report::"Payment FI", TempPlanned);
        Assert.ExpectedError('outside this scope');
        Assert.AreEqual(Layout.Code, TempSource."Custom Report Layout Code", 'An invalid scope must not be repaired by changing the legacy selection.');
    end;

    [Test]
    procedure NamedEmailAttachmentCannotBeMistakenForClassicLayout()
    var
        TempSource: Record "Custom Report Selection" temporary;
        TempPlanned: Record "Custom Report Selection" temporary;
        Migrate: Codeunit "Banking Payments Migrate FI";
    begin
        TempSource."Report ID" := 32000005;
        TempSource."Email Attachment Layout Name" := 'Existing named attachment';
        TempSource."Email Attachment Layout AppID" := CreateGuid();
        TempSource.Insert(false);
        asserterror Migrate.PlanCustomReportSelection(TempSource, Report::"Payment FI", TempPlanned);
        Assert.ExpectedError('Export this layout');
        Assert.ExpectedError('export/adapt/import/reselect alone does not unblock this release');
        Assert.AreEqual('Existing named attachment', TempSource."Email Attachment Layout Name", 'A named attachment must never be dropped during classic mapping.');
    end;

    [Test]
    procedure CustomDefaultConflictLeavesBothReportChoicesUntouched()
    var
        Layout: Record "Custom Report Layout";
        TargetLayout: Record "Custom Report Layout";
        Source: Record "Report Layout Selection";
        Target: Record "Report Layout Selection";
        Migrate: Codeunit "Banking Payments Migrate FI";
    begin
        CreateCompatibleClassicLayout(Layout, '', 32000005, Report::"Payment FI");
        Source."Report ID" := 32000005;
        Source."Company Name" := CopyStr(CompanyName(), 1, 30);
        Source.Type := Source.Type::"Custom Layout";
        Source."Custom Report Layout Code" := Layout.Code;
        Source.Insert(false);
        Target."Report ID" := Report::"Payment FI";
        Target."Company Name" := Source."Company Name";
        Target.Type := Target.Type::"RDLC (built-in)";
        Target.Insert(false);
        Assert.IsFalse(TryValidateReportLayouts(32000005, Report::"Payment FI"), 'Conflicting report choices must be rejected.');
        Assert.ExpectedError('field 4 conflicts');
        Assert.IsFalse(TargetLayout.Get(Migrate.GetMappedLayoutCode(Layout)), 'Selection preflight must finish before inserting any counterpart.');
        Source.Get(32000005, Source."Company Name");
        Target.Get(Report::"Payment FI", Target."Company Name");
        Assert.AreEqual(Layout.Code, Source."Custom Report Layout Code", 'The original custom choice must remain selected.');
        Assert.AreEqual(Target.Type::"RDLC (built-in)", Target.Type, 'A conflicting replacement choice must not be overwritten.');
        Source.Delete(false);
        Target.Delete(false);
        Layout.Delete(false);
    end;

    [Test]
    procedure ReplacementDefaultWithoutLegacyChoiceRequiresReconciliation()
    var
        Source: Record "Report Layout Selection";
        Target: Record "Report Layout Selection";
    begin
        Target."Report ID" := Report::"Payment FI";
        Target."Company Name" := CopyStr(CompanyName(), 1, 30);
        Target.Type := Target.Type::"RDLC (built-in)";
        Target.Insert(false);
        Assert.IsFalse(Source.Get(32000005, Target."Company Name"), 'The fixture requires an implicit legacy default.');
        Assert.IsFalse(TryValidateReportLayouts(32000005, Report::"Payment FI"), 'An unmatched replacement choice must be rejected.');
        Assert.ExpectedError('field 4 conflicts');
        Target.Get(Report::"Payment FI", Target."Company Name");
        Assert.AreEqual(Target.Type::"RDLC (built-in)", Target.Type, 'An unmatched replacement default must be reconciled, not overwritten.');
        Assert.IsFalse(Source.Get(32000005, Target."Company Name"), 'Validation must not invent a historical choice.');
        Target.Delete(false);
    end;

    [Test]
    procedure MissingClassicLayoutReferenceDoesNotBecomeDefault()
    var
        TempSource: Record "Report Selections" temporary;
        TempPlanned: Record "Report Selections" temporary;
        Migrate: Codeunit "Banking Payments Migrate FI";
    begin
        TempSource."Report ID" := 32000005;
        TempSource."Custom Report Layout Code" := 'FI-MISSING-LAYOUT';
        TempSource.Insert(false);
        asserterror Migrate.PlanReportSelection(TempSource, Report::"Payment FI", TempPlanned);
        Assert.ExpectedError('original layout is missing');
        Assert.AreEqual('FI-MISSING-LAYOUT', TempSource."Custom Report Layout Code", 'A dangling custom reference must not silently become the default.');
    end;

    [Test]
    procedure ReplacementSelectorCannotKeepALegacyReportsLayoutCode()
    var
        Layout: Record "Custom Report Layout";
        Source: Record "Custom Report Selection";
    begin
        CreateCompatibleClassicLayout(Layout, '', 32000005, Report::"Payment FI");
        Source."Source Type" := 23;
        Source."Source No." := 'FI-AMBIGUOUS-CHOICE';
        Source."Report ID" := Report::"Payment FI";
        Source."Custom Report Layout Code" := Layout.Code;
        Source.Insert(false);
        Assert.IsFalse(TryValidateReportLayouts(32000005, Report::"Payment FI"), 'An ambiguous cross-report reference must be rejected.');
        Assert.ExpectedError('Custom Report Selection');
        Source.Get(Source."Source Type", Source."Source No.", Source.Usage, Source.Sequence);
        Assert.AreEqual(Layout.Code, Source."Custom Report Layout Code", 'An ambiguous cross-report reference requires explicit reconciliation.');
        Source.Delete(false);
        Layout.Delete(false);
    end;

    [Test]
    procedure SharedWordLayoutFailurePreservesBothBlobsAndAudit()
    var
        Layout: Record "Custom Report Layout";
    begin
        CreateWordLayout(Layout, '');
        VerifyWordLayoutFailurePreservesContent(Layout, '');
        Layout.Delete(false);
    end;

    [Test]
    procedure CompanyWordLayoutFailurePreservesBothBlobsAndAudit()
    var
        Layout: Record "Custom Report Layout";
    begin
        CreateWordLayout(Layout, CopyStr(CompanyName(), 1, 30));
        VerifyWordLayoutFailurePreservesContent(Layout, CopyStr(CompanyName(), 1, 30));
        Layout.Delete(false);
    end;

    [Test]
    procedure OtherCompanyCustomLayoutDoesNotBlockCurrentCompany()
    var
        Layout: Record "Custom Report Layout";
        Migrate: Codeunit "Banking Payments Migrate FI";
    begin
        Layout.Code := 'FI-LAYOUT-OTHER';
        Layout."Report ID" := 32000005;
        Layout."Company Name" := CopyStr(CreateGuid(), 1, 30);
        Layout.Insert(false);
        Migrate.ValidateReportLayouts(32000005, Report::"Payment FI");
        Layout.Get('FI-LAYOUT-OTHER');
        Assert.AreEqual(32000005, Layout."Report ID", 'A not-yet-migrated company must keep its own legacy layout.');
        Layout.Delete(false);
    end;

    [Test]
    procedure SharedModernSelectionMustNotBeSilentlyRetargeted()
    var
        Selection: Record "Tenant Report Layout Selection";
    begin
        Selection."Report ID" := 32000005;
        Selection."Company Name" := '';
        Selection."Layout Name" := 'FI shared user-defined layout';
        Selection.Insert(false);
        Assert.IsFalse(TryValidateReportLayouts(32000005, Report::"Payment FI"), 'A shared modern selection must be rejected.');
        Assert.ExpectedError('Tenant Report Layout Selection');
        Selection.Get(32000005, '', Selection."User ID");
        Assert.AreEqual('FI shared user-defined layout', Selection."Layout Name", 'The shared modern selection must remain unchanged.');
        Selection.Delete(false);
    end;

    [Test]
    procedure ReplacementUserSelectionRequiresExplicitReconciliation()
    var
        Selection: Record "Tenant Report Layout Selection";
        UserId: Guid;
    begin
        UserId := CreateGuid();
        Selection."Report ID" := Report::"Payment FI";
        Selection."Company Name" := CopyStr(CompanyName(), 1, 30);
        Selection."User ID" := UserId;
        Selection."Layout Name" := 'FI existing user choice';
        Selection.Insert(false);
        Assert.IsFalse(TryValidateReportLayouts(32000005, Report::"Payment FI"), 'A user-specific replacement choice must be reconciled.');
        Assert.ExpectedError('approved audit-preserving layout-content and selection mapping');
        Selection.Get(Report::"Payment FI", CopyStr(CompanyName(), 1, 30), UserId);
        Assert.AreEqual('FI existing user choice', Selection."Layout Name", 'A user-specific replacement override must not be ignored or overwritten.');
        Selection.Delete(false);
    end;

    local procedure VerifyCompatibleClassicLayout(ScopeCompany: Text[30]; OldId: Integer; NewId: Integer)
    var
        Source: Record "Custom Report Layout";
        TempPlanned: Record "Custom Report Layout" temporary;
        Target: Record "Custom Report Layout";
        TempSelection: Record "Report Layout Selection" temporary;
        TempPlannedSelection: Record "Report Layout Selection" temporary;
        Migrate: Codeunit "Banking Payments Migrate FI";
        OriginalSystemId: Guid;
        TargetSystemId: Guid;
        OriginalModifiedAt: DateTime;
        OriginalLayoutHash: Text;
        OriginalXmlHash: Text;
    begin
        CreateCompatibleClassicLayout(Source, ScopeCompany, OldId, NewId);
        OriginalSystemId := Source.SystemId;
        OriginalModifiedAt := Source.SystemModifiedAt;
        OriginalLayoutHash := GetLayoutHash(Source, Source.FieldNo(Layout));
        OriginalXmlHash := GetLayoutHash(Source, Source.FieldNo("Custom XML Part"));
        Migrate.PlanCustomReportLayout(Source, NewId, TempPlanned);
        Assert.IsTrue(IsNullGuid(TempPlanned.SystemId), 'A planned counterpart must not reuse a source or temporary identity.');
        Assert.AreEqual(ScopeCompany, TempPlanned."Company Name", 'Classic layout scope must remain shared or company-specific.');
        Assert.AreEqual(Source.Description, TempPlanned.Description, 'The custom layout name must survive.');
        Assert.AreEqual(Source.Type, TempPlanned.Type, 'The layout format must survive.');
        Assert.AreEqual(Source."App ID", TempPlanned."App ID", 'Classic application identity metadata must be retained.');
        Assert.AreEqual(Source."Last Modified", TempPlanned."Last Modified", 'Stored historical modification information must survive.');
        Assert.AreEqual(OriginalLayoutHash, GetLayoutHash(TempPlanned, TempPlanned.FieldNo(Layout)), 'The RDLC stream must be copied byte for byte.');
        Assert.AreEqual(OriginalXmlHash, GetLayoutHash(TempPlanned, TempPlanned.FieldNo("Custom XML Part")), 'The independent XML stream must be copied byte for byte.');
        Target := TempPlanned;
        Target.Insert(false);
        TargetSystemId := Target.SystemId;
        Migrate.ValidateReportLayouts(OldId, NewId);
        Migrate.ValidateReportLayouts(OldId, NewId);
        TempSelection."Report ID" := OldId;
        TempSelection."Company Name" := ScopeCompany;
        TempSelection.Type := TempSelection.Type::"Custom Layout";
        TempSelection."Custom Report Layout Code" := Source.Code;
        TempSelection.Insert(false);
        Migrate.PlanLayoutSelection(TempSelection, NewId, TempPlannedSelection);
        Assert.AreEqual(Target.Code, TempPlannedSelection."Custom Report Layout Code", 'The selection must point at the repeat-safe counterpart.');
        Assert.AreEqual(ScopeCompany, TempPlannedSelection."Company Name", 'The selection must retain its scope.');
        Assert.AreEqual(TempSelection.Type, TempPlannedSelection.Type, 'Custom must never become built-in.');
        Target.Get(Target.Code);
        Assert.AreEqual(TargetSystemId, Target.SystemId, 'Retry validation must retain the existing target identity.');
        Assert.AreNotEqual(OriginalSystemId, TargetSystemId, 'Two rows in the same table require different identities.');
        Source.Get(Source.Code);
        Assert.AreEqual(OldId, Source."Report ID", 'The legacy layout must remain attached to its original report.');
        Assert.AreEqual(OriginalSystemId, Source.SystemId, 'The original layout identity must be preserved.');
        Assert.AreEqual(OriginalModifiedAt, Source.SystemModifiedAt, 'Planning and repeat validation must not stamp the original.');
        Assert.AreEqual(OriginalLayoutHash, GetLayoutHash(Source, Source.FieldNo(Layout)), 'The original RDLC bytes must survive.');
        Assert.AreEqual(OriginalXmlHash, GetLayoutHash(Source, Source.FieldNo("Custom XML Part")), 'The original XML bytes must survive.');
        Source.Delete(false);
        Target.Delete(false);
    end;

    local procedure VerifyCustomSelectorPlan(SourceType: Integer)
    var
        Layout: Record "Custom Report Layout";
        TempSource: Record "Custom Report Selection" temporary;
        TempPlanned: Record "Custom Report Selection" temporary;
        Migrate: Codeunit "Banking Payments Migrate FI";
        Output: OutStream;
        Input: InStream;
        Contacts: Text;
    begin
        CreateCompatibleClassicLayout(Layout, CopyStr(CompanyName(), 1, 30), 32000005, Report::"Payment FI");
        TempSource."Source Type" := SourceType;
        TempSource."Source No." := 'FI-CUSTOM-SELECTOR';
        TempSource.Usage := TempSource.Usage::"P.Order";
        TempSource."Report ID" := 32000005;
        TempSource."Custom Report Layout Code" := Layout.Code;
        TempSource."Email Body Layout Code" := Layout.Code;
        TempSource."Use for Email Body" := true;
        TempSource."Use for Email Attachment" := true;
        TempSource."Send To Email" := 'retained@example.com';
        TempSource."Selected Contacts Filter".CreateOutStream(Output, TextEncoding::UTF8);
        Output.WriteText('retained-contact-filter');
        TempSource.Insert(false);
        Migrate.PlanCustomReportSelection(TempSource, Report::"Payment FI", TempPlanned);
        Assert.AreEqual(SourceType, TempPlanned."Source Type", 'Customer/vendor ownership must survive.');
        Assert.AreEqual(TempSource."Source No.", TempPlanned."Source No.", 'The selected customer/vendor must not change.');
        Assert.AreEqual(TempSource.SystemId, TempPlanned.SystemId, 'Remapping in place must retain selector identity.');
        Assert.AreEqual(TempSource.SystemModifiedAt, TempPlanned.SystemModifiedAt, 'Planning must retain selector audit.');
        Assert.AreEqual(TempSource."Send To Email", TempPlanned."Send To Email", 'The recipient must survive.');
        Assert.IsTrue(TempPlanned."Use for Email Body" and TempPlanned."Use for Email Attachment", 'Both email flags must survive.');
        Assert.AreEqual(Migrate.GetMappedLayoutCode(Layout), TempPlanned."Custom Report Layout Code", 'The customer/vendor print override must map.');
        Assert.AreEqual(TempPlanned."Custom Report Layout Code", TempPlanned."Email Body Layout Code", 'The email body override must map too.');
        TempPlanned."Selected Contacts Filter".CreateInStream(Input, TextEncoding::UTF8);
        Input.ReadText(Contacts);
        Assert.AreEqual('retained-contact-filter', Contacts, 'Selected-contact content must survive planning without DataTransfer.');
        Assert.AreEqual(Layout.Code, TempSource."Custom Report Layout Code", 'Planning must not mutate the source override.');
        Layout.Delete(false);
    end;

    local procedure CreateCompatibleClassicLayout(var Layout: Record "Custom Report Layout"; ScopeCompany: Text[30]; OldId: Integer; LayoutReportId: Integer)
    var
        BuiltInLayout: Record "Report Layout List";
        Content: BigText;
        Input: InStream;
        Output: OutStream;
        LayoutText: Text;
    begin
        Layout.Init();
        Layout.Code := CopyStr(DelChr(Format(CreateGuid()), '=', '{}-'), 1, MaxStrLen(Layout.Code));
        Layout."Report ID" := OldId;
        Layout."Company Name" := ScopeCompany;
        Layout.Type := Layout.Type::RDLC;
        Layout."File Extension" := 'RDLC';
        Layout.Description := 'Retained Finnish classic layout';
        Layout."Last Modified" := CreateDateTime(20260101D, 120000T);
        Layout."Last Modified by User" := 'Historical user';
        Layout."App ID" := CreateGuid();
        BuiltInLayout.SetRange("Report ID", LayoutReportId);
        BuiltInLayout.SetRange("Layout Format", BuiltInLayout."Layout Format"::RDLC);
        BuiltInLayout.FindFirst();
        Layout.Layout.CreateOutStream(Output);
        Assert.IsTrue(BuiltInLayout.Layout.ExportStream(Output), 'The compiled replacement RDLC must be available as a compatible fixture.');
        Layout.Layout.CreateInStream(Input, TextEncoding::UTF8);
        Content.Read(Input);
        Content.GetSubText(LayoutText, 1);
        LayoutText := LayoutText.Replace('<Value>=Globals!ExecutionTime</Value>', '<Value>Retained Finnish custom heading</Value>');
        Assert.IsTrue(StrPos(LayoutText, 'Retained Finnish custom heading') > 0, 'The fixture must exercise a visible customization, not just built-in bytes.');
        Layout.Layout.CreateOutStream(Output, TextEncoding::UTF8);
        Output.WriteText(LayoutText);
        Layout."Custom XML Part".CreateOutStream(Output, TextEncoding::UTF8);
        Output.WriteText('<retained-custom-xml />');
        Layout.Insert(false);
    end;

    local procedure GetLayoutHash(Layout: Record "Custom Report Layout"; FieldId: Integer): Text
    var
        Blob: Codeunit "Temp Blob";
        Cryptography: Codeunit "Cryptography Management";
        Input: InStream;
        HashAlgorithm: Option MD5,SHA1,SHA256,SHA384,SHA512;
    begin
        Blob.FromRecord(Layout, FieldId);
        Blob.CreateInStream(Input);
        exit(Cryptography.GenerateHash(Input, HashAlgorithm::SHA256));
    end;

    local procedure CreateBuiltInSelection(var Selection: Record "Report Layout Selection" temporary; ScopeCompany: Text[30])
    begin
        Selection."Report ID" := 32000005;
        Selection."Company Name" := ScopeCompany;
        Selection."Report Name" := 'Historical payment name';
        Selection.Type := Selection.Type::"RDLC (built-in)";
        Selection.SystemId := CreateGuid();
        Selection.SystemCreatedAt := CreateDateTime(20260101D, 120000T);
        Selection.SystemModifiedAt := CreateDateTime(20260102D, 120000T);
        Selection.SystemCreatedBy := CreateGuid();
        Selection.SystemModifiedBy := CreateGuid();
        Selection.Insert(false, true);
    end;

    local procedure CreateWordLayout(var Layout: Record "Custom Report Layout"; ScopeCompany: Text[30])
    var
        Output: OutStream;
    begin
        Layout.Code := 'FI-LAYOUT-CONTENT';
        Layout."Report ID" := 32000005;
        Layout."Company Name" := ScopeCompany;
        Layout.Type := Layout.Type::Word;
        Layout.Layout.CreateOutStream(Output, TextEncoding::UTF8);
        Output.WriteText('retained-layout-content');
        Layout."Custom XML Part".CreateOutStream(Output, TextEncoding::UTF8);
        Output.WriteText('<retained-custom-xml />');
        Layout.Insert(false);
    end;

    local procedure VerifyWordLayoutFailurePreservesContent(var Layout: Record "Custom Report Layout"; ScopeCompany: Text[30])
    var
        Input: InStream;
        Content: Text;
        SystemId: Guid;
        ModifiedAt: DateTime;
    begin
        Layout.Get(Layout.Code);
        SystemId := Layout.SystemId;
        ModifiedAt := Layout.SystemModifiedAt;
        Assert.IsFalse(TryValidateReportLayouts(32000005, Report::"Payment FI"), 'An unsupported Word layout must be rejected.');
        Assert.ExpectedError('approved audit-preserving layout-content and selection mapping');
        Assert.ExpectedError('This release cannot complete cutover with unsupported layout originals or selections');
        Assert.ExpectedError('Originals, content and selections are preserved');
        Assert.ExpectedError('export/adapt/import/reselect alone does not unblock this release');
        Layout.Get('FI-LAYOUT-CONTENT');
        Layout.CalcFields(Layout, "Custom XML Part");
        Layout.Layout.CreateInStream(Input, TextEncoding::UTF8);
        Input.ReadText(Content);
        Assert.AreEqual('retained-layout-content', Content, 'Failure must not truncate or replace the layout BLOB.');
        Layout."Custom XML Part".CreateInStream(Input, TextEncoding::UTF8);
        Input.ReadText(Content);
        Assert.AreEqual('<retained-custom-xml />', Content, 'Failure must preserve the independent custom XML BLOB.');
        Assert.AreEqual(SystemId, Layout.SystemId, 'The legacy layout identity must remain unchanged.');
        Assert.AreEqual(ModifiedAt, Layout.SystemModifiedAt, 'Validation must not stamp the shared layout.');
        Assert.AreEqual(ScopeCompany, Layout."Company Name", 'Failure must not alter layout ownership.');
        Assert.AreEqual(32000005, Layout."Report ID", 'Failure must keep the original report-to-layout relationship.');
    end;

    [TryFunction]
    local procedure TryValidateMatchingRow(Source: RecordRef; Target: RecordRef)
    var
        Migrate: Codeunit "Banking Payments Migrate FI";
    begin
        Migrate.ValidateMatchingRow(Source, Target);
    end;

    [TryFunction]
    local procedure TryMigrateDuringLifecycle()
    var
        Migrate: Codeunit "Banking Payments Migrate FI";
    begin
        Migrate.MigrateDuringLifecycle();
    end;

    [TryFunction]
    local procedure TryValidateReportLayouts(OldId: Integer; NewId: Integer)
    var
        Migrate: Codeunit "Banking Payments Migrate FI";
    begin
        Migrate.ValidateReportLayouts(OldId, NewId);
    end;

    [TryFunction]
    local procedure TryPlanCustomReportLayout(Source: Record "Custom Report Layout"; NewId: Integer; var Planned: Record "Custom Report Layout" temporary)
    var
        Migrate: Codeunit "Banking Payments Migrate FI";
    begin
        Migrate.PlanCustomReportLayout(Source, NewId, Planned);
    end;
}
