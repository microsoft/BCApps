// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Agent.PayablesAgent;

/// <summary>
/// Every kind of record the development tools own, in dependency order (a kind may depend on the ones above it).
/// Prepare removes owned data bottom-up (dependents first). A new fixture kind must be added here.
/// </summary>
enum 133301 "PADev Fixture Kind" implements "PADev Fixture Kind"
{
    Access = Internal;
    Extensible = false;

    value(0; Vendor)
    {
        Implementation = "PADev Fixture Kind" = "PADev Vendor Fixture";
    }
    value(1; Item)
    {
        Implementation = "PADev Fixture Kind" = "PADev Item Fixture";
    }
    value(2; "G/L Account")
    {
        Implementation = "PADev Fixture Kind" = "PADev G/L Account Fixture";
    }
    /// <summary>Open purchase documents (e.g. purchase orders); they use vendors, items and G/L accounts.</summary>
    value(3; "Purchase Document")
    {
        Implementation = "PADev Fixture Kind" = "PADev Purch. Order Fixture";
    }
    /// <summary>Posted purchase documents: the posted invoices that are fixtures, and what posting owned documents produced (e.g. the receipts of a received purchase order).</summary>
    value(4; "Posted Purchase Document")
    {
        Implementation = "PADev Fixture Kind" = "PADev Posted Invoice Fixture";
    }
}
