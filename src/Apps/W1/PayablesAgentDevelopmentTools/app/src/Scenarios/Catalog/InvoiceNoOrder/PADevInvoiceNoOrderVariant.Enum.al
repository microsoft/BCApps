// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Agent.PayablesAgent;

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
