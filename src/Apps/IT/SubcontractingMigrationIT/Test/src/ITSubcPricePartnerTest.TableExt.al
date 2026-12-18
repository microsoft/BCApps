// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
#if not CLEAN28
namespace Microsoft.Manufacturing.Subcontracting.Migration.Test;

using Microsoft.Manufacturing.Subcontracting;

tableextension 149960 "IT Subc. Price Partner Test" extends "Subcontractor Price"
{
    fields
    {
        field(149960; "IT Test Partner Value"; Text[50])
        {
            Caption = 'Test Partner Value';
            DataClassification = CustomerContent;
        }
    }
}
#endif
