// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Foundation.Reporting;

using Microsoft.Finance.Core;
using Microsoft.Service.Document;
using Microsoft.Service.History;
using Microsoft.Service.Reports;
using System.Environment.Configuration;
using System.Reflection;

codeunit 13546 "FI Company Document Routing"
{
    Access = Internal;
    InherentEntitlements = X;
    InherentPermissions = X;
    Permissions = tabledata "Report Selections" = rm,
                  tabledata "Tenant Report Layout Selection" = ri;

    procedure PrepareCompanyDocuments()
    var
        ReportIds: List of [Integer];
        ReportId: Integer;
    begin
        UpgradeServiceSelection("Report Selection Usage"::"SM.Quote", 13414, Report::"Service Quote");
        UpgradeServiceSelection("Report Selection Usage"::"SM.Order", 13416, Report::"Service Order");
        UpgradeServiceSelection("Report Selection Usage"::"SM.Invoice", 13411, Report::"Service - Invoice");
        UpgradeServiceSelection("Report Selection Usage"::"SM.Contract Quote", 13412, Report::"Service Contract Quote");
        UpgradeServiceSelection("Report Selection Usage"::"SM.Contract", 13410, Report::"Service Contract");

        ReportIds.AddRange(715, 1115, 410, 405, 404, 407, 406, 408, 116, 210, 118, 208, 117, 5900, 5902, 5911, 5970, 5972);
        foreach ReportId in ReportIds do
            InitializeDefaultLayout(ReportId);
#if CLEAN30
        CheckLegacyServiceSelections();
#endif
    end;

    local procedure UpgradeServiceSelection(Usage: Enum "Report Selection Usage"; LegacyReportId: Integer; StandardReportId: Integer)
    var
        ReportSelections: Record "Report Selections";
        LayoutName: Text[250];
        LayoutAppId: Guid;
    begin
        if not ReportSelections.Get(Usage, '1') then
            exit;
        if not (ReportSelections."Report ID" in [LegacyReportId, StandardReportId]) then
            exit;
        if HasExplicitSelectionLayout(ReportSelections) then
            exit;
        if HasExplicitDefaultLayout(ReportSelections."Report ID") then
            exit;
        if not GetFILayout(StandardReportId, LayoutName, LayoutAppId) then
            exit;

        ReportSelections.Validate("Report ID", StandardReportId);
        ReportSelections.Validate("Report Layout Name", LayoutName);
        ReportSelections.Validate("Report Layout AppID", LayoutAppId);
        ReportSelections.Modify(true);
    end;

    local procedure HasExplicitSelectionLayout(ReportSelections: Record "Report Selections"): Boolean
    begin
        exit((ReportSelections."Custom Report Layout Code" <> '') or
             (ReportSelections."Report Layout Name" <> '') or
             (ReportSelections."Email Body Layout Code" <> '') or
             (ReportSelections."Email Body Layout Name" <> ''));
    end;

    local procedure HasExplicitDefaultLayout(ReportId: Integer): Boolean
    var
        ReportLayoutSelection: Record "Report Layout Selection";
        TenantReportLayoutSelection: Record "Tenant Report Layout Selection";
        EmptyGuid: Guid;
    begin
        if ReportLayoutSelection.Get(ReportId, CompanyName()) then
            if (ReportLayoutSelection."Custom Report Layout Code" <> '') or
               (ReportLayoutSelection.Type <> ReportLayoutSelection.Type::"RDLC (built-in)")
            then
                exit(true);

        exit(TenantReportLayoutSelection.Get(ReportId, CompanyName(), EmptyGuid) or
             TenantReportLayoutSelection.Get(ReportId, '', EmptyGuid));
    end;

    local procedure InitializeDefaultLayout(ReportId: Integer)
    var
        TenantReportLayoutSelection: Record "Tenant Report Layout Selection";
        LayoutName: Text[250];
        LayoutAppId: Guid;
    begin
        if HasExplicitDefaultLayout(ReportId) then
            exit;
        if not GetFILayout(ReportId, LayoutName, LayoutAppId) then
            exit;

        TenantReportLayoutSelection.Init();
        TenantReportLayoutSelection."Report ID" := ReportId;
        TenantReportLayoutSelection."Company Name" := CompanyName();
        TenantReportLayoutSelection."Layout Name" := LayoutName;
        TenantReportLayoutSelection."App ID" := LayoutAppId;
        TenantReportLayoutSelection.Insert(true);
    end;

    local procedure GetFILayout(ReportId: Integer; var LayoutName: Text[250]; var LayoutAppId: Guid): Boolean
    var
        ReportLayoutList: Record "Report Layout List";
        ModuleInfo: ModuleInfo;
    begin
        LayoutName := GetFILayoutName(ReportId);
        if LayoutName = '' then
            exit(false);
        NavApp.GetCurrentModuleInfo(ModuleInfo);
        LayoutAppId := ModuleInfo.Id();
        exit(ReportLayoutList.Get(ReportId, LayoutName, LayoutAppId));
    end;

    local procedure GetFILayoutName(ReportId: Integer): Text[250]
    begin
        case ReportId of
            715:
                exit('FIPriceList');
            1115:
                exit('FIResourcePriceList');
            410:
                exit('FIBlanketPurchaseOrder');
            405:
                exit('FIPurchaseOrder');
            404:
                exit('FIPurchaseQuote');
            407:
                exit('FIPurchaseCreditMemo');
            406:
                exit('FIPurchaseInvoice');
            408:
                exit('FIPurchaseReceipt');
            116:
                exit('FIStatement');
            210:
                exit('FIBlanketSalesOrder');
            118:
                exit('FIFinanceChargeMemo');
            208:
                exit('FISalesShipment');
            117:
                exit('FIReminder');
            5900:
                exit('FIServiceOrder');
            5902:
                exit('FIServiceQuote');
            5911:
                exit('FIServiceInvoice');
            5970:
                exit('FIServiceContract');
            5972:
                exit('FIServiceContractQuote');
        end;
    end;

#if CLEAN30
    local procedure CheckLegacyServiceSelections()
    var
        ReportSelections: Record "Report Selections";
        CustomServiceLayoutErr: Label 'Report selection %1, sequence %2, still uses legacy Finnish service report %3. Adapt its custom layout or report selection to the standard service report before upgrading.', Comment = '%1 = report usage, %2 = sequence, %3 = legacy report ID';
    begin
        ReportSelections.SetFilter("Report ID", '13410|13411|13412|13414|13416');
        if ReportSelections.FindFirst() then
            Error(CustomServiceLayoutErr, ReportSelections.Usage, ReportSelections.Sequence, ReportSelections."Report ID");
    end;
#endif

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Report Selection Mgt.", OnAfterInitReportSelectionServ, '', false, false)]
    local procedure InitializeServiceReports()
    var
        FICoreFeatureManagement: Codeunit "FI Core Feature Management";
    begin
        if FICoreFeatureManagement.IsCompanyDocumentsEnabled() then
            PrepareCompanyDocuments();
    end;
}
