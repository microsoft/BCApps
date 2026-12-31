// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Agent.PayablesAgent;

table 3311 "PA Waiting Item"
{
    Access = Internal;
    Caption = 'Payables Agent Waiting Item';
    Extensible = false;
    ReplicateData = false;
    DataClassification = CustomerContent;
    InherentEntitlements = RIMDX;
    InherentPermissions = rimX;

    fields
    {
        field(1; "Entry No."; BigInteger)
        {
            Caption = 'Entry No.';
            AutoIncrement = true;
            DataClassification = SystemMetadata;
        }
        field(2; "Source Id"; Guid)
        {
            Caption = 'Source ID';
            DataClassification = SystemMetadata;
        }
        field(3; "Source Type"; Enum "PA Source Type")
        {
            Caption = 'Source Type';
            DataClassification = SystemMetadata;
        }
        field(4; "Source Name"; Text[100])
        {
            Caption = 'Source Name';
        }
        field(5; "Item Id"; Text[2048])
        {
            Caption = 'Item ID';
        }
        field(6; "Item Id Prefix"; Text[64])
        {
            Caption = 'Item ID Prefix';
            Editable = false;
        }
        field(7; "Linked Record"; RecordId)
        {
            Caption = 'Linked Record';
        }
        field(8; "Sender Address"; Text[250])
        {
            Caption = 'Sender Address';
            DataClassification = EndUserIdentifiableInformation;
        }
        field(9; "Sender Name"; Text[250])
        {
            Caption = 'Sender Name';
            DataClassification = EndUserIdentifiableInformation;
        }
        field(10; Subject; Text[250])
        {
            Caption = 'Subject';
        }
        field(11; "Received At"; DateTime)
        {
            Caption = 'Received At';
        }
        field(12; "First Intake At"; DateTime)
        {
            Caption = 'First Intake At';
            DataClassification = SystemMetadata;
        }
        field(13; "Attachment Count"; Integer)
        {
            Caption = 'Attachment Count';
            DataClassification = SystemMetadata;
        }
        field(14; "Preparation State"; Enum "PA Preparation State")
        {
            Caption = 'Preparation State';
            DataClassification = SystemMetadata;
        }
        field(15; "Completed At"; DateTime)
        {
            Caption = 'Completed At';
            DataClassification = SystemMetadata;
        }
        field(16; Attempts; Integer)
        {
            Caption = 'Attempts';
            DataClassification = SystemMetadata;
        }
        field(17; "Last Error"; Text[250])
        {
            Caption = 'Last Error';
        }
        field(18; "Receipt State"; Enum "PA Receipt State")
        {
            Caption = 'Receipt State';
            DataClassification = SystemMetadata;
        }
        field(19; "Last Receipt Error"; Text[250])
        {
            Caption = 'Last Receipt Error';
        }
    }

    keys
    {
        key(PK; "Entry No.")
        {
            Clustered = true;
        }
        key(IdentityLookup; "Source Id", "Item Id Prefix") { }
        key(Receipts; "Source Id", "Receipt State", "Entry No.") { }
        key(Preparation; "Source Id", "Preparation State", "Entry No.") { }
        key(Intake; "Source Id", "First Intake At") { }
        key(Original; "Linked Record") { }
    }

    trigger OnInsert()
    begin
        Rec."Item Id Prefix" := CopyStr(Rec."Item Id", 1, MaxStrLen(Rec."Item Id Prefix"));
    end;

    internal procedure FindByItem(SourceId: Guid; ItemId: Text[2048]): Boolean
    begin
        Rec.Reset();
        Rec.ReadIsolation := IsolationLevel::ReadCommitted;
        Rec.SetRange("Source Id", SourceId);
        Rec.SetRange("Item Id Prefix", CopyStr(ItemId, 1, MaxStrLen(Rec."Item Id Prefix")));
        if Rec.FindSet() then
            repeat
                if SameItemId(Rec."Item Id", ItemId) then
                    exit(true);
            until Rec.Next() = 0;
        exit(false);
    end;

    internal procedure SameItemId(LeftId: Text[2048]; RightId: Text[2048]): Boolean
    var
        Position: Integer;
    begin
        // SQL collation narrows the candidates, but opaque IDs must match by code unit.
        if StrLen(LeftId) <> StrLen(RightId) then
            exit(false);
        for Position := 1 to StrLen(LeftId) do
            if LeftId[Position] <> RightId[Position] then
                exit(false);
        exit(true);
    end;

    internal procedure CopySnapshotTo(var WorkItem: Record "Payables Agent Work Item")
    begin
        WorkItem."Source Id" := Rec."Source Id";
        WorkItem."Source Type" := Rec."Source Type";
        WorkItem."Source Name" := Rec."Source Name";
        WorkItem."Source Item Id" := Rec."Item Id";
        WorkItem."Linked Record" := Rec."Linked Record";
        WorkItem."Sender Address" := Rec."Sender Address";
        WorkItem."Sender Name" := Rec."Sender Name";
        WorkItem.Subject := Rec.Subject;
        WorkItem."Received At" := Rec."Received At";
    end;

    internal procedure MarkPrepared()
    begin
        Rec."Preparation State" := "PA Preparation State"::Done;
        Rec."Completed At" := CurrentDateTime();
        Clear(Rec."Last Error");
        Rec.Modify();
    end;

    internal procedure RecordFailure(Reason: Text; InvalidResult: Boolean)
    begin
        Rec.Attempts += 1;
        Rec."Last Error" := CopyStr(Reason, 1, MaxStrLen(Rec."Last Error"));
        if InvalidResult or (Rec.Attempts >= 3) then
            Rec."Preparation State" := "PA Preparation State"::NeedsAttention;
        Rec.Modify();
    end;
}
