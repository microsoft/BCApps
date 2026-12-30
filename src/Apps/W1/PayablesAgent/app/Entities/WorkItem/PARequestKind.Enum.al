// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Agent.PayablesAgent;

enum 3347 "PA Request Kind"
{
    Access = Internal;
    Extensible = false;

    value(0; None) { Caption = ' '; }
    value(1; Review) { Caption = 'review'; }
    value(2; Help) { Caption = 'help'; }
    value(3; Permission) { Caption = 'permission'; }
}
