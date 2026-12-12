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

    Permissions = tabledata "Purch. Deliv. Rem. Header" = IMD,
                  tabledata "Purch. Deliv. Rem. Line" = IMD,
                  tabledata "Iss. Purch. Deliv. Rem. Header" = IMD,
                  tabledata "Iss. Purch. Deliv. Rem. Line" = IMD,
                  tabledata "Purch. Del. Rem. Ledger Entry" = IMD,
                  tabledata "Purch. Del. Rem. Comment Line" = IMD,
                  tabledata "Purch. Deliv. Rem. Term" = IMD,
                  tabledata "Purch. Deliv. Rem. Level" = IMD,
                  tabledata "Purch. Deliv. Rem. Text" = IMD;
}
