// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Purchases.DeliveryReminders;

using Microsoft.Foundation.Reporting;

codeunit 11805 "DR Print Document"
{

    trigger OnRun()
    begin
        DeliveryRemindersMgt.CheckEnabled();
    end;

    procedure PrintDeliveryReminder(DeliveryReminderHeader: Record "Purch. Deliv. Rem. Header")
    var
        ReportSelections: Record "Report Selections";
        IsHandled: Boolean;
    begin
        DeliveryRemindersMgt.CheckEnabled();
        IsHandled := false;
        OnBeforePrintDeliveryReminder(DeliveryReminderHeader, IsHandled);
        if IsHandled then
            exit;

        DeliveryReminderHeader.SetRange("No.", DeliveryReminderHeader."No.");
        ReportSelections.SetRange(Usage, ReportSelections.Usage::"Delivery Reminder Test DR");
        // Usage limits this small setup table; no Report ID index is needed.
#pragma warning disable AA0210
        ReportSelections.SetFilter("Report ID", '<>0');
#pragma warning restore AA0210
        OnPrintDeliveryReminderOnAfterSetFilters(ReportSelections, DeliveryReminderHeader);
        ReportSelections.Find('-');
        repeat
            Report.RunModal(ReportSelections."Report ID", true, false, DeliveryReminderHeader)
        until ReportSelections.Next() = 0;
    end;


    procedure IssuedDeliveryRemindPrint(IssuedDeliveryReminderHeader: Record "Iss. Purch. Deliv. Rem. Header"; ShowRequestForm: Boolean)
    var
        ReportSelections: Record "Report Selections";
        IsHandled: Boolean;
    begin
        DeliveryRemindersMgt.CheckEnabled();
        IsHandled := false;
        OnBeforeIssuedDeliveryRemindPrint(IssuedDeliveryReminderHeader, ShowRequestForm, IsHandled);
        if IsHandled then
            exit;

        IssuedDeliveryReminderHeader.SetRange("No.", IssuedDeliveryReminderHeader."No.");
        ReportSelections.SetRange(Usage, ReportSelections.Usage::"Issued Delivery Reminder DR");
        // Usage limits this small setup table; no Report ID index is needed.
#pragma warning disable AA0210
        ReportSelections.SetFilter("Report ID", '<>0');
#pragma warning restore AA0210
        ReportSelections.Find('-');
        repeat
            Report.RunModal(ReportSelections."Report ID", ShowRequestForm, false, IssuedDeliveryReminderHeader)
        until ReportSelections.Next() = 0;
    end;


    [IntegrationEvent(false, false)]
    local procedure OnBeforePrintDeliveryReminder(var DeliveryReminderHeader: Record "Purch. Deliv. Rem. Header"; var IsHandled: Boolean)
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnBeforeIssuedDeliveryRemindPrint(var IssuedDeliveryReminderHeader: Record "Iss. Purch. Deliv. Rem. Header"; var ShowRequestForm: Boolean; var IsHandled: Boolean)
    begin
    end;


    [IntegrationEvent(false, false)]
    local procedure OnPrintDeliveryReminderOnAfterSetFilters(var ReportSelections: Record "Report Selections"; var DeliveryReminderHeader: Record "Purch. Deliv. Rem. Header")
    begin
    end;

    var
        DeliveryRemindersMgt: Codeunit "Delivery Reminders Mgt.";
}