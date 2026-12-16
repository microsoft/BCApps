// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Bank.Payment;

permissionset 148231 "BANK PAYMENT FI TEST"
{
    Assignable = true;
    Caption = 'BANK PAYMENT FI TEST';
    Permissions = tabledata "Banking FI Lifecycle Snapshot" = RIMD,
                  table "Banking FI Lifecycle Snapshot" = X;
}
