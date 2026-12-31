// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Agent.PayablesAgent;

enum 3311 "PA Preparation State"
{
    Access = Internal;
    Extensible = false;

    value(0; New)
    {
        Caption = 'New';
    }
    value(1; NeedsAttention)
    {
        Caption = 'Needs attention';
    }
    value(2; Done)
    {
        Caption = 'Done';
    }
}
