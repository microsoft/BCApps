// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Purchases.DeliveryReminders;

using Microsoft.Purchases.RoleCenters;

pageextension 11805 DRPurchAgentRoleCenter extends "Purchasing Agent Role Center"
{
    actions
    {
        addafter("Purchase Credit Memos")
        {
            action("Delivery Reminders DR")
            {
                ApplicationArea = DeliveryReminders;
                Caption = 'Delivery Reminders';
                RunObject = Page "Delivery Reminder List";
                ToolTip = 'View the list of ongoing reminders to vendors about late delivery.';
            }
        }
        addafter("Posted Purchase Credit Memos")
        {
            action("Issued Delivery Reminders DR")
            {
                ApplicationArea = DeliveryReminders;
                Caption = 'Issued Delivery Reminders';
                RunObject = Page "Issued Delivery Reminders List";
                ToolTip = 'View or print the delivery reminder.';
            }
        }
        addafter("Purchase &Return Order")
        {
            action("Delivery Reminder DR")
            {
                ApplicationArea = DeliveryReminders;
                Caption = 'Delivery Reminder';
                Image = ReceiptReminder;
                RunObject = Page "Delivery Reminder";
                ToolTip = 'Create a reminder to a vendor about late delivery.';
            }
        }
        addafter(Administration)
        {
            action("Delivery Reminder Terms DR")
            {
                ApplicationArea = DeliveryReminders;
                Caption = 'Delivery Reminder Terms';
                RunObject = Page "Delivery Reminder Terms";
                ToolTip = 'Set up reminder terms that you select from on vendor cards to define when and how to remind the vendor of late delivery.';
            }
        }
    }

}
