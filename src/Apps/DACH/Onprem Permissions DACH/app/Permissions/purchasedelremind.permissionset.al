// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
#pragma warning disable AA0247

namespace Microsoft.Purchases.DeliveryReminders;

#if not CLEAN30
using Microsoft.Purchases.Document;
#endif

permissionset 26001 "PURCHASE-DEL.REMIND."
{
    Access = Public;
    Assignable = true;
    Caption = 'Purchase Delivery Reminder';

#if CLEAN30
    Permissions = tabledata "Purch. Del. Rem. Comment Line" = RIMD,
                  tabledata "Purch. Deliv. Rem. Header" = RIMD,
                  tabledata "Purch. Del. Rem. Ledger Entry" = RIMD,
                  tabledata "Purch. Deliv. Rem. Level" = RIMD,
                  tabledata "Purch. Deliv. Rem. Line" = RIMD,
                  tabledata "Purch. Deliv. Rem. Term" = RIMD,
                  tabledata "Purch. Deliv. Rem. Text" = RIMD,
                  tabledata "Iss. Purch. Deliv. Rem. Header" = RIMD,
                  tabledata "Iss. Purch. Deliv. Rem. Line" = RIMD;
#else
    Permissions = tabledata "Delivery Reminder Comment Line" = RIMD,
                  tabledata "Delivery Reminder Header" = RIMD,
                  tabledata "Delivery Reminder Ledger Entry" = RIMD,
                  tabledata "Delivery Reminder Level" = RIMD,
                  tabledata "Delivery Reminder Line" = RIMD,
                  tabledata "Delivery Reminder Term" = RIMD,
                  tabledata "Delivery Reminder Text" = RIMD,
                  tabledata "Issued Deliv. Reminder Header" = RIMD,
                  tabledata "Issued Deliv. Reminder Line" = RIMD;
#endif
}
