// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Agent.PayablesAgent;

/// <summary>
/// The variants of "Invoice for services billed before", in order (the first is the default). Value name = variant code.
/// Adding a variant: a codeunit in Variants/ implementing only what differs, a value here, and its document in
/// tools/dev-scenarios-pdf-gen/scenarios/invoice_service_history.py.
/// </summary>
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
