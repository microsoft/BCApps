// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Agent.PayablesAgent;

enum 3310 "PA Sender Authentication"
{
    Access = Internal;
    Extensible = false;

    value(0; Unverified)
    {
        Caption = 'Unverified';
    }
    value(1; VerifiedExternal)
    {
        Caption = 'Verified external';
    }
    value(2; "Internal")
    {
        Caption = 'Internal';
    }
}
