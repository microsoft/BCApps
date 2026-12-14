#pragma warning disable AA0247
codeunit 104100 "Upg Local Functionality"
{
    Subtype = Upgrade;

    var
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
        UpgradeTag: Codeunit "Upgrade Tag";
        UpgradeTagDefCountry: Codeunit "Upgrade Tag Def - Country";
        ConfigurationRef: RecordRef;
        ReportTypeField: FieldRef;
        ServiceDeclarationModule: ModuleInfo;
        ServiceDeclarationAppId: Guid;
    begin
        ConfigurationRef.GetTable(VATReportsConfiguration);
        ReportTypeField := ConfigurationRef.Field(VATReportsConfiguration.FieldNo("VAT Report Type"));
        if not ReportTypeField.IsEnum() then
            exit;
        if UpgradeTag.HasUpgradeTag(UpgradeTagDefCountry.GetServiceDeclarationReportTypeTag()) then
            exit;

        VATReportsConfiguration.LockTable();
        VATReportsConfiguration.SetRange("VAT Report Type", 3);
        if not VATReportsConfiguration.IsEmpty() then begin
            ServiceDeclarationAppId := 'e2ae191d-8829-44c3-a373-3749a2742d4d';
            if not NavApp.GetModuleInfo(ServiceDeclarationAppId, ServiceDeclarationModule) then
                Error(ServiceDeclarationAppRequiredErr);
        end;

        MigrateServiceDeclarationConfigurations(VATReportsConfiguration);
        VATReportsConfiguration.SetRange("VAT Report Type", 3);
        if not VATReportsConfiguration.IsEmpty() then
            Error(LegacyReportTypeRemainingErr);
        UpgradeTag.SetUpgradeTag(UpgradeTagDefCountry.GetServiceDeclarationReportTypeTag());
    end;

    procedure MigrateServiceDeclarationConfigurations(var VATReportsConfiguration: Record "VAT Reports Configuration")
    var
        RecordLink: Record "Record Link";
        ConfigurationRef: RecordRef;
        ReportTypeField: FieldRef;
        Versions: List of [Code[10]];
        Version: Code[10];
        OldRecordId: RecordId;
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

        foreach Version in Versions do begin
            VATReportsConfiguration.Get(3, Version);
            OldRecordId := VATReportsConfiguration.RecordId();
            VATReportsConfiguration.Rename(5010, Version);
            if not VATReportsConfiguration.IsTemporary() then begin
                RecordLink.SetFilter(Company, '%1|%2', CompanyName(), '');
                RecordLink.SetRange("Record ID", OldRecordId);
                RecordLink.ModifyAll("Record ID", VATReportsConfiguration.RecordId());
            end;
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
