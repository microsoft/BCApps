// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Purchases.DeliveryReminders;

using Microsoft.Purchases.Document;

query 11800 "DR Reminder Purch. Lines"
{
    Access = Internal;

    elements
    {
        dataitem(DeliveryReminderLine; "Purch. Deliv. Rem. Line")
        {
            filter(DocumentNo; "Document No.")
            {
            }
            column(ReminderLineNo; "Line No.")
            {
            }
            dataitem(PurchaseLine; "Purchase Line")
            {
                DataItemLink = "Document No." = DeliveryReminderLine."Order No.", "Line No." = DeliveryReminderLine."Order Line No.";
                DataItemTableFilter = "Document Type" = const(Order);
                SqlJoinType = InnerJoin;

                column(PurchaseLineNo; "Line No.")
                {
                }
            }
        }
    }
}
