// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.HumanResources.Employee;

/// <summary>
/// Specifies the type of the employee's bank account. Determines the ACH transaction code used for electronic payments.
/// </summary>
enum 10090 "Employee Bank Account Type"
{
    Extensible = true;

    value(0; Checking)
    {
        Caption = 'Checking';
    }
    value(1; Savings)
    {
        Caption = 'Savings';
    }
}
