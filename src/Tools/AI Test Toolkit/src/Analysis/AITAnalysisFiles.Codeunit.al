// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace System.TestTools.AITestToolkit;

using System.Utilities;

codeunit 149051 "AIT Analysis Files"
{
    Access = Internal;

    procedure Prepare(Request: JsonObject): Dictionary of [Text, Text]
    var
        Manifest: JsonObject;
        Value: JsonToken;
        Location: JsonArray;
        Names: JsonArray;
        Sources: Text;
        Source: Text;
        Name: Text;
        Serialized: Text;
        TotalBytes: Integer;
    begin
        Clear(Files);
        Clear(Pieces);
        Request.WriteTo(Serialized);
        if Utf8Length(Serialized) <= 262144 then begin
            Files.Add('analysis-input.json', Serialized);
            exit(Files);
        end;

        Manifest := Request.Clone().AsObject();
        Sources := 'expected_data,actual_data,steps,agent_instructions,task_text,execution_error';
        foreach Source in Sources.Split(',') do
            if Manifest.Get(Source, Value) then begin
                Manifest.Remove(Source);
                SplitValue(Source, Location, Value);
            end;
        Flush();
        foreach Name in Files.Keys() do begin
            Names.Add(Name);
            TotalBytes += Utf8Length(Files.Get(Name));
        end;
        Manifest.Add('evidence_files', Names);
        Manifest.WriteTo(Serialized);
        if Utf8Length(Serialized) > 262144 then
            Error(ManifestTooLargeErr);
        // Leave headroom for the native acceptance envelope, instructions, and seeded output.
        if TotalBytes + Utf8Length(Serialized) > 1048576 then
            Error(EvidenceTooLargeErr);
        Files.Add('analysis-input.json', Serialized);
        exit(Files);
    end;

    local procedure SplitValue(Source: Text; Location: JsonArray; Value: JsonToken)
    var
        Piece: JsonObject;
        Child: JsonToken;
        ChildLocation: JsonArray;
        Key: Text;
        Serialized: Text;
        Index: Integer;
    begin
        Piece.Add('source', Source);
        Piece.Add('location', Location);
        Piece.Add('value', Value);
        Piece.WriteTo(Serialized);
        if Utf8Length(Serialized) <= 262000 then begin
            Append(Piece);
            exit;
        end;
        if Value.IsObject() then begin
            foreach Key in Value.AsObject().Keys() do begin
                ChildLocation := Location.Clone().AsArray();
                ChildLocation.Add(Key);
                Value.AsObject().Get(Key, Child);
                SplitValue(Source, ChildLocation, Child);
            end;
            exit;
        end;
        if Value.IsArray() then begin
            foreach Child in Value.AsArray() do begin
                ChildLocation := Location.Clone().AsArray();
                ChildLocation.Add(Index);
                SplitValue(Source, ChildLocation, Child);
                Index += 1;
            end;
            exit;
        end;
        Error(ValueTooLargeErr);
    end;

    local procedure Append(Piece: JsonObject)
    var
        Candidate: JsonArray;
        Document: JsonObject;
        Serialized: Text;
    begin
        Candidate := Pieces.Clone().AsArray();
        Candidate.Add(Piece);
        Document.Add('pieces', Candidate);
        Document.WriteTo(Serialized);
        if Utf8Length(Serialized) > 262144 then
            Flush();
        Pieces.Add(Piece);
    end;

    local procedure Flush()
    var
        Document: JsonObject;
        Serialized: Text;
    begin
        if Pieces.Count() = 0 then
            exit;
        if Files.Count() >= 15 then
            Error(TooManyFilesErr);
        Document.Add('pieces', Pieces);
        Document.WriteTo(Serialized);
        Files.Add('evidence-' + Format(Files.Count() + 1, 0, 9) + '.json', Serialized);
        Clear(Pieces);
    end;

    procedure Utf8Length(Value: Text): Integer
    var
        TempBlob: Codeunit "Temp Blob";
        Destination: OutStream;
    begin
        TempBlob.CreateOutStream(Destination, TextEncoding::UTF8);
        Destination.WriteText(Value);
        exit(TempBlob.Length());
    end;

    var
        Files: Dictionary of [Text, Text];
        Pieces: JsonArray;
        ManifestTooLargeErr: Label 'Analysis configuration and omission metadata exceed the native 256 KiB context-file limit.';
        EvidenceTooLargeErr: Label 'Included evidence exceeds the toolkit context budget of 1 MiB. Exclude unnecessary categories or capture a smaller turn. Nothing was silently truncated.';
        ValueTooLargeErr: Label 'An individual analysis value cannot fit within the native 256 KiB context-file limit. Capture a smaller value or exclude its category. Nothing was silently truncated.';
        TooManyFilesErr: Label 'Analysis requires more than the native limit of 16 context files. Exclude unnecessary categories or capture a smaller turn. Nothing was silently truncated.';
}
