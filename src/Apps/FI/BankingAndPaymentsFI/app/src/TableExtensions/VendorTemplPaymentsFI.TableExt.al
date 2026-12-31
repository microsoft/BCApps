// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Purchases.Vendor;


tableextension 13548 "Vendor Templ. Payments FI" extends "Vendor Templ."
{
    fields
    {
        field(13520; "Payment Business Identity Code"; Text[20])
        {
            DataClassification = CustomerContent;
            Caption = 'Business Identity Code';
        }
    }
}
