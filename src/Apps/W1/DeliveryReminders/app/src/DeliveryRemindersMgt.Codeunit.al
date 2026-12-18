// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Purchases.DeliveryReminders;

using Microsoft.Foundation.AuditCodes;
using Microsoft.Foundation.Company;
using Microsoft.Foundation.Reporting;
using Microsoft.Purchases.Setup;
using System.Environment;
using System.Environment.Configuration;
using System.Reflection;
using System.Telemetry;
using System.Upgrade;

codeunit 11820 "Delivery Reminders Mgt."
{
    Access = Internal;
    Permissions = tabledata "Source Code" = ri,
                  tabledata "Source Code Setup" = rim,
                  tabledata "Report Selections" = ri,
                  tabledata "Feature Key" = r,
                  tabledata "Feature Data Update Status" = r;

    var
        NotReadyErr: Label 'Delivery Reminders is not enabled or its data update has not completed. Enable Delivery Reminders in Feature Management and complete the data update before continuing.';
#if not CLEAN30
        OpenFeatureManagementLbl: Label 'Open Feature Management';
#endif
        FeatureKeyIdTok: Label 'DeliveryReminders', Locked = true;
        SourceCodeTok: Label 'DELREM', Locked = true;
        SourceCodeDescriptionLbl: Label 'Delivery Reminder';
        // Keep the legacy feature name for telemetry continuity.
        DeliverTok: Label 'DACH Delivery Reminder', Locked = true;

    internal procedure LogSetupUptake()
    var
        FeatureTelemetry: Codeunit "Feature Telemetry";
    begin
        if not IsEnabled() then
            exit;

        FeatureTelemetry.LogUptake('0001Q0Q', DeliverTok, Enum::"Feature Uptake Status"::Discovered);
        if IsSetupComplete() then
            FeatureTelemetry.LogUptake('0001Q0R', DeliverTok, Enum::"Feature Uptake Status"::"Set up");
    end;

    internal procedure IsSetupComplete(): Boolean
    var
        PurchasesPayablesSetup: Record "Purchases & Payables Setup";
        ReminderTerm: Record "Purch. Deliv. Rem. Term";
        ReminderLevel: Record "Purch. Deliv. Rem. Level";
    begin
        if not (PurchasesPayablesSetup.ReadPermission() and ReminderTerm.ReadPermission() and ReminderLevel.ReadPermission()) then
            exit(false);
        if not PurchasesPayablesSetup.Get() then
            exit(false);
        if (PurchasesPayablesSetup."Delivery Reminder Nos. DR" = '') or
           (PurchasesPayablesSetup."Issued Del. Reminder Nos. DR" = '')
        then
            exit(false);

        ReminderTerm.SetLoadFields(Code);
        ReminderTerm.SetFilter(Code, '<>%1', '');
        ReminderLevel.SetFilter("No.", '>0');
        if ReminderTerm.FindSet() then
            repeat
                ReminderLevel.SetRange("Reminder Terms Code", ReminderTerm.Code);
                if not ReminderLevel.IsEmpty() then
                    exit(true);
            until ReminderTerm.Next() = 0;
        exit(false);
    end;

    [EventSubscriber(ObjectType::Table, Database::"Purchases & Payables Setup", 'OnAfterInsertEvent', '', false, false)]
    local procedure LogSetupAfterPurchaseSetupInsert(var Rec: Record "Purchases & Payables Setup"; RunTrigger: Boolean)
    begin
        if not Rec.IsTemporary() then
            LogSetupUptake();
    end;

    [EventSubscriber(ObjectType::Table, Database::"Purchases & Payables Setup", 'OnAfterModifyEvent', '', false, false)]
    local procedure LogSetupAfterPurchaseSetupModify(var Rec: Record "Purchases & Payables Setup"; var xRec: Record "Purchases & Payables Setup"; RunTrigger: Boolean)
    begin
        if (Rec."Delivery Reminder Nos. DR" = xRec."Delivery Reminder Nos. DR") and
           (Rec."Issued Del. Reminder Nos. DR" = xRec."Issued Del. Reminder Nos. DR")
        then
            exit;
        if not Rec.IsTemporary() then
            LogSetupUptake();
    end;

    [EventSubscriber(ObjectType::Table, Database::"Purch. Deliv. Rem. Term", 'OnAfterInsertEvent', '', false, false)]
    local procedure LogSetupAfterReminderTermInsert(var Rec: Record "Purch. Deliv. Rem. Term"; RunTrigger: Boolean)
    begin
        if not Rec.IsTemporary() then
            LogSetupUptake();
    end;

    [EventSubscriber(ObjectType::Table, Database::"Purch. Deliv. Rem. Level", 'OnAfterInsertEvent', '', false, false)]
    local procedure LogSetupAfterReminderLevelInsert(var Rec: Record "Purch. Deliv. Rem. Level"; RunTrigger: Boolean)
    begin
        if not Rec.IsTemporary() then
            LogSetupUptake();
    end;

    procedure IsEnabled(): Boolean
    var
#if not CLEAN30
        FeatureDataUpdateStatus: Record "Feature Data Update Status";
#endif
        UpgradeTag: Codeunit "Upgrade Tag";
        Tags: Codeunit "Delivery Reminders Upgrade Tag";
    begin
        if not IsActivationAllowed() then
            exit(false);
        if not UpgradeTag.HasUpgradeTag(Tags.GetMigrationTag()) then
            exit(false);
#if not CLEAN30
        if IsDACH() then begin
            if not FeatureDataUpdateStatus.Get(FeatureKeyIdTok, CompanyName()) then
                exit(false);
            exit(FeatureDataUpdateStatus."Feature Status" in
                [FeatureDataUpdateStatus."Feature Status"::Complete, FeatureDataUpdateStatus."Feature Status"::Enabled]);
        end;
#endif
        exit(true);
    end;

    procedure CheckEnabled()
    var
        NotReadyErrorInfo: ErrorInfo;
    begin
        if IsEnabled() then
            exit;

        NotReadyErrorInfo.Message := NotReadyErr;
        NotReadyErrorInfo.DataClassification := DataClassification::SystemMetadata;
#if not CLEAN30
        if IsDACH() then begin
            NotReadyErrorInfo.PageNo := Page::"Feature Management";
            NotReadyErrorInfo.AddNavigationAction(OpenFeatureManagementLbl);
        end;
#endif
        Error(NotReadyErrorInfo);
    end;

    internal procedure GetFeatureKeyId(): Text[50]
    begin
        exit(CopyStr(FeatureKeyIdTok, 1, 50));
    end;

    internal procedure IsActivationAllowed(): Boolean
#if not CLEAN30
    var
        FeatureKey: Record "Feature Key";
#endif
    begin
#if not CLEAN30
        if IsDACH() then begin
            if not GetFeatureKey(FeatureKey) then
                exit(false);
            if FeatureKey.Enabled = FeatureKey.Enabled::"All Users" then begin
                FeatureKey.TestField("Is One Way", true);
                FeatureKey.TestField("Data Update Required", true);
            end;
            exit(FeatureKey.Enabled = FeatureKey.Enabled::"All Users");
        end;
#endif
        exit(true);
    end;

#if not CLEAN30
    internal procedure GetFeatureKey(var FeatureKey: Record "Feature Key") Found: Boolean
    begin
        Found := FeatureKey.Get(FeatureKeyIdTok);
        OnAfterGetFeatureKey(FeatureKey, Found);
        if Found then
            FeatureKey.TestField(ID, FeatureKeyIdTok);
    end;

    internal procedure HandleFeatureKeyChange(FeatureKey: Record "Feature Key"; OldFeatureKey: Record "Feature Key")
    begin
        if (FeatureKey.ID = FeatureKeyIdTok) and (FeatureKey.Enabled <> OldFeatureKey.Enabled) then
            if IsEnabled() then
                RefreshApplicationAreas();
    end;

    [IntegrationEvent(false, false)]
    internal procedure OnAfterGetFeatureKey(var FeatureKey: Record "Feature Key"; var Found: Boolean)
    begin
    end;
#endif

    internal procedure IsDACH(): Boolean
    var
#if not CLEANSCHEMA33
        TableMetadata: Record "Table Metadata";
#endif
        EnvironmentInformation: Codeunit "Environment Information";
    begin
        if UpperCase(EnvironmentInformation.GetApplicationFamily()) in ['AT', 'DE', 'CH', 'DACH'] then
            exit(true);
#if not CLEANSCHEMA33
        exit(TableMetadata.Get(5005270));
#else
        exit(false);
#endif
    end;

    internal procedure InitializeDefaults()
    var
        SourceCode: Record "Source Code";
        SourceCodeSetup: Record "Source Code Setup";
    begin
        InitializeReportSelection(Enum::"Report Selection Usage"::"Delivery Reminder Test DR", Report::"Purch. Deliv. Rem. - Test");
        InitializeReportSelection(Enum::"Report Selection Usage"::"Issued Delivery Reminder DR", Report::"Issued Purch. Deliv. Reminder");
        if not SourceCodeSetup.Get() then begin
            SourceCodeSetup.Init();
            SourceCodeSetup.Insert();
        end;
        if SourceCodeSetup."Delivery Reminder DR" <> '' then
            exit;
        if not SourceCode.Get(SourceCodeTok) then begin
            SourceCode.Init();
            SourceCode.Code := SourceCodeTok;
            SourceCode.Description := SourceCodeDescriptionLbl;
            SourceCode.Insert();
        end;
        SourceCodeSetup."Delivery Reminder DR" := SourceCodeTok;
        SourceCodeSetup.Modify();
    end;

    internal procedure RefreshApplicationAreas()
    var
        ApplicationAreaMgmtFacade: Codeunit "Application Area Mgmt. Facade";
    begin
        ApplicationAreaMgmtFacade.RefreshExperienceTierCurrentCompany();
    end;

    local procedure InitializeReportSelection(Usage: Enum "Report Selection Usage"; ReportId: Integer)
    var
        ReportSelections: Record "Report Selections";
    begin
        ReportSelections.SetRange(Usage, Usage);
        if not ReportSelections.IsEmpty() then
            exit;
        ReportSelections.Init();
        ReportSelections.Usage := Usage;
        ReportSelections.Sequence := '1';
        ReportSelections."Report ID" := ReportId;
        ReportSelections.Insert();
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Report Selection Mgt.", 'OnAfterInitReportSelectionPurch', '', false, false)]
    local procedure InitializePurchaseReports()
    begin
        if IsEnabled() then
            InitializeDefaults();
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Company-Initialize", 'OnCompanyInitialize', '', false, false)]
    local procedure InitializeNewCompany()
    var
        Migration: Codeunit "Delivery Reminders Migration";
    begin
        Migration.InitializeCompany();
    end;

#if not CLEAN30
    [EventSubscriber(ObjectType::Table, Database::"Feature Key", 'OnAfterModifyEvent', '', false, false)]
    local procedure RefreshAfterFeatureActivation(var Rec: Record "Feature Key"; var xRec: Record "Feature Key"; RunTrigger: Boolean)
    begin
        if Rec.IsTemporary() then
            exit;
        HandleFeatureKeyChange(Rec, xRec);
    end;
#endif

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Report Selection Mgt.", 'OnInitReportUsage', '', false, false)]
    local procedure InitializeReportUsage(ReportUsage: Integer)
    begin
        if not IsEnabled() then
            exit;
        case ReportUsage of
            11800:
                InitializeReportSelection(Enum::"Report Selection Usage"::"Delivery Reminder Test DR", Report::"Purch. Deliv. Rem. - Test");
            11801:
                InitializeReportSelection(Enum::"Report Selection Usage"::"Issued Delivery Reminder DR", Report::"Issued Purch. Deliv. Reminder");
        end;
    end;
}
