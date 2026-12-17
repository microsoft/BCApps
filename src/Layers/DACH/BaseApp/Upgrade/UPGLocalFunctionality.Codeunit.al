#pragma warning disable AA0247
codeunit 104100 "Upg Local Functionality"
{
    Subtype = Upgrade;

    var
        UpgradeContextErr: Label 'The Service Declaration report type migration can only run during the Base Application upgrade.';
        TemporaryRecordsRequiredErr: Label 'Only temporary records can be used to test the Service Declaration report type migration.';
        ReportTypeCollisionErr: Label 'Cannot migrate VAT report configuration %1 because report type 5010 already has that version. Resolve the duplicate configurations before upgrading.', Comment = '%1 = VAT report version';
        ServiceDeclarationAppRequiredErr: Label 'Legacy Service Declaration configurations exist. Install the Microsoft Service Declaration app, or resolve these configurations before upgrading.';
        LegacyReportTypeRemainingErr: Label 'The Service Declaration report type upgrade is incomplete. Legacy report type 3 remains in VAT Reports Configuration.';

    trigger OnRun()
    begin
    end;

    trigger OnUpgradePerCompany()
    var
        HybridDeployment: Codeunit "Hybrid Deployment";
    begin
        if not HybridDeployment.VerifyCanStartUpgrade(CompanyName()) then
            exit;

        UpdateVendorRegistrationNo();
        UpgradeServiceDeclarationReportType();
    end;

    procedure UpgradeServiceDeclarationReportType()
    var
        VATReportsConfiguration: Record "VAT Reports Configuration";
        RecordLink: Record "Record Link";
        UpgradeTag: Codeunit "Upgrade Tag";
        UpgradeTagDefCountry: Codeunit "Upgrade Tag Def - Country";
        ConfigurationRef: RecordRef;
        ReportTypeField: FieldRef;
        ServiceDeclarationModule: ModuleInfo;
        ServiceDeclarationAppId: Guid;
        LegacyReportTypeRemainingErrorInfo: ErrorInfo;
    begin
        ConfigurationRef.GetTable(VATReportsConfiguration);
        ReportTypeField := ConfigurationRef.Field(VATReportsConfiguration.FieldNo("VAT Report Type"));
        if not ReportTypeField.IsEnum() then
            exit;
        CheckUpgradeExecutionContext();
        if UpgradeTag.HasUpgradeTag(UpgradeTagDefCountry.GetServiceDeclarationReportTypeTag()) then
            exit;

        // Fail this schema cutover rather than leave unsupported legacy keys after a warning.
        // Resolve missing prerequisites or conflicting configurations, then retry the upgrade.
        VATReportsConfiguration.LockTable();
        VATReportsConfiguration.SetRange("VAT Report Type", 3);
        if not VATReportsConfiguration.IsEmpty() then begin
            ServiceDeclarationAppId := 'e2ae191d-8829-44c3-a373-3749a2742d4d';
            if not NavApp.GetModuleInfo(ServiceDeclarationAppId, ServiceDeclarationModule) then
                Error(ServiceDeclarationAppRequiredErr);
        end;

        MigrateServiceDeclarationConfigurations(VATReportsConfiguration, RecordLink);
        VATReportsConfiguration.SetRange("VAT Report Type", 3);
        if not VATReportsConfiguration.IsEmpty() then begin
            LegacyReportTypeRemainingErrorInfo.DataClassification := DataClassification::SystemMetadata;
            LegacyReportTypeRemainingErrorInfo.ErrorType := ErrorType::Internal;
            LegacyReportTypeRemainingErrorInfo.Verbosity := Verbosity::Error;
            LegacyReportTypeRemainingErrorInfo.Message := LegacyReportTypeRemainingErr;
            Error(LegacyReportTypeRemainingErrorInfo);
        end;
        UpgradeTag.SetUpgradeTag(UpgradeTagDefCountry.GetServiceDeclarationReportTypeTag());
    end;

    local procedure CheckUpgradeExecutionContext()
    var
        UpgradeContextErrorInfo: ErrorInfo;
    begin
        if GetCurrentModuleExecutionContext() = ExecutionContext::Upgrade then
            exit;

        UpgradeContextErrorInfo.DataClassification := DataClassification::SystemMetadata;
        UpgradeContextErrorInfo.ErrorType := ErrorType::Internal;
        UpgradeContextErrorInfo.Verbosity := Verbosity::Error;
        UpgradeContextErrorInfo.Message := UpgradeContextErr;
        Error(UpgradeContextErrorInfo);
    end;

    internal procedure MigrateTemporaryServiceDeclarationConfigurations(
        var TempVATReportsConfiguration: Record "VAT Reports Configuration"; var TempRecordLink: Record "Record Link")
    var
        TemporaryRecordsRequiredErrorInfo: ErrorInfo;
    begin
        if not (TempVATReportsConfiguration.IsTemporary() and TempRecordLink.IsTemporary()) then begin
            TemporaryRecordsRequiredErrorInfo.DataClassification := DataClassification::SystemMetadata;
            TemporaryRecordsRequiredErrorInfo.ErrorType := ErrorType::Internal;
            TemporaryRecordsRequiredErrorInfo.Verbosity := Verbosity::Error;
            TemporaryRecordsRequiredErrorInfo.Message := TemporaryRecordsRequiredErr;
            Error(TemporaryRecordsRequiredErrorInfo);
        end;

        MigrateServiceDeclarationConfigurations(TempVATReportsConfiguration, TempRecordLink);
    end;

    local procedure MigrateServiceDeclarationConfigurations(
        var VATReportsConfiguration: Record "VAT Reports Configuration"; var RecordLink: Record "Record Link")
    var
        OldRecordId: RecordId;
        ConfigurationRef: RecordRef;
        ReportTypeField: FieldRef;
        Versions: List of [Code[10]];
        Version: Code[10];
    begin
        ConfigurationRef.GetTable(VATReportsConfiguration);
        ReportTypeField := ConfigurationRef.Field(VATReportsConfiguration.FieldNo("VAT Report Type"));
        if not ReportTypeField.IsEnum() then
            exit;

        VATReportsConfiguration.LockTable();
        VATReportsConfiguration.SetRange("VAT Report Type", 3);
        if VATReportsConfiguration.FindSet() then
            repeat
                Versions.Add(VATReportsConfiguration."VAT Report Version");
            until VATReportsConfiguration.Next() = 0;

        foreach Version in Versions do
            if VATReportsConfiguration.Get(5010, Version) then
                Error(ReportTypeCollisionErr, Version);

        RecordLink.Reset();
        RecordLink.SetFilter(Company, '%1|%2', CompanyName(), '');
        foreach Version in Versions do begin
            VATReportsConfiguration.Get(3, Version);
            OldRecordId := VATReportsConfiguration.RecordId();
            VATReportsConfiguration.Rename(5010, Version);
            RecordLink.SetRange("Record ID", OldRecordId);
            RecordLink.ModifyAll("Record ID", VATReportsConfiguration.RecordId());
        end;
    end;

    procedure UpdateVendorRegistrationNo()
    var
        Vendor: Record Vendor;
        UpgradeTag: Codeunit "Upgrade Tag";
        UpgradeTagDefCountry: Codeunit "Upgrade Tag Def - Country";
        VendorDataTransfer: DataTransfer;
    begin
        if UpgradeTag.HasUpgradeTag(UpgradeTagDefCountry.GetVendorRegistrationNoTag()) then
            exit;

        VendorDataTransfer.SetTables(Database::Vendor, Database::Vendor);
        VendorDataTransfer.AddFieldValue(Vendor.FieldNo("Registration No."), Vendor.FieldNo("Registration Number"));
        VendorDataTransfer.CopyFields();

        UpgradeTag.SetUpgradeTag(UpgradeTagDefCountry.GetVendorRegistrationNoTag());
    end;
}
