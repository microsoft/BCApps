// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Purchases.DeliveryReminders;

codeunit 11803 "Purch. Deliv. Rem. Printed"
{
    Permissions = TableData "Iss. Purch. Deliv. Rem. Header" = rimd;
    TableNo = "Iss. Purch. Deliv. Rem. Header";

    trigger OnRun()
    begin
        DeliveryRemindersMgt.CheckEnabled();
        Rec.Find();
        Rec."No. Printed" := Rec."No. Printed" + 1;
        OnRunOnBeforeModify(Rec);
        Rec.Modify();
        Commit();
    end;

    [IntegrationEvent(false, false)]
    local procedure OnRunOnBeforeModify(var IssuedDelivReminderHeader: Record "Iss. Purch. Deliv. Rem. Header")
    begin
    end;

    var
        DeliveryRemindersMgt: Codeunit "Delivery Reminders Mgt.";
}

