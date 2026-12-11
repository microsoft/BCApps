// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Finance.FinancialReports;

using Microsoft.Finance.GeneralLedger.Ledger;

query 480 "Acc. Sched. G/L Totals"
{
    Access = Internal;

    elements
    {
        dataitem(GLEntry; "G/L Entry")
        {
            column(GLAccountNo; "G/L Account No.")
            {
            }
            column(Amount; Amount)
            {
                Method = Sum;
            }
            filter(PostingDate; "Posting Date")
            {
            }
            filter(GlobalDimension1; "Global Dimension 1 Code")
            {
            }
            filter(GlobalDimension2; "Global Dimension 2 Code")
            {
            }
            filter(BusinessUnit; "Business Unit Code")
            {
            }
        }
    }
}
