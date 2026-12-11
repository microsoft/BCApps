// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Agent.PayablesAgent;

/// <summary>
/// The variants of "Credit note for a posted invoice", in order (the first is the default). Value name = variant code.
/// Adding a variant: a codeunit in Variants/ implementing only what differs, a value here, and its document in
/// tools/dev-scenarios-pdf-gen/scenarios/credit_memo_applied.py.
/// </summary>
enum 133380 "PADev Credit Memo Variant" implements "PADev Credit Memo Variant"
{
    Access = Internal;
    Extensible = false;

    value(0; BASE)
    {
        Implementation = "PADev Credit Memo Variant" = "PADev CreditMemo Base";
    }
    value(1; "PRICE-ADJUSTMENT")
    {
        Implementation = "PADev Credit Memo Variant" = "PADev CreditMemo Price Adj.";
    }
}
