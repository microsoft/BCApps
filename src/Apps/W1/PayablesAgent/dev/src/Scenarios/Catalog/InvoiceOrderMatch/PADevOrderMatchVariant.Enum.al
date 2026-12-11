// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Agent.PayablesAgent;

/// <summary>
/// The variants of "Invoice for a received order", in order (the first is the default). Value name = variant code.
/// Adding a variant: a codeunit in Variants/ implementing only what differs, a value here, and its document in
/// tools/dev-scenarios-pdf-gen/scenarios/invoice_order_match.py.
/// </summary>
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
