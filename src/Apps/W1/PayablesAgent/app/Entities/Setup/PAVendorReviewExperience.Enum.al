// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Agent.PayablesAgent;

enum 3348 "PA Vendor Review Experience"
{
    Access = Internal;
    Extensible = false;

    value(0; Unset)
    {
        Caption = ' ';
    }
    value(1; Review)
    {
        Caption = 'Review';
    }
    value(2; "Continue automatically")
    {
        Caption = 'Continue automatically';
    }
}
