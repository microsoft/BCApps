// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Agent.PayablesAgent;

enum 133360 "PADev Order Match Variant" implements "PADev Order Match Variant"
{
    Access = Internal;
    Extensible = false;

    value(0; BASE)
    {
        Implementation = "PADev Order Match Variant" = "PADev OrderMatch Base";
    }
    value(1; "NO-REFERENCE")
    {
        Implementation = "PADev Order Match Variant" = "PADev OrderMatch No Reference";
    }
}
