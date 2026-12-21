// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace System.TestTools.AITestToolkit;

table 149043 "AIT Analysis Finding"
{
    Caption = 'AI Analysis Finding';
    DataClassification = CustomerContent;

    fields
    {
        field(1; "Analysis ID"; Guid) { Caption = 'Analysis ID'; TableRelation = "AIT Turn Analysis"; }
        field(2; "Line No."; Integer) { Caption = 'Line No.'; }
        field(3; Name; Text[250]) { Caption = 'Check'; }
        field(4; Result; Enum "AIT Analysis Result") { Caption = 'Result'; }
        field(5; Details; Blob) { Caption = 'Reason, Evidence and Recommendation'; }
    }

    keys
    {
        key(PK; "Analysis ID", "Line No.") { Clustered = true; }
    }

    procedure SetDetails(Value: JsonObject)
    var
        Destination: OutStream;
    begin
        Details.CreateOutStream(Destination, TextEncoding::UTF8);
        Value.WriteTo(Destination);
    end;

    procedure GetDetails() Value: JsonObject
    var
        Source: InStream;
    begin
        CalcFields(Details);
        Details.CreateInStream(Source, TextEncoding::UTF8);
        Value.ReadFrom(Source);
    end;
}
