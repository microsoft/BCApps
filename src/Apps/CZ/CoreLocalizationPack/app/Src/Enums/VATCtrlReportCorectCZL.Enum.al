// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Finance.VAT.Reporting;

enum 31001 "VAT Ctrl. Report Corect. CZL"
{
    Extensible = true;

    value(0; " ")
    {
    }
    value(1; "Insolvency Proceedings (p.44)")
    {
        Caption = 'Insolvency Proceedings (p.44)';
    }
    value(2; "Bad Receivable (p.46 resp. 74a)")
    {
        Caption = 'Bad Receivable (p.46 resp. 74b)';
    }
    value(3; "Small Bad Receivable (p.46)")
    {
        Caption = 'Small Bad Receivable (p.46)';
    }
    value(4; "Overdue Liability (p.74b)")
    {
        Caption = 'Overdue Liability (p.74b)';
    }
    value(5; "VAT Reg. Change (p.42a resp. 74a)")
    {
        Caption = 'VAT Registration Change (p.42a resp. 74a)';
    }
    value(6; "Bad Rec. VAT Reg. Ch. (p.46fa)")
    {
        Caption = 'Bad Receivable on VAT Registration Change (p.46fa)';
    }
}
