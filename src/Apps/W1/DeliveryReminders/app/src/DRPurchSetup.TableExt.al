// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Purchases.DeliveryReminders;

using Microsoft.Foundation.NoSeries;
using Microsoft.Purchases.Setup;

tableextension 11812 DRPurchSetup extends "Purchases & Payables Setup"
{
    fields
    {
        field(11800; "Delivery Reminder Nos. DR"; Code[20])
        {
            Caption = 'Delivery Reminder Nos.';
            TableRelation = "No. Series";
            DataClassification = CustomerContent;
        }
        field(11801; "Issued Del. Reminder Nos. DR"; Code[20])
        {
            Caption = 'Issued Delivery Reminder Nos.';
            TableRelation = "No. Series";
            DataClassification = CustomerContent;
        }
        field(11802; "Default Del. Rem. Date DR"; Enum "Purch. Deliv. Rem. Date Type")
        {
            Caption = 'Default Del. Rem. Date Field';
            DataClassification = CustomerContent;
        }
    }
}
