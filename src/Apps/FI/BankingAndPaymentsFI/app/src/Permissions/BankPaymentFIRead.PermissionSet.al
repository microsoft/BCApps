// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Bank.Payment;

using Microsoft.Purchases.Payables;

permissionset 13587 "BANK PAYMENT FI READ"
{
    Assignable = true;
    Caption = 'BANK PAYMENT FI READ';
    IncludedPermissionSets = "BANK PAYMENT FI READ - Objects";
    Permissions = report "Suggest Vendor Payments" = X;
}
