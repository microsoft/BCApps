// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Purchases.DeliveryReminders;

permissionset 11822 "Delivery Reminders Edit"
{
    Access = Internal;
    Assignable = false;
    IncludedPermissionSets = "Delivery Reminders Read";

    Permissions = tabledata "Delivery Reminder Header" = IMD,
                  tabledata "Delivery Reminder Line" = IMD,
                  tabledata "Issued Deliv. Reminder Header" = IMD,
                  tabledata "Issued Deliv. Reminder Line" = IMD,
                  tabledata "Delivery Reminder Ledger Entry" = IMD,
                  tabledata "Delivery Reminder Comment Line" = IMD,
                  tabledata "Delivery Reminder Term" = IMD,
                  tabledata "Delivery Reminder Level" = IMD,
                  tabledata "Delivery Reminder Text" = IMD;
}
