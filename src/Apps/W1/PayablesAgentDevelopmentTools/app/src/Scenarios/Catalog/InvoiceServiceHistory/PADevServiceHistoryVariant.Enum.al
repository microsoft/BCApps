// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Agent.PayablesAgent;

enum 133340 "PADev Service History Variant" implements "PADev Service History Variant"
{
    Access = Internal;
    Extensible = false;

    value(0; BASE)
    {
        Implementation = "PADev Service History Variant" = "PADev SvcHistory Base";
    }
    value(1; "REWORDED")
    {
        Implementation = "PADev Service History Variant" = "PADev SvcHistory Reworded";
    }
}
