// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Agent.PayablesAgent;

/// <summary>
/// The variants of "Utility bill for a one-line order", in order (the first is the default). Value name = variant code.
/// Adding a variant: a codeunit in Variants/ implementing only what differs, a value here, and its document in
/// tools/dev-scenarios-pdf-gen/scenarios/invoice_utility_bill.py.
/// </summary>
enum 133370 "PADev Utility Bill Variant" implements "PADev Utility Bill Variant"
{
    Access = Internal;
    Extensible = false;

    value(0; BASE)
    {
        Implementation = "PADev Utility Bill Variant" = "PADev UtilityBill Base";
    }
    value(1; "TELECOM")
    {
        Implementation = "PADev Utility Bill Variant" = "PADev UtilityBill Telecom";
    }
}
