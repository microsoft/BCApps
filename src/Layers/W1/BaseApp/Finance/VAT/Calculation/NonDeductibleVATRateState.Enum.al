// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Finance.VAT.Calculation;

/// <summary>
/// Distinguishes unresolved, defaulted and explicitly supplied non-deductible VAT rates.
/// </summary>
enum 6201 "Non-Deductible VAT Rate State"
{
    Extensible = false;

    value(0; Uninitialized)
    {
        Caption = 'Uninitialized';
    }
    value(1; Automatic)
    {
        Caption = 'Automatic';
    }
    value(2; Explicit)
    {
        Caption = 'Explicit';
    }
}
