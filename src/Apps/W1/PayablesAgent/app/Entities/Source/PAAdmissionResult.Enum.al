// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Agent.PayablesAgent;

enum 3313 "PA Admission Result"
{
    Access = Internal;
    Extensible = false;

    value(0; Accepted)
    {
        Caption = 'Accepted';
    }
    value(1; AlreadyAdmitted)
    {
        Caption = 'Already admitted';
    }
    value(2; Rejected)
    {
        Caption = 'Rejected';
    }
    value(3; RetryLater)
    {
        Caption = 'Retry later';
    }
    value(4; NeedsAttention)
    {
        Caption = 'Needs attention';
    }
}
