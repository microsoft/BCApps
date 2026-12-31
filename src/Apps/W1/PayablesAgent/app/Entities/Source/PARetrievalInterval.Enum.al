// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Agent.PayablesAgent;

enum 3308 "PA Retrieval Interval"
{
    Access = Internal;
    Extensible = false;

    value(0; Manual)
    {
        Caption = 'Manual';
    }
    value(1; EveryMinute)
    {
        Caption = 'Every minute';
    }
    value(2; Every15Minutes)
    {
        Caption = 'Every 15 minutes';
    }
    value(3; Hourly)
    {
        Caption = 'Hourly';
    }
    value(4; Daily)
    {
        Caption = 'Daily';
    }
}
