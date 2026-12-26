// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Purchases.DeliveryReminders;

permissionset 11821 "Delivery Reminders Read"
{
    Access = Internal;
    Assignable = false;
    IncludedPermissionSets = "Delivery Reminders Objects";

    Permissions = tabledata "Purch. Deliv. Rem. Header" = R,
                  tabledata "Purch. Deliv. Rem. Line" = R,
                  tabledata "Iss. Purch. Deliv. Rem. Header" = R,
                  tabledata "Iss. Purch. Deliv. Rem. Line" = R,
                  tabledata "Purch. Del. Rem. Ledger Entry" = R,
                  tabledata "Purch. Del. Rem. Comment Line" = R,
                  tabledata "Purch. Deliv. Rem. Term" = R,
                  tabledata "Purch. Deliv. Rem. Level" = R,
                  tabledata "Purch. Deliv. Rem. Text" = R;
}
