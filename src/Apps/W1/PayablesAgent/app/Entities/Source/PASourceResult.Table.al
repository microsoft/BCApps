// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Agent.PayablesAgent;

table 3312 "PA Source Result"
{
    Caption = 'Payables Agent Source Result';
    Access = Internal;
    TableType = Temporary;
    DataClassification = CustomerContent;
    Extensible = false;
    InherentEntitlements = RIMDX;
    InherentPermissions = RIMDX;

    fields
    {
        field(1; Ordinal; Integer)
        {
            Caption = 'Ordinal';
            DataClassification = SystemMetadata;
        }
        field(2; "Item Id"; Text[2048])
        {
            Caption = 'Item ID';
            DataClassification = CustomerContent;
        }
        field(3; "Linked Record"; RecordId)
        {
            Caption = 'Linked Record';
            DataClassification = CustomerContent;
        }
        field(4; "Sender Address"; Text[250])
        {
            Caption = 'Sender Address';
            DataClassification = CustomerContent;
        }
        field(5; "Sender Name"; Text[250])
        {
            Caption = 'Sender Name';
            DataClassification = CustomerContent;
        }
        field(6; Subject; Text[250])
        {
            Caption = 'Subject';
            DataClassification = CustomerContent;
        }
        field(7; "Received At"; DateTime)
        {
            Caption = 'Received At';
            DataClassification = CustomerContent;
        }
        field(8; "Attachment Count"; Integer)
        {
            Caption = 'Attachment Count';
            DataClassification = SystemMetadata;
        }
        field(9; "File Name"; Text[250])
        {
            Caption = 'File Name';
            DataClassification = CustomerContent;
        }
        field(10; Content; Blob)
        {
            Caption = 'Content';
            DataClassification = CustomerContent;
        }
        field(11; "Rejection Reason"; Text[250])
        {
            Caption = 'Rejection Reason';
            DataClassification = CustomerContent;
        }
        field(12; "Whole Item Rejected"; Boolean)
        {
            Caption = 'Whole Item Rejected';
            DataClassification = SystemMetadata;
        }
    }

    keys
    {
        key(PK; Ordinal)
        {
            Clustered = true;
        }
    }

    internal procedure CopyResults(var Results: Record "PA Source Result" temporary)
    begin
        if Rec.FindSet() then
            repeat
                if Rec.Content.HasValue() then
                    Rec.CalcFields(Content);
                Results := Rec;
                Results.Insert();
            until Rec.Next() = 0;
    end;

    internal procedure GetPdfStream(var PdfStream: InStream)
    begin
        Rec.CalcFields(Content);
        Rec.Content.CreateInStream(PdfStream);
    end;
}
