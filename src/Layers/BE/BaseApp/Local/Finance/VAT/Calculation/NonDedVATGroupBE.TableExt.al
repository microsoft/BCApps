// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Finance.VAT.Calculation;

tableextension 11311 "Non-Ded. VAT Group BE" extends "Non-Ded. VAT Group"
{
    fields
    {
        field(11301; "VAT Base (Lowered)"; Decimal)
        {
            Caption = 'VAT Base (Lowered)';
            DataClassification = CustomerContent;
        }
    }
}
