// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Agent.PayablesAgent;

enum 3314 "PA Content Type"
{
    Access = Internal;
    Extensible = false;

    value(0; None)
    {
        Caption = 'None';
    }
    value(1; PDF)
    {
        Caption = 'PDF';
    }
}
