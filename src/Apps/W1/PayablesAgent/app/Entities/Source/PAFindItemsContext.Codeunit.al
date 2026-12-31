// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Agent.PayablesAgent;

codeunit 3303 "PA Find Items Context"
{
    Access = Internal;
    InherentEntitlements = X;
    InherentPermissions = X;

    var
        TempResult: Record "PA Source Result" temporary;
        CurrentSourceId: Guid;
        RetrievalStart: DateTime;
        ItemLimit: Integer;
        Manual: Boolean;
        ReadingMailbox: Boolean;
        NoItemErr: Label 'Add an item before setting its metadata.';

    internal procedure Initialize(SourceId: Guid; StartDate: DateTime; RemainingItemLimit: Integer; ManualRun: Boolean)
    begin
        TempResult.DeleteAll();
        CurrentSourceId := SourceId;
        RetrievalStart := StartDate;
        ItemLimit := RemainingItemLimit;
        Manual := ManualRun;
        ReadingMailbox := false;
    end;

    internal procedure SetReadingMailbox(Reading: Boolean)
    begin
        ReadingMailbox := Reading;
    end;

    internal procedure IsReadingMailbox(): Boolean
    begin
        exit(ReadingMailbox);
    end;

    internal procedure GetSourceId(): Guid
    begin
        exit(CurrentSourceId);
    end;

    internal procedure GetStartDate(): DateTime
    begin
        exit(RetrievalStart);
    end;

    internal procedure GetRemainingItemLimit(): Integer
    begin
        exit(ItemLimit);
    end;

    internal procedure IsManualRun(): Boolean
    begin
        exit(Manual);
    end;

    internal procedure AddItem(ItemId: Text[2048]; LinkedRecord: RecordId)
    begin
        TempResult.Init();
        TempResult.Ordinal := TempResult.Count() + 1;
        TempResult."Item Id" := ItemId;
        TempResult."Linked Record" := LinkedRecord;
        TempResult.Insert();
    end;

    internal procedure SetMetadata(Address: Text; SenderName: Text; Subject: Text; ReceivedAt: DateTime; AttachmentCount: Integer)
    begin
        if not TempResult.FindLast() then
            Error(NoItemErr);
        TempResult."Sender Address" := CopyStr(Address, 1, MaxStrLen(TempResult."Sender Address"));
        TempResult."Sender Name" := CopyStr(SenderName, 1, MaxStrLen(TempResult."Sender Name"));
        TempResult.Subject := CopyStr(Subject, 1, MaxStrLen(TempResult.Subject));
        TempResult."Received At" := ReceivedAt;
        TempResult."Attachment Count" := AttachmentCount;
        TempResult.Modify();
    end;

    internal procedure CopyResults(var Results: Record "PA Source Result" temporary)
    begin
        Clear(Results);
        Results.DeleteAll();
        TempResult.CopyResults(Results);
    end;
}
