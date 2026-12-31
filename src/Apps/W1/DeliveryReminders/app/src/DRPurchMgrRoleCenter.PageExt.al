// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Purchases.DeliveryReminders;

using Microsoft.Purchases.RoleCenters;

pageextension 11804 DRPurchMgrRoleCenter extends "Purchasing Manager Role Center"
{
    actions
    {
        addafter("Orders")
        {
            action("Delivery Reminder DR")
            {
                ApplicationArea = DeliveryReminders;
                Caption = 'Delivery Reminder';
                RunObject = page "Purch. Deliv. Reminder";
                ToolTip = 'Create a reminder to a vendor about late delivery.';
            }
        }
        addafter("Posted Purchase Receipts")
        {
            action("Issued Delivery Reminder DR")
            {
                ApplicationArea = DeliveryReminders;
                Caption = 'Issued Delivery Reminder';
                RunObject = page "Issued Purch. Deliv. Reminder";
                ToolTip = 'View the issued delivery reminder.';
            }
        }
        addafter("Shipment Methods")
        {
            action("Delivery Reminder Terms DR")
            {
                ApplicationArea = DeliveryReminders;
                Caption = 'Delivery Reminder Terms';
                RunObject = page "Purch. Deliv. Rem. Terms";
                ToolTip = 'Set up reminder terms that you select from on vendor cards to define when and how to remind the vendor of late delivery.';
            }
        }
    }

}
