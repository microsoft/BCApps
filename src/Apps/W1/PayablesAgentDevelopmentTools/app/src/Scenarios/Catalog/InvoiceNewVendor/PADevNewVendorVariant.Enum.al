// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Agent.PayablesAgent;

enum 133350 "PADev New Vendor Variant" implements "PADev New Vendor Variant"
{
    Access = Internal;
    Extensible = false;

    value(0; BASE)
    {
        Implementation = "PADev New Vendor Variant" = "PADev NewVendor Base";
    }
    value(1; "OTHER-VENDOR")
    {
        Implementation = "PADev New Vendor Variant" = "PADev NewVendor Other Vendor";
    }
}
