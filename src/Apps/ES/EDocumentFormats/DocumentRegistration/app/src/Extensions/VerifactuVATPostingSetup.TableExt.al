// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.EServices.EDocument.Verifactu;

using Microsoft.Finance.VAT.Setup;

tableextension 10778 "Verifactu VAT Posting Setup" extends "VAT Posting Setup"
{
    fields
    {
        field(10778; "Ignore in VeriFactu"; Boolean)
        {
            Caption = 'Ignore in VeriFactu';
            DataClassification = CustomerContent;
            ToolTip = 'Specifies if this VAT posting setup should be ignored in VeriFactu reporting.';
        }
    }
}
