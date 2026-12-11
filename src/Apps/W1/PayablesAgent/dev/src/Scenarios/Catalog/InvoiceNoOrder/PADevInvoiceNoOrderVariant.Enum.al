// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Agent.PayablesAgent;

/// <summary>
/// The variants of "Invoice from a known vendor (no order)", in order (the first is the default). Value name = variant code.
/// Adding a variant: a codeunit in Variants/ implementing only what differs, a value here, and for a document-side
/// variant the same code in tools/dev-scenarios-pdf-gen/scenarios/invoice_no_order.py.
/// </summary>
enum 133330 "PADev Invoice No Order Variant" implements "PADev Invoice No Order Variant"
{
    Access = Internal;
    Extensible = false;

    value(0; BASE)
    {
        Implementation = "PADev Invoice No Order Variant" = "PADev InvNoOrder Base";
    }
    value(1; "OTHER-VENDOR")
    {
        Implementation = "PADev Invoice No Order Variant" = "PADev InvNoOrder Other Vendor";
    }
}
