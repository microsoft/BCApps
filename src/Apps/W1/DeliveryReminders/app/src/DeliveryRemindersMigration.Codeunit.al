// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Purchases.DeliveryReminders;

using Microsoft.Foundation.AuditCodes;
using Microsoft.Foundation.ExtendedText;
using Microsoft.Foundation.Reporting;
using Microsoft.Purchases.Setup;
using Microsoft.Purchases.Vendor;
using Microsoft.Utilities;
using System.Environment;
using System.Environment.Configuration;
using System.Reflection;
using System.Upgrade;

codeunit 11821 "Delivery Reminders Migration"
{
    Access = Internal;
    InherentEntitlements = X;
    InherentPermissions = X;
    Permissions = tabledata "Purch. Deliv. Rem. Header" = ri,
                  tabledata "Purch. Deliv. Rem. Line" = ri,
                  tabledata "Iss. Purch. Deliv. Rem. Header" = ri,
                  tabledata "Iss. Purch. Deliv. Rem. Line" = ri,
                  tabledata "Purch. Del. Rem. Ledger Entry" = ri,
                  tabledata "Purch. Del. Rem. Comment Line" = ri,
                  tabledata "Purch. Deliv. Rem. Term" = ri,
                  tabledata "Purch. Deliv. Rem. Level" = ri,
                  tabledata "Purch. Deliv. Rem. Text" = ri,
                  tabledata Vendor = rm,
                  tabledata "Vendor Templ." = rm,
                  tabledata "Purchases & Payables Setup" = rm,
                  tabledata "Source Code Setup" = rim,
                  tabledata "Source Code" = ri,
                  tabledata "Extended Text Header" = rm,
                  tabledata "Report Selections" = rim,
                  tabledata "Custom Report Selection" = rim,
                  tabledata "Custom Report Layout" = ri,
                  tabledata "Report Layout Selection" = ri,
                  tabledata "Tenant Report Layout" = ri,
                  tabledata "Tenant Report Layout Selection" = ri,
                  tabledata "Record Link" = ri,
                  tabledata Company = r;

#if not CLEANSCHEMA33
    var
        BaseAppIdTok: Label '437dbf0e-84ff-417a-965d-ed2bb9650972', Locked = true;
        RecordLinkIdTok: Label 'afb77181-fe15-4f8d-b142-%1', Locked = true, Comment = '%1 = Original record link ID, left-padded with zeros to 12 digits.';
        RecordLinkConflictErr: Label 'A migrated delivery reminder link conflicts with another record link. Contact your administrator.';
        LegacyRecordLinkReadOnlyErr: Label 'This delivery reminder has moved to the Delivery Reminders app. Open the document in that app to change its links or notes.';
        ShowMigratedRecordLbl: Label 'Show migrated record';
#endif

    internal procedure InitializeCompany()
    var
#if not CLEAN30
        FeatureKey: Record "Feature Key";
        FeatureDataUpdateStatus: Record "Feature Data Update Status";
#endif
        Management: Codeunit "Delivery Reminders Mgt.";
#if not CLEAN30
        FeatureManagementFacade: Codeunit "Feature Management Facade";
#endif
    begin
        AcquireCompanyFence();
        if not Management.IsActivationAllowed() then begin
            Management.RefreshApplicationAreas();
            exit;
        end;
#if not CLEAN30
        if Management.IsDACH() then begin
            if not Management.GetFeatureKey(FeatureKey) then
                FeatureKey.Get(Management.GetFeatureKeyId());
            FeatureManagementFacade.GetFeatureDataUpdateStatus(FeatureKey, FeatureDataUpdateStatus);
            FeatureManagementFacade.UpdateData(FeatureDataUpdateStatus);
            exit;
        end;
#endif
        Migrate();
    end;

    internal procedure IsComplete(): Boolean
    var
        UpgradeTag: Codeunit "Upgrade Tag";
        Tags: Codeunit "Delivery Reminders Upgrade Tag";
    begin
        exit(UpgradeTag.HasUpgradeTag(Tags.GetMigrationTag()));
    end;

    [CommitBehavior(CommitBehavior::Error)]
    internal procedure Migrate()
    var
        Management: Codeunit "Delivery Reminders Mgt.";
        UpgradeTag: Codeunit "Upgrade Tag";
        Tags: Codeunit "Delivery Reminders Upgrade Tag";
    begin
        AcquireCompanyFence();
        if IsComplete() then begin
            if Management.IsEnabled() then
                Management.RefreshApplicationAreas();
            exit;
        end;
#if not CLEANSCHEMA33
        CopyLegacyTables();
        CopyLegacySetup();
        CopyReportConfiguration();
        CopyRecordLinks();
#endif
        Management.InitializeDefaults();
        UpgradeTag.SetUpgradeTag(Tags.GetMigrationTag());
        if Management.IsEnabled() then
            Management.RefreshApplicationAreas();
    end;

    local procedure AcquireCompanyFence()
    var
        Company: Record Company;
    begin
        // The legacy writer takes this same lock before checking replacement readiness.
        Company.LockTable();
        Company.Get(CompanyName());
    end;

#if not CLEANSCHEMA33
    local procedure CopyRecordLinks()
    var
        Source: Record "Record Link";
        Destination: Record "Record Link";
        DestinationRecordId: RecordId;
        DestinationSystemId: Guid;
        SourceLinkId: Text;
    begin
        Source.LockTable();
        Source.SetFilter(Company, '%1|%2', '', CompanyName());
        if Source.FindSet() then
            repeat
                if TryMapLegacyRecordId(Source."Record ID", DestinationRecordId) then begin
                    SourceLinkId := Format(Source."Link ID", 0, 9);
                    Evaluate(DestinationSystemId,
                        StrSubstNo(RecordLinkIdTok, PadStr('', 12 - StrLen(SourceLinkId), '0') + SourceLinkId));
                    if Destination.GetBySystemId(DestinationSystemId) then begin
                        if (Format(Destination."Record ID") <> Format(DestinationRecordId)) or
                           (Destination.Company <> Source.Company)
                        then
                            Error(RecordLinkConflictErr);
                    end else begin
                        Source.CalcFields(Note);
                        Destination := Source;
                        Destination."Link ID" := 0;
                        Destination."Record ID" := DestinationRecordId;
                        Destination.SystemId := DestinationSystemId;
                        Destination.Insert(false, true);
                    end;
                end;
            until Source.Next() = 0;
    end;

    local procedure TryMapLegacyRecordId(SourceRecordId: RecordId; var DestinationRecordId: RecordId): Boolean
    var
        TableMetadata: Record "Table Metadata";
        Source: RecordRef;
        Destination: RecordRef;
        SourceField: FieldRef;
        DestinationField: FieldRef;
        PrimaryKey: KeyRef;
        FieldIndex: Integer;
        Found: Boolean;
    begin
        if (SourceRecordId.TableNo() < 5005270) or (SourceRecordId.TableNo() > 5005278) then
            exit(false);
        if not TableMetadata.Get(SourceRecordId.TableNo()) then
            exit(false);
        Source.Open(SourceRecordId.TableNo());
        if not Source.Get(SourceRecordId) then begin
            Source.Close();
            exit(false);
        end;
        Destination.Open(SourceRecordId.TableNo() - 5005270 + Database::"Purch. Deliv. Rem. Header");
        PrimaryKey := Source.KeyIndex(1);
        for FieldIndex := 1 to PrimaryKey.FieldCount do begin
            SourceField := PrimaryKey.FieldIndex(FieldIndex);
            DestinationField := Destination.Field(SourceField.Number);
            DestinationField.Value := SourceField.Value;
        end;
        if ExistsByPrimaryKey(Destination) then
            if Destination.FindFirst() then begin
                DestinationRecordId := Destination.RecordId();
                Found := true;
            end;
        Source.Close();
        Destination.Close();
        exit(Found);
    end;

    local procedure CheckLegacyRecordLinkWrite(RecordLink: Record "Record Link")
    var
        LinkedRecordId: RecordId;
    begin
        if RecordLink.IsTemporary() then
            exit;
        if not (RecordLink.Company in ['', CompanyName()]) then
            exit;
        LinkedRecordId := RecordLink."Record ID";
        if (LinkedRecordId.TableNo() < 5005270) or (LinkedRecordId.TableNo() > 5005278) then
            exit;
        AcquireCompanyFence();
        if IsComplete() then
            Error(GetLegacyRecordLinkErrorInfo(LinkedRecordId));
    end;

    internal procedure GetLegacyRecordLinkErrorInfo(LinkedRecordId: RecordId) LegacyRecordLinkErrorInfo: ErrorInfo
    var
        DeliveryReminderHeader: Record "Purch. Deliv. Rem. Header";
        IssuedDeliveryReminderHeader: Record "Iss. Purch. Deliv. Rem. Header";
        PageManagement: Codeunit "Page Management";
        DestinationRecordId: RecordId;
        Destination: RecordRef;
        DocumentNoField: FieldRef;
    begin
        LegacyRecordLinkErrorInfo.Message := LegacyRecordLinkReadOnlyErr;
        LegacyRecordLinkErrorInfo.DataClassification := DataClassification::CustomerContent;
        if not TryMapLegacyRecordId(LinkedRecordId, DestinationRecordId) then
            exit(LegacyRecordLinkErrorInfo);

        Destination.Open(DestinationRecordId.TableNo());
        if not Destination.Get(DestinationRecordId) then begin
            Destination.Close();
            exit(LegacyRecordLinkErrorInfo);
        end;
        case Destination.Number of
            Database::"Purch. Deliv. Rem. Line":
                begin
                    DocumentNoField := Destination.Field(1);
                    if DeliveryReminderHeader.Get(DocumentNoField.Value) then begin
                        Destination.Close();
                        Destination.GetTable(DeliveryReminderHeader);
                    end;
                end;
            Database::"Iss. Purch. Deliv. Rem. Line":
                begin
                    DocumentNoField := Destination.Field(1);
                    if IssuedDeliveryReminderHeader.Get(DocumentNoField.Value) then begin
                        Destination.Close();
                        Destination.GetTable(IssuedDeliveryReminderHeader);
                    end;
                end;
        end;
        LegacyRecordLinkErrorInfo.PageNo := PageManagement.GetPageID(Destination);
        if LegacyRecordLinkErrorInfo.PageNo <> 0 then begin
            LegacyRecordLinkErrorInfo.RecordId := Destination.RecordId();
            LegacyRecordLinkErrorInfo.AddNavigationAction(ShowMigratedRecordLbl);
        end;
        Destination.Close();
    end;

    [EventSubscriber(ObjectType::Table, Database::"Record Link", 'OnBeforeInsertEvent', '', false, false)]
    local procedure FenceLegacyRecordLinkInsert(var Rec: Record "Record Link"; RunTrigger: Boolean)
    begin
        CheckLegacyRecordLinkWrite(Rec);
    end;

    [EventSubscriber(ObjectType::Table, Database::"Record Link", 'OnBeforeModifyEvent', '', false, false)]
    local procedure FenceLegacyRecordLinkModify(var Rec: Record "Record Link"; var xRec: Record "Record Link"; RunTrigger: Boolean)
    begin
        CheckLegacyRecordLinkWrite(Rec);
        CheckLegacyRecordLinkWrite(xRec);
    end;

    [EventSubscriber(ObjectType::Table, Database::"Record Link", 'OnBeforeDeleteEvent', '', false, false)]
    local procedure FenceLegacyRecordLinkDelete(var Rec: Record "Record Link"; RunTrigger: Boolean)
    begin
        CheckLegacyRecordLinkWrite(Rec);
    end;

    local procedure CopyLegacyTables()
    var
        SourceTableId: Integer;
    begin
        for SourceTableId := 5005270 to 5005278 do
            CopyTable(SourceTableId, SourceTableId - 5005270 + Database::"Purch. Deliv. Rem. Header");
    end;

    local procedure CopyTable(SourceTableId: Integer; DestinationTableId: Integer)
    var
        TableMetadata: Record "Table Metadata";
        Source: RecordRef;
        Destination: RecordRef;
        SystemIdField: FieldRef;
    begin
        if not TableMetadata.Get(SourceTableId) then
            exit;
        Source.Open(SourceTableId);
        Source.LockTable();
        Destination.Open(DestinationTableId);
        if Source.FindSet() then
            repeat
                Destination.Reset();
                Destination.Init();
                CopyNormalFields(Source, Destination);
                if not ExistsByPrimaryKey(Destination) then begin
                    Destination.Reset();
                    SystemIdField := Destination.Field(Destination.SystemIdNo);
                    SystemIdField.Value := Source.Field(Source.SystemIdNo).Value;
                    Destination.Insert(false, true);
                end;
            until Source.Next() = 0;
        Source.Close();
        Destination.Close();
    end;

    internal procedure CopyNormalFields(var Source: RecordRef; var Destination: RecordRef)
    var
        SourceField: FieldRef;
        DestinationField: FieldRef;
        FieldIndex: Integer;
    begin
        for FieldIndex := 1 to Source.FieldCount do begin
            SourceField := Source.FieldIndex(FieldIndex);
            if (SourceField.Number < 2000000000) and
               (SourceField.Class = SourceField.Class::Normal) and Destination.FieldExist(SourceField.Number)
            then begin
                DestinationField := Destination.Field(SourceField.Number);
                if (DestinationField.Class = DestinationField.Class::Normal) and (DestinationField.Type = SourceField.Type) then begin
                    if SourceField.Type = SourceField.Type::Blob then
                        SourceField.CalcField();
                    DestinationField.Value := SourceField.Value;
                end;
            end;
        end;
    end;

    local procedure ExistsByPrimaryKey(var Destination: RecordRef): Boolean
    var
        KeyField: FieldRef;
        PrimaryKey: KeyRef;
        FieldIndex: Integer;
    begin
        PrimaryKey := Destination.KeyIndex(1);
        for FieldIndex := 1 to PrimaryKey.FieldCount do begin
            KeyField := PrimaryKey.FieldIndex(FieldIndex);
            KeyField.SetRange(KeyField.Value);
        end;
        exit(not Destination.IsEmpty());
    end;

    local procedure CopyLegacySetup()
    begin
        CopyExtensionField(Database::Vendor, 5005270, 11800);
        CopyExtensionField(Database::"Vendor Templ.", 5005270, 11800);
        CopyExtensionField(Database::"Purchases & Payables Setup", 5005270, 11800);
        CopyExtensionField(Database::"Purchases & Payables Setup", 5005271, 11801);
        CopyExtensionField(Database::"Purchases & Payables Setup", 5005272, 11802);
        CopyExtensionField(Database::"Source Code Setup", 5005270, 11800);
        CopyExtensionField(Database::"Extended Text Header", 5005270, 11800);
    end;

    local procedure CopyExtensionField(TableId: Integer; SourceFieldId: Integer; DestinationFieldId: Integer)
    var
        Source: RecordRef;
        Defaults: RecordRef;
        SourceField: FieldRef;
        DestinationField: FieldRef;
        DefaultField: FieldRef;
    begin
        Source.Open(TableId);
        if not Source.FieldExist(SourceFieldId) then begin
            Source.Close();
            exit;
        end;
        Defaults.Open(TableId);
        Defaults.Init();
        DefaultField := Defaults.Field(DestinationFieldId);
        if Source.FindSet(true) then
            repeat
                SourceField := Source.Field(SourceFieldId);
                DestinationField := Source.Field(DestinationFieldId);
                if DestinationField.Value = DefaultField.Value then begin
                    DestinationField.Value := SourceField.Value;
                    Source.Modify();
                end;
            until Source.Next() = 0;
        Defaults.Close();
        Source.Close();
    end;

    local procedure CopyReportConfiguration()
    begin
        CopyReportLayouts(5005272, 11800);
        CopyReportLayouts(5005273, 11801);
        CopyReportSelections(5005272, 11800);
        CopyReportSelections(5005273, 11801);
        CopyCustomReportSelections(5005272, 11800);
        CopyCustomReportSelections(5005273, 11801);
    end;

    local procedure MapReportId(ReportId: Integer): Integer
    begin
        case ReportId of
            5005272:
                exit(11800);
            5005273:
                exit(11801);
        end;
        exit(ReportId);
    end;

    local procedure CopyReportSelections(OldUsage: Integer; NewUsage: Integer)
    var
        Source: Record "Report Selections";
        Destination: Record "Report Selections";
    begin
        Source.LockTable();
        Source.SetRange(Usage, Enum::"Report Selection Usage".FromInteger(OldUsage));
        if Source.FindSet() then
            repeat
                if not Destination.Get(Enum::"Report Selection Usage".FromInteger(NewUsage), Source.Sequence) then begin
                    Destination := Source;
                    Destination.Usage := Enum::"Report Selection Usage".FromInteger(NewUsage);
                    Destination."Report ID" := MapReportId(Source."Report ID");
                    Destination."Custom Report Layout Code" := MapCustomLayoutCode(Source."Custom Report Layout Code");
                    Destination."Email Body Layout Code" := MapCustomLayoutCode(Source."Email Body Layout Code");
                    RemapLayoutAppId(Source."Report ID", Destination."Email Body Layout AppID");
                    RemapLayoutAppId(Source."Report ID", Destination."Report Layout AppID");
                    Clear(Destination.SystemId);
                    Destination.Insert();
                end;
            until Source.Next() = 0;
    end;

    local procedure CopyCustomReportSelections(OldUsage: Integer; NewUsage: Integer)
    var
        Source: Record "Custom Report Selection";
        Destination: Record "Custom Report Selection";
    begin
        Source.LockTable();
        Source.SetRange(Usage, Enum::"Report Selection Usage".FromInteger(OldUsage));
        if Source.FindSet() then
            repeat
                if not Destination.Get(Source."Source Type", Source."Source No.", Enum::"Report Selection Usage".FromInteger(NewUsage), Source.Sequence) then begin
                    Source.CalcFields("Selected Contacts Filter");
                    Destination := Source;
                    Destination.Usage := Enum::"Report Selection Usage".FromInteger(NewUsage);
                    Destination."Report ID" := MapReportId(Source."Report ID");
                    Destination."Custom Report Layout Code" := MapCustomLayoutCode(Source."Custom Report Layout Code");
                    Destination."Email Body Layout Code" := MapCustomLayoutCode(Source."Email Body Layout Code");
                    RemapLayoutAppId(Source."Report ID", Destination."Email Body Layout AppID");
                    RemapLayoutAppId(Source."Report ID", Destination."Email Attachment Layout AppID");
                    Clear(Destination.SystemId);
                    Destination.Insert();
                end;
            until Source.Next() = 0;
    end;

    local procedure CopyReportLayouts(OldReportId: Integer; NewReportId: Integer)
    var
        SourceCustom: Record "Custom Report Layout";
        DestinationCustom: Record "Custom Report Layout";
        SourceSelection: Record "Report Layout Selection";
        DestinationSelection: Record "Report Layout Selection";
        SourceTenant: Record "Tenant Report Layout";
        DestinationTenant: Record "Tenant Report Layout";
        SourceTenantSelection: Record "Tenant Report Layout Selection";
        DestinationTenantSelection: Record "Tenant Report Layout Selection";
        LayoutCode: Code[20];
        LayoutAppId: Guid;
    begin
        SourceCustom.LockTable();
        SourceCustom.SetRange("Report ID", OldReportId);
        if SourceCustom.FindSet() then
            repeat
                LayoutCode := GetNewLayoutCode(SourceCustom);
                if DestinationCustom.Get(LayoutCode) then
                    DestinationCustom.TestField("Report ID", NewReportId)
                else begin
                    SourceCustom.CalcFields(Layout, "Custom XML Part");
                    DestinationCustom := SourceCustom;
                    DestinationCustom.Code := LayoutCode;
                    DestinationCustom."Report ID" := NewReportId;
                    RemapLayoutAppId(OldReportId, DestinationCustom."App ID");
                    Clear(DestinationCustom.SystemId);
                    DestinationCustom.Insert();
                end;
            until SourceCustom.Next() = 0;
        SourceTenant.LockTable();
        SourceTenant.SetRange("Report ID", OldReportId);
        if SourceTenant.FindSet() then
            repeat
                LayoutAppId := SourceTenant."App ID";
                RemapLayoutAppId(OldReportId, LayoutAppId);
                if not DestinationTenant.Get(NewReportId, SourceTenant.Name, LayoutAppId) then begin
                    DestinationTenant := SourceTenant;
                    DestinationTenant."Report ID" := NewReportId;
                    DestinationTenant."App ID" := LayoutAppId;
                    Clear(DestinationTenant.SystemId);
                    DestinationTenant.Insert();
                end;
            until SourceTenant.Next() = 0;
        SourceSelection.LockTable();
        SourceSelection.SetRange("Report ID", OldReportId);
        SourceSelection.SetFilter("Company Name", '%1|%2', '', CompanyName());
        if SourceSelection.FindSet() then
            repeat
                if not DestinationSelection.Get(NewReportId, SourceSelection."Company Name") then begin
                    DestinationSelection := SourceSelection;
                    DestinationSelection."Report ID" := NewReportId;
                    DestinationSelection."Custom Report Layout Code" := MapCustomLayoutCode(SourceSelection."Custom Report Layout Code");
                    Clear(DestinationSelection.SystemId);
                    DestinationSelection.Insert();
                end;
            until SourceSelection.Next() = 0;
        SourceTenantSelection.LockTable();
        SourceTenantSelection.SetRange("Report ID", OldReportId);
        SourceTenantSelection.SetFilter("Company Name", '%1|%2', '', CompanyName());
        if SourceTenantSelection.FindSet() then
            repeat
                if not DestinationTenantSelection.Get(NewReportId, SourceTenantSelection."Company Name", SourceTenantSelection."User ID") then begin
                    DestinationTenantSelection := SourceTenantSelection;
                    DestinationTenantSelection."Report ID" := NewReportId;
                    RemapLayoutAppId(OldReportId, DestinationTenantSelection."App ID");
                    Clear(DestinationTenantSelection.SystemId);
                    DestinationTenantSelection.Insert();
                end;
            until SourceTenantSelection.Next() = 0;
    end;

    local procedure MapCustomLayoutCode(LayoutCode: Code[20]): Code[20]
    var
        CustomReportLayout: Record "Custom Report Layout";
    begin
        if CustomReportLayout.Get(LayoutCode) then
            if MapReportId(CustomReportLayout."Report ID") <> CustomReportLayout."Report ID" then
                exit(GetNewLayoutCode(CustomReportLayout));
        exit(LayoutCode);
    end;

    local procedure GetNewLayoutCode(CustomReportLayout: Record "Custom Report Layout"): Code[20]
    begin
        exit(CopyStr('DR' + DelChr(Format(CustomReportLayout.SystemId), '=', '{}-'), 1, 20));
    end;

    local procedure RemapLayoutAppId(OldReportId: Integer; var AppId: Guid)
    var
        CurrentModuleInfo: ModuleInfo;
        BaseAppId: Guid;
    begin
        if MapReportId(OldReportId) = OldReportId then
            exit;
        Evaluate(BaseAppId, BaseAppIdTok);
        if AppId <> BaseAppId then
            exit;
        NavApp.GetCurrentModuleInfo(CurrentModuleInfo);
        AppId := CurrentModuleInfo.Id();
    end;
#endif
}
