// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Purchases.Vendor;


tableextension 13546 "Vendor Payments FI" extends "Vendor"
{
    fields
    {
        field(13520; "Payment Business Identity Code"; Text[20])
        {
            DataClassification = CustomerContent;
            Caption = 'Business Identity Code';
            OptimizeForTextSearch = true;
        }
    }
}
