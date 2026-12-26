#if not CLEAN30
// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Purchases.Document;

codeunit 5005273 "Iss. Delivery Remind. printed"
{
    ObsoleteState = Pending;
    ObsoleteReason = 'Moved to the Delivery Reminders app.';
    ObsoleteTag = '30.0';
    Permissions = TableData "Issued Deliv. Reminder Header" = rimd;
    TableNo = "Issued Deliv. Reminder Header";

    trigger OnRun()
    begin
        DeliveryRemindersMgt.CheckLegacyEnabled();
        Rec.Find();
        Rec."No. Printed" := Rec."No. Printed" + 1;
        OnRunOnBeforeModify(Rec);
        Rec.Modify();
        Commit();
    end;

    [IntegrationEvent(false, false)]
    local procedure OnRunOnBeforeModify(var IssuedDelivReminderHeader: Record "Issued Deliv. Reminder Header")
    begin
    end;

    var
        DeliveryRemindersMgt: Codeunit "Deliv. Reminders Feature Mgt.";
}
#endif
