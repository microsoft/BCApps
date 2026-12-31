// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Agent.PayablesAgent;

enum 3316 "PA Retention Type"
{
    Access = Internal;
    Extensible = false;

    value(0; "Stored Email") { Caption = 'Stored Email'; }
    value(1; "Work Item Document") { Caption = 'Work Item Document'; }
}
