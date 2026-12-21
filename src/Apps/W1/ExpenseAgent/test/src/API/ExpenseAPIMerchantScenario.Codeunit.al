// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Test.ExpenseAgent;

using Microsoft.ExpenseAgent;

codeunit 148378 "Expense API Merchant Scenario"
{
    TableNo = Expense;

    trigger OnRun()
    var
        ExpenseAPIPagesTest: Codeunit "Expense API Pages Test";
    begin
        ExpenseAPIPagesTest.VerifyMerchantNameRuleViolationLifecycle(Rec);
    end;
}
