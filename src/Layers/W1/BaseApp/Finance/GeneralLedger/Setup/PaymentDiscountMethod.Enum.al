// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Finance.GeneralLedger.Setup;

enum 350 "Payment Discount Method"
{
    Access = Internal;
    Extensible = false;

    value(0; "Conditional Ledger")
    {
        Caption = 'Conditional (Ledger)';
    }
    value(1; "Conditional Document")
    {
        Caption = 'Conditional (Document/VAT Group)';
    }
    value(2; "Deduct on Invoice Lines")
    {
        Caption = 'Deduct on Invoice Lines';
    }
}
