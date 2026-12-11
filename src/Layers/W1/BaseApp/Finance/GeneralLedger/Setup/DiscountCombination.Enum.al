// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Finance.GeneralLedger.Setup;

enum 351 "Discount Combination"
{
    Access = Internal;
    Extensible = false;

    value(0; " ")
    {
        Caption = ' ';
    }
    value(1; "Line + Invoice + Payment")
    {
        Caption = 'Line + Invoice + Payment';
    }
    value(2; "Line + Invoice * Payment")
    {
        Caption = 'Line + Invoice * Payment';
    }
    value(3; "Line * Invoice + Payment")
    {
        Caption = 'Line * Invoice + Payment';
    }
    value(4; "Line * Invoice * Payment")
    {
        Caption = 'Line * Invoice * Payment';
    }
}
