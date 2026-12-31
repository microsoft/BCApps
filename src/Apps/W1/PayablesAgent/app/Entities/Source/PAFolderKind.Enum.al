// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Agent.PayablesAgent;

enum 3309 "PA Folder Kind"
{
    Access = Internal;
    Extensible = false;

    value(0; Unknown)
    {
        Caption = 'Unknown';
    }
    value(1; Inbox)
    {
        Caption = 'Inbox';
    }
    value(2; NonInbox)
    {
        Caption = 'Non-Inbox';
    }
}
