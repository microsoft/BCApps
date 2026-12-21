// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Peppol.Test;

using Microsoft.Peppol;

enumextension 139235 "PEPPOL Test Format" extends "PEPPOL 3.0 Format"
{
    value(139235; "PEPPOL Test Service")
    {
        Caption = 'PEPPOL Test Service';
        Implementation = "PEPPOL Document Info Provider" = "PEPPOL Test Document Provider",
                         "PEPPOL Posted Document Iterator" = "PEPPOL30 Services Iterator",
                         "PEPPOL30 Validation" = "PEPPOL30 Service Validation";
    }
}
