// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Purchases.Document;

tableextension 50100 "Service Order Purchase Header" extends "Purchase Header"
{
    fields
    {
        field(50100; "Service Order No."; Code[20])
        {
            Caption = 'Service Order No.';
            DataClassification = CustomerContent;
            ToolTip = 'Specifies the service order number associated with the purchase document.';
        }
    }
}
