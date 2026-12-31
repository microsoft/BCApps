// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Bank.Payment;

using Microsoft.Finance.GeneralLedger.Journal;
using Microsoft.Purchases.Payables;

permissionset 13586 "BANK PAYMENT FI"
{
    Assignable = true;
    Caption = 'BANK PAYMENT FI';
    IncludedPermissionSets = "BANK PAYMENT FI - Objects", "BANK PAYMENT FI READ";
    Permissions = tabledata "Gen. Journal Line" = RIMD,
                  report "Suggest Vendor Payments" = X;
}
