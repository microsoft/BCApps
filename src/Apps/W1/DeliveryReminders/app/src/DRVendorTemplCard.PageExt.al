// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Purchases.DeliveryReminders;

using Microsoft.Purchases.Vendor;

pageextension 11801 DRVendorTemplCard extends "Vendor Templ. Card"
{
    layout
    {
        addafter("Over-Receipt Code")
        {
            field("Delivery Reminder Terms DR"; Rec."Delivery Reminder Terms DR")
            {
                ApplicationArea = Basic, Suite;
                Visible = DeliveryRemindersEnabled;
                ToolTip = 'Specifies the delivery reminder terms code for the vendor.';
            }
        }
    }

    trigger OnOpenPage()
    begin
        DeliveryRemindersEnabled := DeliveryRemindersMgt.IsEnabled();
    end;

    var
        DeliveryRemindersMgt: Codeunit "Delivery Reminders Mgt.";
        DeliveryRemindersEnabled: Boolean;
}
