// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Purchases.DeliveryReminders;

using System.Environment.Configuration;

tableextension 11809 "DR Application Area Setup" extends "Application Area Setup"
{
    fields
    {
        field(11809; DeliveryReminders; Boolean)
        {
            Caption = 'Delivery Reminders';
            DataClassification = SystemMetadata;
        }
    }
}
