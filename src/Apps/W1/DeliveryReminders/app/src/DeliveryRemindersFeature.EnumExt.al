#if not CLEAN30
// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Purchases.DeliveryReminders;

using System.Environment.Configuration;

enumextension 11820 "Delivery Reminders Feature" extends "Feature To Update"
{
    value(11820; DeliveryReminders)
    {
        Implementation = "Feature Data Update" = "Delivery Reminders Feature";
        ObsoleteState = Pending;
        ObsoleteReason = 'Delivery Reminders becomes mandatory when CLEAN30 is enabled.';
        ObsoleteTag = '30.0';
    }
}
#endif
