// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Purchases.DeliveryReminders;

using Microsoft.Foundation.Reporting;
using Microsoft.Purchases.Setup;

codeunit 11808 "DR Purch. Report Selection"
{
    trigger OnRun()
    begin
        DeliveryRemindersMgt.CheckEnabled();

    end;

    [EventSubscriber(ObjectType::Page, Page::"Report Selection - Purchase", 'OnSetUsageFilterOnAfterSetFiltersByReportUsage', '', false, false)]
    local procedure OnSetUsageFilterOnAfterSetFiltersByReportUsage(var Rec: Record "Report Selections"; ReportUsage2: Enum "Report Selection Usage Purchase")
    begin
        case ReportUsage2 of
            ReportUsage2::"Delivery Reminder Test DR":
                Rec.SetRange(Usage, Enum::"Report Selection Usage"::"Delivery Reminder Test DR");
            ReportUsage2::"Issued Delivery Reminder DR":
                Rec.SetRange(Usage, Enum::"Report Selection Usage"::"Issued Delivery Reminder DR");
        end;
    end;

    [EventSubscriber(ObjectType::Page, Page::"Report Selection - Purchase", 'OnInitUsageFilterOnElseCase', '', false, false)]
    local procedure OnInitUsageFilterOnElseCase(ReportUsage: Enum "Report Selection Usage"; var ReportUsage2: Enum "Report Selection Usage Purchase")
    begin
        case ReportUsage of
            ReportUsage::"Delivery Reminder Test DR":
                ReportUsage2 := ReportUsage2::"Delivery Reminder Test DR";
            ReportUsage::"Issued Delivery Reminder DR":
                ReportUsage2 := ReportUsage2::"Issued Delivery Reminder DR";
        end;
    end;

    [EventSubscriber(ObjectType::Page, Page::"Vendor Report Selections", 'OnMapTableUsageValueToPageValueOnCaseElse', '', false, false)]
    local procedure OnMapVendorUsageValueToPageValue(var ReportUsage: Enum "Report Selection Usage Vendor"; Rec: Record "Custom Report Selection")
    begin
        case Rec.Usage of
            Rec.Usage::"Delivery Reminder Test DR":
                ReportUsage := ReportUsage::"Delivery Reminder Test DR";
            Rec.Usage::"Issued Delivery Reminder DR":
                ReportUsage := ReportUsage::"Issued Delivery Reminder DR";
        end;
    end;

    [EventSubscriber(ObjectType::Page, Page::"Vendor Report Selections", 'OnValidateUsage2OnCaseElse', '', false, false)]
    local procedure OnValidateVendorUsage(var CustomReportSelection: Record "Custom Report Selection"; ReportUsage: Enum "Report Selection Usage Vendor")
    begin
        case ReportUsage of
            ReportUsage::"Delivery Reminder Test DR":
                CustomReportSelection.Usage := CustomReportSelection.Usage::"Delivery Reminder Test DR";
            ReportUsage::"Issued Delivery Reminder DR":
                CustomReportSelection.Usage := CustomReportSelection.Usage::"Issued Delivery Reminder DR";
        end;
    end;

    [EventSubscriber(ObjectType::Page, Page::"Vendor Report Selections", 'OnAfterFilterVendorUsageReportSelections', '', false, false)]
    local procedure OnAfterFilterVendorUsageReportSelections(var ReportSelections: Record "Report Selections")
    var
        UsageFilter: Text;
    begin
        UsageFilter := StrSubstNo('%1|%2',
            Enum::"Report Selection Usage"::"Delivery Reminder Test DR", Enum::"Report Selection Usage"::"Issued Delivery Reminder DR");
        if ReportSelections.GetFilter(Usage) <> '' then
            UsageFilter := StrSubstNo('(%1)|%2', ReportSelections.GetFilter(Usage), UsageFilter);
        ReportSelections.SetFilter(Usage, UsageFilter);
    end;

    var
        DeliveryRemindersMgt: Codeunit "Delivery Reminders Mgt.";
}