// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Agent.PayablesAgent;

enum 3346 "PA Review Experience"
{
    Access = Internal;
    Extensible = false;

    value(0; Review)
    {
        Caption = 'Review';
    }
    value(1; "Continue automatically")
    {
        Caption = 'Continue automatically';
    }
}
