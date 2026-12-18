// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Purchases.DeliveryReminders;

using Microsoft.Foundation.ExtendedText;

tableextension 11813 DRExtendedTextHeader extends "Extended Text Header"
{
    fields
    {
        field(11800; "Delivery Reminder DR"; Boolean)
        {
            Caption = 'Delivery Reminder';
            DataClassification = CustomerContent;
        }
    }
}
