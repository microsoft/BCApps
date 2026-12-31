#pragma warning disable AL0432
#if not CLEAN30
// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Purchases.Vendor;

using Microsoft.Purchases.Document;

pageextension 5005271 DRVendorTemplCard extends "Vendor Templ. Card"
{
    layout
    {
        addafter("Over-Receipt Code")
        {
            field("Delivery Reminder Terms"; Rec."Delivery Reminder Terms")
            {
                ObsoleteState = Pending;
                ObsoleteReason = 'Moved to the Delivery Reminders app.';
                ObsoleteTag = '30.0';
                ApplicationArea = Basic, Suite;
                Visible = DeliveryRemindersEnabled;
                ToolTip = 'Specifies the delivery reminder terms code for the vendor.';
            }
        }
    }

    trigger OnOpenPage()
    begin
        DeliveryRemindersEnabled := DeliveryRemindersMgt.IsLegacyEnabled();
    end;

    var
        DeliveryRemindersMgt: Codeunit "Deliv. Reminders Feature Mgt.";
        DeliveryRemindersEnabled: Boolean;
}
#endif
#pragma warning restore AL0432
