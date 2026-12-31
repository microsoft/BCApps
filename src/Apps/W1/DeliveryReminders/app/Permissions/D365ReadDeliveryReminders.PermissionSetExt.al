// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Purchases.DeliveryReminders;

using System.Security.AccessControl;

permissionsetextension 11825 "D365 READ Delivery Reminders" extends "D365 READ"
{
    IncludedPermissionSets = "Delivery Reminders Read";
}
