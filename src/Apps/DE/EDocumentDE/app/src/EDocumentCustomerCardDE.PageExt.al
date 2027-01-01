// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.eServices.EDocument.Formats;
using Microsoft.Sales.Customer;

pageextension 13914 "E-Document Customer Card DE" extends "Customer Card"
{
    layout
    {
        addafter("Use GLN in Electronic Document")
        {
#pragma warning disable AS0125
            field("E-Invoice Routing No."; Rec."E-Invoice Routing No.")
            {
                ShowMandatory = true;
                ApplicationArea = Basic, Suite;
                ToolTip = 'Specifies the buyer reference (BT-10) for e-documents, for example a cost center or the supplier number at the customer. For public sector customers, this is the Leitweg-ID.';
            }
#pragma warning restore AS0125
            field("Validate Leitweg-ID"; Rec."Validate Leitweg-ID")
            {
                ApplicationArea = Basic, Suite;
                ToolTip = 'Specifies whether the buyer reference must be a valid Leitweg-ID. Turn this on for public sector customers. A customer''s VAT registration number is only optional when the buyer reference is a valid Leitweg-ID.';
            }
        }
    }
}