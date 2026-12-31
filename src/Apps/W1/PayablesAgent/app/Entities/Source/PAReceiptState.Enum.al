// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Agent.PayablesAgent;

enum 3312 "PA Receipt State"
{
    Access = Internal;
    Extensible = false;

    value(0; NotRequired)
    {
        Caption = 'Not required';
    }
    value(1; Pending)
    {
        Caption = 'Pending';
    }
    value(2; Confirmed)
    {
        Caption = 'Confirmed';
    }
    value(3; ManuallyResolved)
    {
        Caption = 'Manually resolved';
    }
}
