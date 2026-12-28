// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Agent.PayablesAgent;

enum 133302 "PADev Review Policy"
{
    Access = Internal;
    Extensible = false;

    value(0; Normal) { Caption = 'Use normal policy'; }
    value(1; Request) { Caption = 'Request review'; }
    value(2; Skip) { Caption = 'Don''t request review'; }
}
