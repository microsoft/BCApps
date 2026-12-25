// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Finance.GST.Purchase;

using Microsoft.Finance.GST.Sales;

page 18011 "Purch. Invoice Cancel Dialog"
{
    Caption = 'Cancel e-invoice';
    PageType = StandardDialog;

    layout
    {
        area(Content)
        {
            field("Cancel Reason"; CancelReason)
            {
                ApplicationArea = Basic, Suite;
                Caption = 'Cancel Reason';
                ToolTip = 'Specifies the reason for cancelling the purchase e-invoice.';
            }
        }
    }

    var
        CancelReason: Enum "e-Invoice Cancel Reason";

    procedure GetCancelReason(): Enum "e-Invoice Cancel Reason"
    begin
        exit(CancelReason);
    end;
}
