// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Finance.GeneralLedger.Ledger;

tableextension 13512 "G/L Entry FI" extends "G/L Entry"
{
    keys
    {
        key(FIGLRegister; "Posting Date", "No. Series", "Document No.")
        {
            SumIndexFields = "Debit Amount", "Credit Amount";
        }
    }
}
