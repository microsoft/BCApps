// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Bank.Reports;

using Microsoft.Finance.FinancialReports;
using Microsoft.Finance.GeneralLedger.Reports;
using Microsoft.Foundation.Reporting;
using Microsoft.Purchases.Reports;
using Microsoft.Sales.Reports;

codeunit 10836 "Substitute Report FR"
{
    [EventSubscriber(ObjectType::Codeunit, Codeunit::ReportManagement, 'OnAfterSubstituteReport', '', false, false)]
    local procedure OnSubstituteReport(ReportId: Integer; var NewReportId: Integer)
    var
        FinancialScheduleMgt: Codeunit "FR Financial Schedule Mgt.";
#if not CLEAN30
#pragma warning disable AL0432
        FRTrialBalanceReports: Codeunit "Reports FR";
#pragma warning restore AL0432
        Replacements: Dictionary of [Integer, Integer];
        ReplacementId: Integer;
#endif
    begin
        if FinancialScheduleMgt.IsEnabled() then
            case ReportId of
                10811:
                    begin
                        NewReportId := Report::"FR Financial Schedule";
                        exit;
                    end;
                10842:
                    begin
                        NewReportId := Report::"G/L Account Statement FR";
                        exit;
                    end;
            end;
#if not CLEAN30
        if not (ReportId in [10800 .. 10815]) then
            exit;
        if not FRTrialBalanceReports.IsEnabled() then
            exit;

        Replacements := GetTrialBalanceAndJournalReplacements();
        if Replacements.Get(ReportId, ReplacementId) then
            NewReportId := ReplacementId;
#endif
    end;

    internal procedure GetTrialBalanceAndJournalReplacements() Replacements: Dictionary of [Integer, Integer]
    begin
        // Layouts and saved requests still refer to these IDs after the legacy reports are removed.
        Replacements.Add(10800, Report::"G/L Journal FR");
        Replacements.Add(10801, Report::"Journals FR");
        Replacements.Add(10803, Report::"G/L Trial Balance FR");
        Replacements.Add(10804, Report::"G/L Detail Trial Balance FR");
        Replacements.Add(10805, Report::"Customer Trial Balance");
        Replacements.Add(10806, Report::"Cust. Detail Trial Balance");
        Replacements.Add(10807, Report::"Vendor Trial Balance");
        Replacements.Add(10808, Report::"Vendor Detail Trial Balance");
        Replacements.Add(10809, Report::"Bank Acc. Trial Balance");
        Replacements.Add(10810, Report::"Bank Acc. Det. Trial Balance");
        Replacements.Add(10813, Report::"Customer Journal FR");
        Replacements.Add(10814, Report::"Vendor Journal FR");
        Replacements.Add(10815, Report::"Bank Account Journal FR");
    end;
}