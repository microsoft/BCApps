// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Bank.Payment;

using System.Security.AccessControl;

permissionsetextension 13588 "Bank Payment Local FI" extends "LOCAL"
{
    IncludedPermissionSets = "BANK PAYMENT FI - Objects";
}
