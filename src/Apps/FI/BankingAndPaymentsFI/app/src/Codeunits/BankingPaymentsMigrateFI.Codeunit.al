// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Bank.Payment;

using Microsoft.Bank.Setup;
using Microsoft.Foundation.Reporting;
using System.Environment;
using System.Environment.Configuration;
using System.Reflection;
using System.Security.Encryption;
using System.Upgrade;
using System.Utilities;

codeunit 13582 "Banking Payments Migrate FI"
{
    Access = Internal;

    [CommitBehavior(CommitBehavior::Error)]
    internal procedure CompleteCloudMigration()
    var
        HybridDeployment: Codeunit "Hybrid Deployment";
        UpgradeTag: Codeunit "Upgrade Tag";
        Tags: Codeunit "Banking Payments Tags FI";
        SourceVersion: Decimal;
        SourceTagNotInTargetBackup: Boolean;
    begin
        if GetExecutionContext() <> ExecutionContext::Upgrade then
            Error(LifecycleRequiredErr);
        if not HybridDeployment.IsCloudMigrationEnabled() then
            Error(CloudUpgradeRequiredErr);
        if not HybridDeployment.VerifyCanStartUpgrade(CompanyName()) then
            Error(CloudUpgradeRequiredErr);
        if not HybridDeployment.GetCloudMigrationSourceContext(Tags.GetMigrationTag(), SourceVersion, SourceTagNotInTargetBackup) then
            Error(CloudSourceUnknownErr);
        ValidateCloudSource(SourceVersion, SourceTagNotInTargetBackup);
        if SourceVersion >= 30 then
            exit;
        if UpgradeTag.HasUpgradeTagSkipped(Tags.GetMigrationTag(), CopyStr(CompanyName(), 1, 30)) then
            Error(SkippedMigrationErr);
        // Cloud mappings have populated the new schema. Copying legacy defaults here would erase it.
        ValidateStoredReportLayouts();
        RemapStoredObjects();
        UpgradeTag.SetUpgradeTag(Tags.GetMigrationTag());
    end;

    internal procedure ValidateCloudSource(SourceVersion: Decimal; SourceTagNotInTargetBackup: Boolean)
    begin
        if SourceVersion <= 0 then
            Error(CloudSourceUnknownErr);
        if (SourceVersion >= 30) and not SourceTagNotInTargetBackup then
            Error(SourceCutoverRequiredErr);
    end;

    [CommitBehavior(CommitBehavior::Error)]
    procedure MigrateDuringLifecycle()
    var
        UpgradeTag: Codeunit "Upgrade Tag";
        Tags: Codeunit "Banking Payments Tags FI";
    begin
        if UpgradeTag.HasUpgradeTag(Tags.GetMigrationTag()) then begin
            if UpgradeTag.HasUpgradeTagSkipped(Tags.GetMigrationTag(), CopyStr(CompanyName(), 1, 30)) then
                Error(SkippedMigrationErr);
            exit;
        end;
        if GetExecutionContext() = ExecutionContext::Normal then
            Error(LifecycleRequiredErr);

        ValidateLegacySchema();
        ValidateStoredReportLayouts();
        CopyTable(32000000, Database::"Reference File Setup FI");
        CopyTable(32000001, Database::"Ref. Payment - Imported FI");
        CopyTable(32000002, Database::"Ref. Payment - Exported FI");
        CopyTable(32000003, Database::"Foreign Payment Types FI");
        CopyTable(32000004, Database::"Ref. Payment Export Buffer FI");
        CopyStandardFields(false);
        RemapStoredObjects();
        UpgradeTag.SetUpgradeTag(Tags.GetMigrationTag());
    end;

    internal procedure ValidateLegacySchema()
    var
        Objects: Record AllObj;
        SourceTableIds: List of [Integer];
        SourceTableId: Integer;
    begin
        SourceTableIds.AddRange(32000000, 32000001, 32000002, 32000003, 32000004);
        foreach SourceTableId in SourceTableIds do
            if not Objects.Get(Objects."Object Type"::Table, SourceTableId) then
                Error(MissingTableErr, SourceTableId);
        CopyStandardFields(true);
    end;

    local procedure CopyStandardFields(ValidateOnly: Boolean)
    begin
        CopyField(81, 32000000, 13511, ValidateOnly);
        CopyField(81, 32000001, 13512, ValidateOnly);
        CopyField(81, 32000002, 13513, ValidateOnly);
        CopyField(81, 32000003, 13514, ValidateOnly);
        CopyField(81, 32000004, 13515, ValidateOnly);
        CopyField(181, 32000000, 13511, ValidateOnly);
        CopyField(181, 32000001, 13512, ValidateOnly);
        CopyField(181, 32000002, 13513, ValidateOnly);
        CopyField(181, 32000003, 13514, ValidateOnly);
        CopyField(181, 32000004, 13515, ValidateOnly);
        CopyField(3, 32000001, 13516, ValidateOnly);
        CopyField(38, 32000000, 13512, ValidateOnly);
        CopyField(38, 32000001, 13513, ValidateOnly);
        CopyField(38, 32000002, 13514, ValidateOnly);
        CopyField(122, 32000000, 13512, ValidateOnly);
        CopyField(122, 32000001, 13513, ValidateOnly);
        CopyField(122, 32000002, 13514, ValidateOnly);
        CopyField(317, 32000000, 13517, ValidateOnly);
        CopyField(25, 32000000, 13512, ValidateOnly);
        CopyField(25, 32000001, 13513, ValidateOnly);
        CopyField(25, 32000002, 13514, ValidateOnly);
        CopyField(25, 32000003, 13515, ValidateOnly);
        CopyField(312, 32000000, 13519, ValidateOnly);
        CopyField(23, 32000000, 13520, ValidateOnly);
        CopyField(288, 13400, 13521, ValidateOnly);
        CopyField(288, 32000001, 13522, ValidateOnly);
        CopyField(1383, 32000000, 13520, ValidateOnly);
        CopyField(287, 32000001, 13522, ValidateOnly);
        CopyField(112, 32000000, 13511, ValidateOnly);
        CopyField(21, 32000000, 13511, ValidateOnly);
        CopyField(21, 32000001, 13516, ValidateOnly);
        CopyField(297, 32000000, 13511, ValidateOnly);
        CopyField(298, 32000000, 13511, ValidateOnly);
        CopyField(296, 32000000, 13511, ValidateOnly);
        CopyField(311, 32000000, 13523, ValidateOnly);
        CopyField(311, 32000001, 13524, ValidateOnly);
        CopyField(311, 32000002, 13525, ValidateOnly);
        CopyField(311, 32000003, 13526, ValidateOnly);
        CopyField(311, 32000004, 13527, ValidateOnly);
        CopyField(311, 32000005, 13528, ValidateOnly);
        CopyField(5992, 32000000, 13511, ValidateOnly);
    end;

    local procedure CopyField(TableId: Integer; SourceFieldId: Integer; TargetFieldId: Integer; ValidateOnly: Boolean)
    var
        Source: RecordRef;
        Transfer: DataTransfer;
    begin
        Source.Open(TableId);
        if not Source.FieldExist(SourceFieldId) then
            Error(MissingSchemaErr, TableId, SourceFieldId);
        if not Source.FieldExist(TargetFieldId) then
            Error(MissingSchemaErr, TableId, TargetFieldId);
        ValidateFieldDestination(Source, SourceFieldId, TargetFieldId);
        Source.Close();
        if ValidateOnly then
            exit;
        Transfer.SetTables(TableId, TableId);
        Transfer.AddFieldValue(SourceFieldId, TargetFieldId);
        Transfer.UpdateAuditFields(false);
        Transfer.CopyFields();
    end;

    internal procedure ValidateFieldDestination(Source: RecordRef; SourceFieldId: Integer; TargetFieldId: Integer)
    var
        Defaults: RecordRef;
        SourceField: FieldRef;
        TargetField: FieldRef;
        DefaultField: FieldRef;
        OriginalView: Text;
    begin
        Defaults.Open(Source.Number(), true);
        Defaults.Init();
        DefaultField := Defaults.Field(TargetFieldId);
        OriginalView := Source.GetView();
        Source.SetLoadFields(SourceFieldId, TargetFieldId);
        TargetField := Source.Field(TargetFieldId);
        TargetField.SetFilter('<>%1', DefaultField.Value);
        if Source.FindSet() then
            repeat
                SourceField := Source.Field(SourceFieldId);
                TargetField := Source.Field(TargetFieldId);
                if TargetField.Value <> SourceField.Value then
                    Error(ConflictErr, Source.Number(), Format(Source.RecordId), TargetFieldId);
            until Source.Next() = 0;
        Source.SetView(OriginalView);
        Source.SetLoadFields();
        Defaults.Close();
    end;

    local procedure CopyTable(SourceTableId: Integer; TargetTableId: Integer)
    var
        Source: RecordRef;
        Target: RecordRef;
        SourceField: FieldRef;
        TargetField: FieldRef;
        PrimaryKey: KeyRef;
        Transfer: DataTransfer;
        FieldNos: List of [Integer];
        FieldNo: Integer;
        SystemFieldId: Integer;
        KeyIndex: Integer;
    begin
        FieldNos := GetMigratedTableFieldNos(TargetTableId);
        Source.Open(SourceTableId);
        Target.Open(TargetTableId);
        Source.LockTable();
        Target.LockTable();
        if Source.FindSet() then
            repeat
                Target.Init();
                PrimaryKey := Source.KeyIndex(1);
                for KeyIndex := 1 to PrimaryKey.FieldCount() do begin
                    SourceField := PrimaryKey.FieldIndex(KeyIndex);
                    TargetField := Target.Field(SourceField.Number);
                    TargetField.Value := SourceField.Value;
                end;
                if Target.Find('=') then
                    ValidateMatchingRow(Source, Target)
                else begin
                    TargetField := Target.Field(2000000000);
                    TargetField.SetRange(Source.Field(2000000000).Value);
                    if Target.FindFirst() then
                        Error(ConflictErr, TargetTableId, Format(Target.RecordId), 2000000000);
                    TargetField.SetRange();
                    Clear(Transfer);
                    Transfer.SetTables(SourceTableId, TargetTableId);
                    foreach FieldNo in FieldNos do
                        Transfer.AddFieldValue(FieldNo, FieldNo);
                    // CopyRows supports identity and audit fields, but not rowversion/timestamp.
                    for SystemFieldId := 2000000000 to 2000000004 do
                        Transfer.AddFieldValue(SystemFieldId, SystemFieldId);
                    for KeyIndex := 1 to PrimaryKey.FieldCount() do begin
                        SourceField := PrimaryKey.FieldIndex(KeyIndex);
                        Transfer.AddSourceFilter(SourceField.Number, '=%1', SourceField.Value);
                    end;
                    Transfer.CopyRows();
                end;
            until Source.Next() = 0;
        Target.Close();
        Source.Close();
    end;

    internal procedure ValidateMatchingRow(Source: RecordRef; Target: RecordRef)
    var
        SourceField: FieldRef;
        TargetField: FieldRef;
        FieldNos: List of [Integer];
        FieldNo: Integer;
        SystemFieldId: Integer;
    begin
        FieldNos := GetMigratedTableFieldNos(Target.Number());
        foreach FieldNo in FieldNos do begin
            SourceField := Source.Field(FieldNo);
            TargetField := Target.Field(FieldNo);
            if TargetField.Value <> SourceField.Value then
                Error(ConflictErr, Target.Number(), Format(Target.RecordId), FieldNo);
        end;
        for SystemFieldId := 2000000000 to 2000000004 do begin
            SourceField := Source.Field(SystemFieldId);
            TargetField := Target.Field(SystemFieldId);
            if TargetField.Value <> SourceField.Value then
                Error(ConflictErr, Target.Number(), Format(Target.RecordId), SystemFieldId);
        end;
    end;

    internal procedure GetMigratedTableFieldNos(TargetTableId: Integer) FieldNos: List of [Integer]
    begin
        // Partner extension fields require their own migration mapping.
        case TargetTableId of
            Database::"Reference File Setup FI":
                FieldNos.AddRange(1, 8, 9, 11, 14, 15, 16, 17, 18, 19, 20, 21, 22, 23);
            Database::"Ref. Payment - Imported FI":
                begin
                    FieldNos.AddRange(1, 2, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21, 22, 23, 24, 25, 26);
                    FieldNos.AddRange(28, 29, 30, 31, 35, 36, 37, 38, 40, 41, 42);
                end;
            Database::"Ref. Payment - Exported FI":
                begin
                    FieldNos.AddRange(1, 2, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21, 22, 23, 24, 25, 26);
                    FieldNos.AddRange(27, 28, 29, 30, 31, 32, 33, 34, 35, 36, 37, 38);
                end;
            Database::"Foreign Payment Types FI":
                FieldNos.AddRange(1, 2, 3, 4);
            Database::"Ref. Payment Export Buffer FI":
                FieldNos.AddRange(1, 2, 4, 6, 7, 9, 10, 11, 12, 13, 21, 31, 36);
            else
                Error(UnmappedTableErr, TargetTableId);
        end;
    end;

    local procedure IsBusinessField(SourceField: FieldRef): Boolean
    begin
        exit((SourceField.Class = FieldClass::Normal) and
             (SourceField.Number > 0) and (SourceField.Number < 2000000000));
    end;

    local procedure RemapStoredObjects()
    begin
        RemapCodeunit(32000002, 13511);
        RemapCodeunit(13413, 13513);
        RemapCodeunit(13403, 13515);
        RemapCodeunit(32000000, 13526);
        RemapCodeunit(13410, 13535);
        RemapReport(13413, 13514);
        RemapReport(13403, 13516);
        RemapReport(32000001, 13524);
        RemapReport(32000003, 13527);
        RemapReport(32000006, 13528);
        RemapReport(32000004, 13529);
        RemapReport(32000000, 13530);
        RemapReport(32000005, 13531);
    end;

    local procedure RemapCodeunit(OldId: Integer; NewId: Integer)
    begin
        RemapIntegerField(1200, 4, OldId, NewId, 0, 0);
        RemapIntegerField(1200, 11, OldId, NewId, 0, 0);
        RemapIntegerField(472, 8, OldId, NewId, 7, 5);
    end;

    local procedure RemapReport(OldId: Integer; NewId: Integer)
    begin
        ValidateReportLayouts(OldId, NewId);
        CopyCustomReportLayouts(OldId, NewId);
        CopyLayoutSelections(OldId, NewId);
        RemapReportSelections(OldId, NewId);
        RemapIntegerField(472, 8, OldId, NewId, 7, 3);
    end;

    local procedure ValidateStoredReportLayouts()
    var
        CustomLayout: Record "Custom Report Layout";
        Selection: Record "Report Layout Selection";
        ReportSelections: Record "Report Selections";
        CustomReportSelection: Record "Custom Report Selection";
    begin
        CustomLayout.LockTable();
        Selection.LockTable();
        ReportSelections.LockTable();
        CustomReportSelection.LockTable();
        ValidateReportLayouts(13413, 13514);
        ValidateReportLayouts(13403, 13516);
        ValidateReportLayouts(32000001, 13524);
        ValidateReportLayouts(32000003, 13527);
        ValidateReportLayouts(32000006, 13528);
        ValidateReportLayouts(32000004, 13529);
        ValidateReportLayouts(32000000, 13530);
        ValidateReportLayouts(32000005, 13531);
    end;

    internal procedure ValidateReportLayouts(OldId: Integer; NewId: Integer)
    var
        CustomLayout: Record "Custom Report Layout";
        TempPlannedLayout: Record "Custom Report Layout" temporary;
        TargetLayout: Record "Custom Report Layout";
        Selection: Record "Report Layout Selection";
        TempPlannedSelection: Record "Report Layout Selection" temporary;
        TargetSelection: Record "Report Layout Selection";
        TenantLayout: Record "Tenant Report Layout";
        TenantSelection: Record "Tenant Report Layout Selection";
        TenantLayoutCfg: Record "Tenant Report Layout Cfg";
        ReportSelections: Record "Report Selections";
        TempPlannedReportSelection: Record "Report Selections" temporary;
        CustomReportSelection: Record "Custom Report Selection";
        TempPlannedCustomSelection: Record "Custom Report Selection" temporary;
    begin
        CustomLayout.SetRange("Report ID", OldId);
        CustomLayout.SetFilter("Company Name", '%1|%2', '', CompanyName());
        if CustomLayout.FindSet() then
            repeat
                ValidateClassicLayoutConsumers(CustomLayout, NewId);
                PlanCustomReportLayout(CustomLayout, NewId, TempPlannedLayout);
                if TargetLayout.Get(TempPlannedLayout.Code) then
                    ValidateMatchingCustomLayout(TempPlannedLayout, TargetLayout);
            until CustomLayout.Next() = 0;

        // System-table layouts use Media and cannot be copied with DataTransfer.
        // Check both IDs: a pre-existing replacement override must not silently win.
        TenantLayout.SetFilter("Report ID", '%1|%2', OldId, NewId);
        TenantLayout.SetFilter("Company Name", '%1|%2', '', CompanyName());
        if TenantLayout.FindFirst() then
            Error(LayoutMigrationErr, OldId, NewId, TenantLayout.TableCaption(), Format(TenantLayout.RecordId));
        TenantSelection.SetFilter("Report ID", '%1|%2', OldId, NewId);
        TenantSelection.SetFilter("Company Name", '%1|%2', '', CompanyName());
        if TenantSelection.FindFirst() then
            Error(LayoutMigrationErr, OldId, NewId, TenantSelection.TableCaption(), Format(TenantSelection.RecordId));
        TenantLayoutCfg.SetFilter("Report ID", '%1|%2', OldId, NewId);
        TenantLayoutCfg.SetFilter("Company Name", '%1|%2', '', CompanyName());
        if TenantLayoutCfg.FindFirst() then
            Error(LayoutMigrationErr, OldId, NewId, TenantLayoutCfg.TableCaption(), Format(TenantLayoutCfg.RecordId));

        ReportSelections.SetRange("Report ID", OldId);
        if ReportSelections.FindSet() then
            repeat
                PlanReportSelection(ReportSelections, NewId, TempPlannedReportSelection);
            until ReportSelections.Next() = 0;
        CustomReportSelection.SetRange("Report ID", OldId);
        if CustomReportSelection.FindSet() then
            repeat
                PlanCustomReportSelection(CustomReportSelection, NewId, TempPlannedCustomSelection);
            until CustomReportSelection.Next() = 0;

        Selection.SetRange("Report ID", OldId);
        Selection.SetFilter("Company Name", '%1|%2', '', CompanyName());
        if Selection.FindSet() then
            repeat
                PlanLayoutSelection(Selection, NewId, TempPlannedSelection);
                if TargetSelection.Get(NewId, Selection."Company Name") then
                    ValidateMatchingLayoutSelection(TempPlannedSelection, TargetSelection);
            until Selection.Next() = 0;
        // An explicit replacement override must not silently replace an implicit
        // legacy default or introduce a company override of a shared choice.
        TargetSelection.SetRange("Report ID", NewId);
        TargetSelection.SetFilter("Company Name", '%1|%2', '', CompanyName());
        if TargetSelection.FindSet() then
            repeat
                if not Selection.Get(OldId, TargetSelection."Company Name") then
                    Error(ConflictErr, Database::"Report Layout Selection", Format(TargetSelection.RecordId), TargetSelection.FieldNo(Type));
            until TargetSelection.Next() = 0;
    end;

    internal procedure PlanCustomReportLayout(Source: Record "Custom Report Layout"; NewId: Integer; var Planned: Record "Custom Report Layout" temporary)
    var
        LayoutBlob: Codeunit "Temp Blob";
        SourceRef: RecordRef;
        SourceField: FieldRef;
        FieldIndex: Integer;
        Input: InStream;
        Output: OutStream;
    begin
        // Only these two pairs have printable datasets: 32 and 31 unchanged
        // columns respectively. Mapped table fields retain their names/types;
        // CustLedgerEntryReferenceNo remains Code[20]. The other six pairs are
        // processing-only. Word binds to the old report namespace, so is not copied.
        // Validate each RDLC too: report extensions/custom fields are not implied
        // compatible by identical built-in layouts.
        if not (((Source."Report ID" = 32000001) and (NewId = 13524)) or
                ((Source."Report ID" = 32000005) and (NewId = 13531))) or
           (Source.Type <> Source.Type::RDLC) or Source."Built-In"
        then
            Error(LayoutMigrationErr, Source."Report ID", NewId, Source.TableCaption(), Format(Source.RecordId));
        SourceRef.GetTable(Source);
        for FieldIndex := 1 to SourceRef.FieldCount() do begin
            SourceField := SourceRef.FieldIndex(FieldIndex);
            if IsBusinessField(SourceField) then
                if (SourceField.Type in [FieldType::Media, FieldType::MediaSet]) or
                   ((SourceField.Type = FieldType::Blob) and
                    not (SourceField.Number in [Source.FieldNo(Layout), Source.FieldNo("Custom XML Part")]))
                then
                    Error(SelectionFieldTypeErr, SourceField.Number);
        end;
        Source.CalcFields(Layout, "Custom XML Part");
        Source.GetLayoutBlob(LayoutBlob);
        if not LayoutBlob.HasValue() then
            Error(LayoutMigrationErr, Source."Report ID", NewId, Source.TableCaption(), Format(Source.RecordId));

        Planned.Reset();
        Planned.DeleteAll();
        Planned := Source;
        Planned.Code := GetMappedLayoutCode(Source);
        Planned."Report ID" := NewId;
        Clear(Planned.SystemId);
        Clear(Planned.Layout);
        Clear(Planned."Custom XML Part");
        LayoutBlob.CreateInStream(Input);
        Planned.Layout.CreateOutStream(Output);
        CopyStream(Output, Input);
        if Source."Custom XML Part".HasValue() then begin
            Source."Custom XML Part".CreateInStream(Input);
            Planned."Custom XML Part".CreateOutStream(Output);
            CopyStream(Output, Input);
        end;
        Planned.Insert(false);
        ClearLastError();
        if not TryValidateClassicLayout(Planned) then
            Error(LayoutValidationErr, Source."Report ID", NewId, Source.Code, GetLastErrorText());
        // Temporary insertion assigns an identity. The persistent counterpart
        // must obtain its own identity without touching the original's audit.
        Clear(Planned.SystemId);
    end;

    local procedure ValidateClassicLayoutConsumers(Source: Record "Custom Report Layout"; NewId: Integer)
    var
        Selection: Record "Report Layout Selection";
        ReportSelections: Record "Report Selections";
        CustomSelection: Record "Custom Report Selection";
    begin
        Selection.SetFilter("Report ID", '<>%1', Source."Report ID");
        Selection.SetFilter("Company Name", '%1|%2', '', CompanyName());
        Selection.SetRange("Custom Report Layout Code", Source.Code);
        if Selection.FindFirst() then
            Error(LayoutMigrationErr, Source."Report ID", NewId, Selection.TableCaption(), Format(Selection.RecordId));
        ReportSelections.SetFilter("Report ID", '<>%1', Source."Report ID");
        ReportSelections.SetRange("Custom Report Layout Code", Source.Code);
        if ReportSelections.FindFirst() then
            Error(LayoutMigrationErr, Source."Report ID", NewId, ReportSelections.TableCaption(), Format(ReportSelections.RecordId));
        ReportSelections.SetRange("Custom Report Layout Code");
        ReportSelections.SetRange("Email Body Layout Code", Source.Code);
        if ReportSelections.FindFirst() then
            Error(LayoutMigrationErr, Source."Report ID", NewId, ReportSelections.TableCaption(), Format(ReportSelections.RecordId));
        CustomSelection.SetFilter("Report ID", '<>%1', Source."Report ID");
        CustomSelection.SetRange("Custom Report Layout Code", Source.Code);
        if CustomSelection.FindFirst() then
            Error(LayoutMigrationErr, Source."Report ID", NewId, CustomSelection.TableCaption(), Format(CustomSelection.RecordId));
        CustomSelection.SetRange("Custom Report Layout Code");
        CustomSelection.SetRange("Email Body Layout Code", Source.Code);
        if CustomSelection.FindFirst() then
            Error(LayoutMigrationErr, Source."Report ID", NewId, CustomSelection.TableCaption(), Format(CustomSelection.RecordId));
    end;

    [TryFunction]
    local procedure TryValidateClassicLayout(var Planned: Record "Custom Report Layout" temporary)
    begin
        // Public OnPrem API, matching this app's target. Unlike ImportLayoutBlob,
        // this neither updates bytes nor commits and never displays a confirm.
        if not Planned.ValidateLayout(false, false) then
            Error(EmptyLayoutErr);
        // Structural RDLC validation alone does not reject unknown dataset fields.
        ValidateClassicDatasetFields(Planned);
    end;

    local procedure ValidateClassicDatasetFields(var Planned: Record "Custom Report Layout" temporary)
    var
        BuiltInLayout: Record "Report Layout List";
        Blob: Codeunit "Temp Blob";
        DatasetFields: Dictionary of [Text, Boolean];
        BuiltInDocument: XmlDocument;
        CustomDocument: XmlDocument;
        Fields: XmlNodeList;
        Field: XmlNode;
        Input: InStream;
        Output: OutStream;
    begin
        BuiltInLayout.SetRange("Report ID", Planned."Report ID");
        BuiltInLayout.SetRange("Layout Format", BuiltInLayout."Layout Format"::RDLC);
        if not BuiltInLayout.FindFirst() then
            Error(MissingBuiltInRdlcLayoutErr, Planned."Report ID");
        Blob.CreateOutStream(Output);
        if not BuiltInLayout.Layout.ExportStream(Output) then
            Error(EmptyLayoutErr);
        Blob.CreateInStream(Input);
        XmlDocument.ReadFrom(Input, BuiltInDocument);
        BuiltInDocument.SelectNodes('//*[local-name()="DataField"]', Fields);
        foreach Field in Fields do
            if not DatasetFields.ContainsKey(Field.AsXmlElement().InnerText()) then
                DatasetFields.Add(Field.AsXmlElement().InnerText(), true);
        Planned.CalcFields(Layout);
        Planned.Layout.CreateInStream(Input);
        XmlDocument.ReadFrom(Input, CustomDocument);
        CustomDocument.SelectNodes('//*[local-name()="DataField"]', Fields);
        foreach Field in Fields do
            if not DatasetFields.ContainsKey(Field.AsXmlElement().InnerText()) then
                Error(UnsupportedDatasetFieldErr, Field.AsXmlElement().InnerText());
    end;

    internal procedure GetMappedLayoutCode(Source: Record "Custom Report Layout"): Code[20]
    var
        Cryptography: Codeunit "Cryptography Management";
        HashAlgorithm: Option MD5,SHA1,SHA256,SHA384,SHA512;
    begin
        // Source codes are tenant-wide unique. Never choose another code on a
        // collision: validation must reject a nonidentical existing counterpart.
        exit(CopyStr('FI' + Cryptography.GenerateHash(Source.Code, HashAlgorithm::SHA256), 1, 20));
    end;

    internal procedure ValidateMatchingCustomLayout(Planned: Record "Custom Report Layout"; Target: Record "Custom Report Layout")
    var
        PlannedRef: RecordRef;
        TargetRef: RecordRef;
        PlannedField: FieldRef;
        TargetField: FieldRef;
        FieldIndex: Integer;
    begin
        PlannedRef.GetTable(Planned);
        TargetRef.GetTable(Target);
        for FieldIndex := 1 to PlannedRef.FieldCount() do begin
            PlannedField := PlannedRef.FieldIndex(FieldIndex);
            if IsBusinessField(PlannedField) then begin
                TargetField := TargetRef.Field(PlannedField.Number);
                case PlannedField.Type of
                    FieldType::Blob:
                        ValidateMatchingLayoutBlob(PlannedRef, TargetRef, PlannedField.Number);
                    FieldType::Media, FieldType::MediaSet:
                        Error(SelectionFieldTypeErr, PlannedField.Number);
                    else
                        if TargetField.Value <> PlannedField.Value then
                            Error(ConflictErr, TargetRef.Number(), Format(TargetRef.RecordId), PlannedField.Number);
                end;
            end;
        end;
    end;

    local procedure ValidateMatchingLayoutBlob(Planned: RecordRef; Target: RecordRef; FieldId: Integer)
    var
        PlannedBlob: Codeunit "Temp Blob";
        TargetBlob: Codeunit "Temp Blob";
        Cryptography: Codeunit "Cryptography Management";
        PlannedInput: InStream;
        TargetInput: InStream;
        HashAlgorithm: Option MD5,SHA1,SHA256,SHA384,SHA512;
    begin
        PlannedBlob.FromRecordRef(Planned, FieldId);
        TargetBlob.FromRecordRef(Target, FieldId);
        if PlannedBlob.Length() <> TargetBlob.Length() then
            Error(ConflictErr, Target.Number(), Format(Target.RecordId), FieldId);
        if not PlannedBlob.HasValue() then
            exit;
        PlannedBlob.CreateInStream(PlannedInput);
        TargetBlob.CreateInStream(TargetInput);
        if Cryptography.GenerateHash(PlannedInput, HashAlgorithm::SHA256) <>
           Cryptography.GenerateHash(TargetInput, HashAlgorithm::SHA256)
        then
            Error(ConflictErr, Target.Number(), Format(Target.RecordId), FieldId);
    end;

    local procedure CopyCustomReportLayouts(OldId: Integer; NewId: Integer)
    var
        Source: Record "Custom Report Layout";
        TempPlanned: Record "Custom Report Layout" temporary;
        Target: Record "Custom Report Layout";
    begin
        Source.SetRange("Report ID", OldId);
        Source.SetFilter("Company Name", '%1|%2', '', CompanyName());
        if Source.FindSet() then
            repeat
                PlanCustomReportLayout(Source, NewId, TempPlanned);
                if Target.Get(TempPlanned.Code) then
                    ValidateMatchingCustomLayout(TempPlanned, Target)
                else begin
                    Target := TempPlanned;
                    Target.Insert(false);
                end;
            until Source.Next() = 0;
    end;

    local procedure MapLayoutReference(LayoutCode: Code[20]; OldId: Integer; NewId: Integer; ScopeCompany: Text[30]): Code[20]
    var
        Source: Record "Custom Report Layout";
    begin
        if LayoutCode = '' then
            exit('');
        if not Source.Get(LayoutCode) then
            Error(LayoutReferenceErr, LayoutCode, OldId, NewId, ScopeCompany);
        if (Source."Report ID" <> OldId) or
           ((Source."Company Name" <> '') and (Source."Company Name" <> ScopeCompany))
        then
            Error(LayoutReferenceErr, LayoutCode, OldId, NewId, ScopeCompany);
        exit(GetMappedLayoutCode(Source));
    end;

    internal procedure PlanLayoutSelection(Source: Record "Report Layout Selection"; NewId: Integer; var Planned: Record "Report Layout Selection")
    var
        SourceRef: RecordRef;
    begin
        if Source.Type <> Source.Type::"Custom Layout" then begin
            PlanBuiltInLayoutSelection(Source, NewId, Planned);
            exit;
        end;
        if Source."Custom Report Layout Code" = '' then
            Error(LayoutMigrationErr, Source."Report ID", NewId, Source.TableCaption(), Format(Source.RecordId));
        SourceRef.GetTable(Source);
        ValidateSelectionFieldTypes(SourceRef);
        Planned := Source;
        Planned."Report ID" := NewId;
        Planned."Custom Report Layout Code" := MapLayoutReference(Source."Custom Report Layout Code", Source."Report ID", NewId, Source."Company Name");
        Clear(Planned.SystemId);
    end;

    internal procedure PlanReportSelection(Source: Record "Report Selections"; NewId: Integer; var Planned: Record "Report Selections")
    begin
        if (Source."Email Body Layout Name" <> '') or (Source."Report Layout Name" <> '') or
           not IsNullGuid(Source."Email Body Layout AppID") or not IsNullGuid(Source."Report Layout AppID") or
           ((Source."Email Body Layout Code" <> '') and (Source."Email Body Layout Type" <> Source."Email Body Layout Type"::"Custom Report Layout"))
        then
            Error(LayoutMigrationErr, Source."Report ID", NewId, Source.TableCaption(), Format(Source.RecordId));
        Planned := Source;
        Planned."Report ID" := NewId;
        Planned."Custom Report Layout Code" := MapLayoutReference(Source."Custom Report Layout Code", Source."Report ID", NewId, CopyStr(CompanyName(), 1, 30));
        Planned."Email Body Layout Code" := MapLayoutReference(Source."Email Body Layout Code", Source."Report ID", NewId, CopyStr(CompanyName(), 1, 30));
    end;

    internal procedure PlanCustomReportSelection(var Source: Record "Custom Report Selection"; NewId: Integer; var Planned: Record "Custom Report Selection")
    var
        Input: InStream;
        Output: OutStream;
    begin
        if (Source."Email Body Layout Name" <> '') or (Source."Email Attachment Layout Name" <> '') or
           not IsNullGuid(Source."Email Body Layout AppID") or not IsNullGuid(Source."Email Attachment Layout AppID")
        then
            Error(LayoutMigrationErr, Source."Report ID", NewId, Source.TableCaption(), Format(Source.RecordId));
        Source.CalcFields("Selected Contacts Filter");
        Planned := Source;
        Clear(Planned."Selected Contacts Filter");
        if Source."Selected Contacts Filter".HasValue() then begin
            Source."Selected Contacts Filter".CreateInStream(Input);
            Planned."Selected Contacts Filter".CreateOutStream(Output);
            CopyStream(Output, Input);
        end;
        Planned."Report ID" := NewId;
        Planned."Custom Report Layout Code" := MapLayoutReference(Source."Custom Report Layout Code", Source."Report ID", NewId, CopyStr(CompanyName(), 1, 30));
        Planned."Email Body Layout Code" := MapLayoutReference(Source."Email Body Layout Code", Source."Report ID", NewId, CopyStr(CompanyName(), 1, 30));
    end;

    local procedure RemapReportSelections(OldId: Integer; NewId: Integer)
    var
        Source: Record "Report Selections";
        TempPlanned: Record "Report Selections" temporary;
        CustomSource: Record "Custom Report Selection";
        TempCustomPlanned: Record "Custom Report Selection" temporary;
        SourceRef: RecordRef;
    begin
        Source.SetRange("Report ID", OldId);
        if Source.FindSet() then
            repeat
                PlanReportSelection(Source, NewId, TempPlanned);
                SourceRef.GetTable(Source);
                RemapSelectionRow(SourceRef, Source.FieldNo("Report ID"), NewId, TempPlanned."Custom Report Layout Code", TempPlanned."Email Body Layout Code");
            until Source.Next() = 0;
        CustomSource.SetRange("Report ID", OldId);
        if CustomSource.FindSet() then
            repeat
                PlanCustomReportSelection(CustomSource, NewId, TempCustomPlanned);
                SourceRef.GetTable(CustomSource);
                RemapSelectionRow(SourceRef, CustomSource.FieldNo("Report ID"), NewId, TempCustomPlanned."Custom Report Layout Code", TempCustomPlanned."Email Body Layout Code");
            until CustomSource.Next() = 0;
    end;

    local procedure RemapSelectionRow(Source: RecordRef; ReportFieldId: Integer; NewId: Integer; LayoutCode: Code[20]; BodyLayoutCode: Code[20])
    var
        KeyField: FieldRef;
        Transfer: DataTransfer;
        PrimaryKey: KeyRef;
        KeyIndex: Integer;
    begin
        Transfer.SetTables(Source.Number(), Source.Number());
        Transfer.AddConstantValue(NewId, ReportFieldId);
        Transfer.AddConstantValue(LayoutCode, 7);
        Transfer.AddConstantValue(BodyLayoutCode, 21);
        PrimaryKey := Source.KeyIndex(1);
        for KeyIndex := 1 to PrimaryKey.FieldCount() do begin
            KeyField := PrimaryKey.FieldIndex(KeyIndex);
            Transfer.AddSourceFilter(KeyField.Number, '=%1', KeyField.Value);
        end;
        // Change only the three references. Contact BLOBs, email flags, scope,
        // identity and historical audit stamps remain on the existing selector.
        Transfer.UpdateAuditFields(false);
        Transfer.CopyFields();
    end;

    internal procedure PlanBuiltInLayoutSelection(Source: Record "Report Layout Selection"; NewReportId: Integer; var Planned: Record "Report Layout Selection")
    var
        SourceRef: RecordRef;
    begin
        if (Source.Type = Source.Type::"Custom Layout") or (Source."Custom Report Layout Code" <> '') then
            Error(LayoutMigrationErr, Source."Report ID", NewReportId, Source.TableCaption(), Format(Source.RecordId));
        SourceRef.GetTable(Source);
        ValidateSelectionFieldTypes(SourceRef);
        Planned := Source;
        Planned."Report ID" := NewReportId;
        // Validate the same choice against the replacement report, not its default.
        Planned.Validate(Type, Source.Type);
        Planned."Report Name" := Source."Report Name";
        Clear(Planned.SystemId);
    end;

    internal procedure ValidateMatchingLayoutSelection(Planned: Record "Report Layout Selection"; Target: Record "Report Layout Selection")
    var
        PlannedRef: RecordRef;
        TargetRef: RecordRef;
        PlannedField: FieldRef;
        TargetField: FieldRef;
        FieldIndex: Integer;
        SystemFieldId: Integer;
    begin
        PlannedRef.GetTable(Planned);
        TargetRef.GetTable(Target);
        ValidateSelectionFieldTypes(PlannedRef);
        for FieldIndex := 1 to PlannedRef.FieldCount() do begin
            PlannedField := PlannedRef.FieldIndex(FieldIndex);
            if IsBusinessField(PlannedField) then begin
                TargetField := TargetRef.Field(PlannedField.Number);
                if TargetField.Value <> PlannedField.Value then
                    Error(ConflictErr, TargetRef.Number(), Format(TargetRef.RecordId), PlannedField.Number);
            end;
        end;
        // The counterpart has a different key in the same table, so its SystemId
        // must be distinct. Its historical audit fields must still match.
        for SystemFieldId := 2000000001 to 2000000004 do begin
            PlannedField := PlannedRef.Field(SystemFieldId);
            TargetField := TargetRef.Field(SystemFieldId);
            if TargetField.Value <> PlannedField.Value then
                Error(ConflictErr, TargetRef.Number(), Format(TargetRef.RecordId), SystemFieldId);
        end;
    end;

    local procedure ValidateSelectionFieldTypes(Selection: RecordRef)
    var
        SelectionField: FieldRef;
        FieldIndex: Integer;
    begin
        for FieldIndex := 1 to Selection.FieldCount() do begin
            SelectionField := Selection.FieldIndex(FieldIndex);
            if IsBusinessField(SelectionField) then
                if SelectionField.Type in [FieldType::Blob, FieldType::Media, FieldType::MediaSet] then
                    Error(SelectionFieldTypeErr, SelectionField.Number);
        end;
    end;

    local procedure CopyLayoutSelections(OldId: Integer; NewId: Integer)
    var
        Selection: Record "Report Layout Selection";
        PlannedSelection: Record "Report Layout Selection";
        TargetSelection: Record "Report Layout Selection";
        SelectionRef: RecordRef;
        SelectionField: FieldRef;
        Transfer: DataTransfer;
        FieldIndex: Integer;
        SystemFieldId: Integer;
    begin
        Selection.LockTable();
        Selection.SetRange("Report ID", OldId);
        Selection.SetFilter("Company Name", '%1|%2', '', CompanyName());
        if Selection.FindSet() then
            repeat
                PlanLayoutSelection(Selection, NewId, PlannedSelection);
                if TargetSelection.Get(NewId, Selection."Company Name") then
                    ValidateMatchingLayoutSelection(PlannedSelection, TargetSelection)
                else begin
                    Clear(Transfer);
                    Transfer.SetTables(Database::"Report Layout Selection", Database::"Report Layout Selection");
                    SelectionRef.GetTable(Selection);
                    for FieldIndex := 1 to SelectionRef.FieldCount() do begin
                        SelectionField := SelectionRef.FieldIndex(FieldIndex);
                        if IsBusinessField(SelectionField) and
                           not (SelectionField.Number in [Selection.FieldNo("Report ID"), Selection.FieldNo("Custom Report Layout Code")])
                        then
                            Transfer.AddFieldValue(SelectionField.Number, SelectionField.Number);
                    end;
                    Transfer.AddConstantValue(NewId, Selection.FieldNo("Report ID"));
                    Transfer.AddConstantValue(PlannedSelection."Custom Report Layout Code", Selection.FieldNo("Custom Report Layout Code"));
                    Transfer.AddConstantValue(CreateGuid(), 2000000000);
                    for SystemFieldId := 2000000001 to 2000000004 do
                        Transfer.AddFieldValue(SystemFieldId, SystemFieldId);
                    Transfer.AddSourceFilter(Selection.FieldNo("Report ID"), '=%1', OldId);
                    Transfer.AddSourceFilter(Selection.FieldNo("Company Name"), '=%1', Selection."Company Name");
                    Transfer.CopyRows();
                end;
            until Selection.Next() = 0;
    end;

    local procedure RemapIntegerField(TableId: Integer; FieldId: Integer; OldId: Integer; NewId: Integer; TypeFieldId: Integer; TypeValue: Integer)
    var
        Transfer: DataTransfer;
    begin
        Transfer.SetTables(TableId, TableId);
        Transfer.AddSourceFilter(FieldId, '=%1', OldId);
        if TypeFieldId <> 0 then
            Transfer.AddSourceFilter(TypeFieldId, '=%1', TypeValue);
        Transfer.AddConstantValue(NewId, FieldId);
        Transfer.UpdateAuditFields(false);
        Transfer.CopyFields();
    end;

    var
        LifecycleRequiredErr: Label 'Finnish banking historical data can only be copied during an actual app install or upgrade. Prepare and perform the controlled tenant-exclusive upgrade.';
        CloudUpgradeRequiredErr: Label 'Finnish banking cloud migration can only finish in the native data upgrade after replication has completed for the selected company.';
        CloudSourceUnknownErr: Label 'Cannot verify the Finnish banking cloud migration source. Use the supported Business Central cloud migration engine and complete replication before the native data upgrade.';
        SourceCutoverRequiredErr: Label 'Complete Finnish banking cutover on the Business Central version 30 or later source before cloud migration. A missing, skipped, unchanged target or restored target migration tag is not source completion evidence.';
        SkippedMigrationErr: Label 'The Finnish banking migration tag is marked skipped. Recover and verify the actual lifecycle migration explicitly; a skipped tag is not proof of completed migration.';
        MissingSchemaErr: Label 'Cannot migrate Finnish banking: retained field %2 on table %1 is missing. Restore the retained schema and verify migration before CLEANSCHEMA33.', Comment = '%1 = table ID, %2 = field ID';
        MissingTableErr: Label 'Cannot migrate Finnish banking: retained table %1 is missing. Restore the retained schema and verify migration before CLEANSCHEMA33.', Comment = '%1 = table ID';
        UnmappedTableErr: Label 'Cannot migrate Finnish banking: replacement table %1 has no field mapping.', Comment = '%1 = table ID';
        ConflictErr: Label 'Cannot migrate Finnish banking: table %1, record %2, field %3 conflicts with existing replacement data. Resolve the conflicting record before retrying.', Comment = '%1 = table ID, %2 = record ID, %3 = field ID';
        LayoutMigrationErr: Label 'Cannot migrate Finnish banking report %1 to %2: %3, record %4 requires an approved audit-preserving layout-content and selection mapping that this release does not provide for unsupported customizations. Automatic migration supports only non-built-in classic RDLC layouts for reports 32000001 and 32000005 that validate against their replacement datasets. Word, built-in classic, processing-only and tenant/named layout customizations are unsupported. This release cannot complete cutover with unsupported layout originals or selections. Originals, content and selections are preserved. Export this layout and its shared/company/user print and email selections for compatibility assessment; export/adapt/import/reselect alone does not unblock this release. Defer cutover until a supported migration is available.', Comment = '%1 = legacy report ID, %2 = replacement report ID, %3 = layout table name, %4 = layout record ID';
        LayoutValidationErr: Label 'Cannot migrate Finnish banking report %1 to %2, classic layout %3: %4. Original content and selections are unchanged. This release cannot complete cutover with this incompatible layout original. Export the layout and its selections for compatibility assessment; export/adapt/import/reselect alone does not unblock this release. The original is preserved. Defer cutover until a supported migration is available.', Comment = '%1 = legacy report ID, %2 = replacement report ID, %3 = layout code, %4 = public layout validation error';
        LayoutReferenceErr: Label 'Cannot migrate Finnish banking layout %1 from report %2 to %3 for company scope "%4": the original layout is missing, belongs to another report or is outside this scope. Originals are preserved. Correct the print/email reference to a compatible existing original layout before retrying the controlled upgrade. Unsupported Word/named/tenant originals remain cutover blockers in this release.', Comment = '%1 = layout code, %2 = legacy report ID, %3 = replacement report ID, %4 = company scope (blank means shared)';
        EmptyLayoutErr: Label 'The public report layout validator did not accept the layout content.';
        MissingBuiltInRdlcLayoutErr: Label 'The built-in RDLC layout for replacement report %1 is unavailable. Restore the replacement report layout before retrying the controlled upgrade.', Comment = '%1 = replacement report ID';
        UnsupportedDatasetFieldErr: Label 'The custom RDLC references dataset field %1, which is not part of the proven replacement layout contract.', Comment = '%1 = dataset field name';
        SelectionFieldTypeErr: Label 'Cannot copy Finnish banking report layout selections: field %1 contains unsupported BLOB or Media data. This release cannot complete cutover with this unsupported layout field. Originals are preserved; export/adapt/import/reselect alone does not unblock this release. Defer cutover until a supported migration is available.', Comment = '%1 = field ID';
}
