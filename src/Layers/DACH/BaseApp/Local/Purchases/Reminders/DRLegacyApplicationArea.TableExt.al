#if not CLEANSCHEMA33
// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Purchases.Document;

using System.Environment.Configuration;

tableextension 5005398 "DR Legacy Application Area" extends "Application Area Setup"
{
    fields
    {
        field(5005398; LegacyDeliveryReminders; Boolean)
        {
            Caption = 'Legacy Delivery Reminders';
            DataClassification = SystemMetadata;
#if CLEAN30
            ObsoleteState = Removed;
            ObsoleteTag = '33.0';
#else
            ObsoleteState = Pending;
            ObsoleteTag = '30.0';
#endif
            ObsoleteReason = 'Replaced by the Delivery Reminders app.';
        }
    }
}
#endif
