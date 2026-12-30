// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.ExpenseAgent;

enum 7438 "EA Corp Card ID Length"
{
    Access = Internal;
    Caption = 'No. of Identification Digits';
    Extensible = false;

    value(0; "4")
    {
        Caption = '4';
    }
    value(1; "5")
    {
        Caption = '5';
    }
    value(2; "6")
    {
        Caption = '6';
    }
}
