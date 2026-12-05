// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Purchases.DeliveryReminders;

permissionset 11820 "Delivery Reminders Objects"
{
    Access = Internal;
    Assignable = false;

    Permissions = table * = X,
                  page * = X,
                  report * = X,
                  codeunit * = X;
}
