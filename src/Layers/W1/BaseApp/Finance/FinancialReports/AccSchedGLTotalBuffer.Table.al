// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Finance.FinancialReports;

table 488 "Acc. Sched. G/L Total Buffer"
{
    Access = Internal;
    Caption = 'Account Schedule G/L Total Buffer';
    TableType = Temporary;
    DataClassification = CustomerContent;

    fields
    {
        field(1; "Context No."; Integer)
        {
            Caption = 'Context No.';
            DataClassification = SystemMetadata;
        }
        field(2; "G/L Account No."; Code[20])
        {
            Caption = 'G/L Account No.';
        }
        field(3; Amount; Decimal)
        {
            Caption = 'Amount';
            AutoFormatType = 1;
            AutoFormatExpression = '';
        }
    }

    keys
    {
        key(PK; "Context No.", "G/L Account No.")
        {
            Clustered = true;
        }
    }
}
