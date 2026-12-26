// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Bank.Payment;

using System.Security.AccessControl;

permissionsetextension 13589 "Bank Payment Local Read FI" extends "LOCAL READ"
{
    IncludedPermissionSets = "BANK PAYMENT FI READ - Objects";
}
