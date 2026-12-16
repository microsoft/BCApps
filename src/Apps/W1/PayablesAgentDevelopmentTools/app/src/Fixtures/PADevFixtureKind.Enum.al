// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Agent.PayablesAgent;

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
    value(3; "Purchase Document")
    {
        Implementation = "PADev Fixture Kind" = "PADev Purch. Order Fixture";
    }
    value(4; "Posted Purchase Document")
    {
        Implementation = "PADev Fixture Kind" = "PADev Posted Invoice Fixture";
    }
}
