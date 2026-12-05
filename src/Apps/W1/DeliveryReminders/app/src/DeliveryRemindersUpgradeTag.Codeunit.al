// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Purchases.DeliveryReminders;

codeunit 11825 "Delivery Reminders Upgrade Tag"
{
    Access = Internal;

    internal procedure GetMigrationTag(): Code[250]
    begin
        // Never pre-register: even an empty new company needs report and source-code defaults.
        exit('MS-DeliveryReminders-Data-20261205');
    end;
}
