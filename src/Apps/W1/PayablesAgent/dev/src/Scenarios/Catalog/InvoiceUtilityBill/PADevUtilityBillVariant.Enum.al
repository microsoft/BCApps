// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Agent.PayablesAgent;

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
