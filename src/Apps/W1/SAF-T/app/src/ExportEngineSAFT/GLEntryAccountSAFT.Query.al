// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Finance.AuditFileExport;

using Microsoft.Finance.GeneralLedger.Ledger;

query 5287 "G/L Entry Account SAF-T"
{
    Access = Internal;
    DataAccessIntent = ReadOnly;

    elements
    {
        dataitem(GLEntry; "G/L Entry")
        {
            filter(Document_Type; "Document Type")
            {
            }
            filter(Document_No_; "Document No.")
            {
            }
            filter(Posting_Date; "Posting Date")
            {
            }
            filter(Gen__Posting_Type; "Gen. Posting Type")
            {
            }
            column(G_L_Account_No_; "G/L Account No.")
            {
            }
            column(Gen__Bus__Posting_Group; "Gen. Bus. Posting Group")
            {
            }
            column(Gen__Prod__Posting_Group; "Gen. Prod. Posting Group")
            {
            }
            column(VAT_Bus__Posting_Group; "VAT Bus. Posting Group")
            {
            }
            column(VAT_Prod__Posting_Group; "VAT Prod. Posting Group")
            {
            }
            column(Dimension_Set_ID; "Dimension Set ID")
            {
            }
            column(Amount; Amount)
            {
                Method = Sum;
            }
        }
    }
}
