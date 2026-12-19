// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.EServices.EDocument.Verifactu;

using Microsoft.Finance.VAT.Setup;

pageextension 10778 "Verifactu VAT Posting Setup" extends "VAT Posting Setup"
{
    layout
    {
        addafter("Ignore In SII")
        {
            field("Ignore in VeriFactu"; Rec."Ignore in VeriFactu")
            {
                ApplicationArea = Basic, Suite;
            }
        }
    }
}
