// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace System.TestTools.AITestToolkit;

table 149042 "AIT Turn Analysis"
{
    Caption = 'AI Turn Analysis';
    DataClassification = CustomerContent;
    LookupPageId = "AIT Turn Analyses";
    DrillDownPageId = "AIT Turn Analyses";

    fields
    {
        field(1; ID; Guid) { Caption = 'Analysis ID'; }
        field(2; "Execution ID"; Guid) { Caption = 'Evaluation Execution ID'; }
        field(3; "Turn No."; Integer) { Caption = 'Turn'; }
        field(4; "Attempt No."; Integer) { Caption = 'Attempt'; }
        field(5; "Log Entry No."; Integer) { Caption = 'Evaluation Log Entry'; TableRelation = "AIT Log Entry"; }
        field(6; Status; Enum "AIT Analysis Status") { Caption = 'Processing Status'; }
        field(7; Result; Enum "AIT Analysis Result") { Caption = 'AI Judgment'; }
        field(8; "Started At"; DateTime) { Caption = 'Started At'; }
        field(9; "Completed At"; DateTime) { Caption = 'Completed At'; }
        field(10; "Duration (ms)"; BigInteger) { Caption = 'Analysis Duration (ms)'; }
        field(11; "Workspace ID"; Guid) { Caption = 'Workspace ID'; }
        field(12; "Message ID"; Guid) { Caption = 'Message ID'; }
        field(13; "Materialization Request ID"; Guid) { Caption = 'Materialization Request ID'; }
        field(14; "Message Request ID"; Guid) { Caption = 'Message Request ID'; }
        field(15; "Reason Summary"; Text[2048]) { Caption = 'Reason Summary'; }
        field(16; "Error Summary"; Text[2048]) { Caption = 'Error Summary'; }
        field(17; "Requested By"; Guid) { Caption = 'Requested By'; DataClassification = EndUserPseudonymousIdentifiers; }
        field(18; "Contract Version"; Integer) { Caption = 'Contract Version'; }
        field(19; "Test Suite Code"; Code[100]) { Caption = 'Evaluation Suite'; }
        field(20; "Run ID"; Guid) { Caption = 'Run ID'; }
        field(21; "Workspace May Be Running"; Boolean) { Caption = 'Workspace May Still Be Running'; }
        field(22; Sensitive; Boolean) { Caption = 'Sensitive'; InitValue = true; }
        field(23; "Latest Attempt"; Integer)
        {
            Caption = 'Latest Attempt';
            FieldClass = FlowField;
            CalcFormula = max("AIT Turn Analysis"."Attempt No." where("Execution ID" = field("Execution ID"), "Turn No." = field("Turn No.")));
            Editable = false;
        }
        field(24; "Latest Completed Attempt"; Integer)
        {
            Caption = 'Latest Completed Attempt';
            FieldClass = FlowField;
            CalcFormula = max("AIT Turn Analysis"."Attempt No." where("Execution ID" = field("Execution ID"), "Turn No." = field("Turn No."), Status = const(Completed)));
            Editable = false;
        }
        field(25; Version; Integer) { Caption = 'Evaluation Version'; }
        field(26; Tag; Text[20]) { Caption = 'Evaluation Tag'; }
        field(27; "Test Method Line No."; Integer) { Caption = 'Evaluation Line'; }
        field(28; "Workspace Deleted"; Boolean) { Caption = 'Workspace Deleted'; }
        field(29; "Prompt Version"; Integer) { Caption = 'Prompt Version'; }
        field(30; Request; Blob) { Caption = 'Included Evidence and Configuration'; }
        field(31; Response; Blob) { Caption = 'Analysis Response'; }
        field(32; Diagnostics; Blob) { Caption = 'Analysis Error Details'; }
    }

    keys
    {
        key(PK; ID) { Clustered = true; }
        key(TurnAttempts; "Execution ID", "Turn No.", "Attempt No.") { Unique = true; }
        key(LogEntry; "Log Entry No.", "Turn No.", "Attempt No.") { }
        key(Suite; "Test Suite Code", "Run ID") { }
    }

    trigger OnDelete()
    var
        Finding: Record "AIT Analysis Finding";
    begin
        if (Status = Status::Running) or "Workspace May Be Running" then
            Error(ActiveAttemptErr);
        Finding.SetRange("Analysis ID", ID);
        Finding.DeleteAll();
    end;

    internal procedure LinkLog(LogEntry: Record "AIT Log Entry")
    begin
        "Log Entry No." := LogEntry."Entry No.";
        "Test Suite Code" := LogEntry."Test Suite Code";
        "Run ID" := LogEntry."Run ID";
        Version := LogEntry.Version;
        Tag := LogEntry.Tag;
        "Test Method Line No." := LogEntry."Test Method Line No.";
        Sensitive := LogEntry.Sensitive;
    end;

    procedure SetRequest(Value: JsonObject)
    var
        Destination: OutStream;
    begin
        Clear(Request);
        Request.CreateOutStream(Destination, TextEncoding::UTF8);
        Value.WriteTo(Destination);
    end;

    procedure GetRequest() Value: JsonObject
    var
        Source: InStream;
    begin
        CalcFields(Request);
        Request.CreateInStream(Source, TextEncoding::UTF8);
        Value.ReadFrom(Source);
    end;

    procedure SetResponse(Value: JsonObject)
    var
        Destination: OutStream;
    begin
        Clear(Response);
        Response.CreateOutStream(Destination, TextEncoding::UTF8);
        Value.WriteTo(Destination);
    end;

    procedure GetResponse() Value: JsonObject
    var
        Source: InStream;
    begin
        CalcFields(Response);
        if not Response.HasValue() then
            exit;
        Response.CreateInStream(Source, TextEncoding::UTF8);
        Value.ReadFrom(Source);
    end;

    internal procedure SetRawResponse(Source: InStream)
    var
        Destination: OutStream;
    begin
        Clear(Response);
        Response.CreateOutStream(Destination, TextEncoding::UTF8);
        CopyStream(Destination, Source);
    end;

    procedure GetRawResponse(): Text
    var
        Source: InStream;
    begin
        CalcFields(Response);
        if not Response.HasValue() then
            exit('');
        Response.CreateInStream(Source, TextEncoding::UTF8);
        exit(ReadText(Source));
    end;

    procedure SetErrorDetails(Value: Text)
    var
        Destination: OutStream;
    begin
        "Error Summary" := CopyStr(Value, 1, MaxStrLen("Error Summary"));
        Clear(Diagnostics);
        Diagnostics.CreateOutStream(Destination, TextEncoding::UTF8);
        Destination.WriteText(Value);
    end;

    procedure GetErrorDetails(): Text
    var
        Source: InStream;
    begin
        CalcFields(Diagnostics);
        if not Diagnostics.HasValue() then
            exit('');
        Diagnostics.CreateInStream(Source, TextEncoding::UTF8);
        exit(ReadText(Source));
    end;

    local procedure ReadText(Source: InStream): Text
    var
        Content: TextBuilder;
        Line: Text;
        FirstLine: Boolean;
    begin
        FirstLine := true;
        while not Source.EOS() do begin
            Source.ReadText(Line);
            if not FirstLine then
                Content.AppendLine('');
            Content.Append(Line);
            FirstLine := false;
        end;
        exit(Content.ToText());
    end;

    var
        ActiveAttemptErr: Label 'Retrieve or cancel the active analysis before deleting its diagnostics.';
}
