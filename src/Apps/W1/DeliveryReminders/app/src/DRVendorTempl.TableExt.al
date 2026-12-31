// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Purchases.DeliveryReminders;

using Microsoft.Purchases.Vendor;


tableextension 11811 DRVendorTempl extends "Vendor Templ."
{
    fields
    {
        field(11800; "Delivery Reminder Terms DR"; Code[10])
        {
            Caption = 'Delivery Reminder Terms';
            TableRelation = "Purch. Deliv. Rem. Term";
            DataClassification = CustomerContent;
        }
    }
}
