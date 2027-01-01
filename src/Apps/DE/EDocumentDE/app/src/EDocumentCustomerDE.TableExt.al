// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.eServices.EDocument.Formats;
using Microsoft.Sales.Customer;

tableextension 13914 "E-Document Customer DE" extends Customer
{
    fields
    {
#pragma warning disable AS0125
        field(13914; "E-Invoice Routing No."; Text[50])
        {
            Caption = 'Buyer Reference / Leitweg-ID';
            DataClassification = CustomerContent;

            trigger OnValidate()
            begin
                ValidateLeitwegIDFormat();
            end;
        }
#pragma warning restore AS0125
        field(13915; "Validate Leitweg-ID"; Boolean)
        {
            Caption = 'Validate Leitweg-ID';
            DataClassification = CustomerContent;

            trigger OnValidate()
            begin
                ValidateLeitwegIDFormat();
            end;
        }
    }

    local procedure ValidateLeitwegIDFormat()
    var
        EDocDEHelper: Codeunit "E-Document DE Helper";
    begin
        if Rec."Validate Leitweg-ID" then
            EDocDEHelper.ValidateRoutingNo(Rec."E-Invoice Routing No.");
    end;
}
