// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Agent.PayablesAgent;

using System.Utilities;

codeunit 3304 "PA Get Documents Context"
{
    Access = Internal;
    InherentEntitlements = X;
    InherentPermissions = X;

    var
        TempResult: Record "PA Source Result" temporary;
        Upload: Codeunit "Temp Blob";
        Original: RecordId;
        UploadName: Text;
        CurrentSourceId: Guid;
        CurrentItemId: Text[2048];
        InvalidResult: Boolean;
        NoDocumentsErr: Label 'The source returned no documents or rejection for the whole item.';
        MixedRejectionErr: Label 'A whole-item rejection must be the only result.';
        EmptyPdfErr: Label 'The source returned an empty PDF.';
        MissingReasonErr: Label 'The source must give a reason for a rejection.';

    internal procedure Initialize(SourceId: Guid; ItemId: Text[2048]; LinkedRecord: RecordId)
    begin
        TempResult.DeleteAll();
        InvalidResult := false;
        Clear(Upload);
        Clear(UploadName);
        CurrentSourceId := SourceId;
        CurrentItemId := ItemId;
        Original := LinkedRecord;
    end;

    internal procedure GetSourceId(): Guid
    begin
        exit(CurrentSourceId);
    end;

    internal procedure GetItemId(): Text[2048]
    begin
        exit(CurrentItemId);
    end;

    internal procedure GetLinkedRecord(): RecordId
    begin
        exit(Original);
    end;

    internal procedure SetUpload(FileName: Text; Content: InStream)
    var
        Destination: OutStream;
    begin
        UploadName := FileName;
        Upload.CreateOutStream(Destination);
        CopyStream(Destination, Content);
    end;

    internal procedure GetUpload(var FileName: Text; var Content: InStream)
    begin
        FileName := UploadName;
        Upload.CreateInStream(Content);
    end;

    internal procedure AddPdf(FileName: Text; Content: InStream)
    var
        Destination: OutStream;
    begin
        InitResult(FileName);
        TempResult.Content.CreateOutStream(Destination);
        CopyStream(Destination, Content);
        TempResult.Insert();
    end;

    internal procedure RejectFile(FileName: Text; Reason: Text)
    begin
        AddRejection(FileName, Reason, false);
    end;

    internal procedure Reject(Reason: Text)
    begin
        AddRejection('', Reason, true);
    end;

    internal procedure CopyResults(var Results: Record "PA Source Result" temporary)
    begin
        Clear(Results);
        Results.DeleteAll();
        ValidateResults();
        TempResult.CopyResults(Results);
    end;

    internal procedure HasInvalidResult(): Boolean
    begin
        exit(InvalidResult);
    end;

    local procedure InvalidResultError(Reason: Text)
    begin
        InvalidResult := true;
        Error(Reason);
    end;

    local procedure InitResult(FileName: Text)
    begin
        TempResult.Init();
        TempResult.Ordinal := TempResult.Count() + 1;
        TempResult."File Name" := CopyStr(FileName, 1, MaxStrLen(TempResult."File Name"));
    end;

    local procedure AddRejection(FileName: Text; Reason: Text; WholeItem: Boolean)
    begin
        if Reason.Trim() = '' then
            InvalidResultError(MissingReasonErr);
        InitResult(FileName);
        TempResult."Rejection Reason" := CopyStr(Reason, 1, MaxStrLen(TempResult."Rejection Reason"));
        TempResult."Whole Item Rejected" := WholeItem;
        TempResult.Insert();
    end;

    local procedure ValidateResults()
    var
        HasPdf: Boolean;
    begin
        if TempResult.FindSet() then
            repeat
                if TempResult."Whole Item Rejected" then begin
                    if TempResult.Count() <> 1 then
                        InvalidResultError(MixedRejectionErr);
                    exit;
                end;
                if TempResult."Rejection Reason" = '' then begin
                    if not TempResult.Content.HasValue() then
                        InvalidResultError(EmptyPdfErr);
                    HasPdf := true;
                end;
            until TempResult.Next() = 0;
        if not HasPdf then
            InvalidResultError(NoDocumentsErr);
    end;
}
