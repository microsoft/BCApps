// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.ExpenseAgent;

using Microsoft.Finance.Currency;

table 7435 "EA Receipt Req. Check Buffer"
{
    Access = Internal;
    TableType = Temporary;
    Caption = 'Receipt Requirement Check';
    DataClassification = CustomerContent;

    fields
    {
        field(1; Id; Guid)
        {
            Caption = 'Id';
            ToolTip = 'Specifies the identifier of the check.';
        }
        field(2; "Expense User SystemId"; Guid)
        {
            Caption = 'Expense User System Id';
            ToolTip = 'Specifies the expense user the check is made for.';
        }
        field(10; "Expense Category"; Code[20])
        {
            Caption = 'Expense Category';
            ToolTip = 'Specifies the category of the expense.';
            TableRelation = "Expense Category" where(Inactive = const(false));
        }
        field(11; Amount; Decimal)
        {
            Caption = 'Amount';
            ToolTip = 'Specifies the total amount in the expense currency.';
            AutoFormatType = 1;
            AutoFormatExpression = Rec."Currency Code";
        }
        field(12; "Currency Code"; Code[10])
        {
            Caption = 'Currency Code';
            ToolTip = 'Specifies the currency of the amount. Leave blank for the local currency.';
            TableRelation = Currency;
        }
        field(13; "Expense Date"; Date)
        {
            Caption = 'Expense Date';
            ToolTip = 'Specifies the date of the expense, which selects the exchange rate. The work date is used when it is blank.';
        }
        field(20; "Receipt Required"; Boolean)
        {
            Caption = 'Receipt Required';
            ToolTip = 'Specifies whether the expense report cannot be released without a receipt or a current no receipt declaration for this expense.';
        }
    }

    keys
    {
        key(PK; Id)
        {
            Clustered = true;
        }
    }
}
