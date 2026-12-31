// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Agent.PayablesAgent;

using System.Agents;
#if not CLEANSCHEMA33
using System.Email;
#endif
using System.Utilities;

table 3327 "Payables Agent Work Item"
{
    Caption = 'Payables Agent Work Item';
    Access = Internal;
    DataClassification = CustomerContent;
    Extensible = false;
    InherentEntitlements = RIMDX;
    InherentPermissions = RIMDX;
    ReplicateData = false;

    fields
    {
        field(1; "Entry No."; BigInteger)
        {
            Caption = 'Entry No.';
            DataClassification = SystemMetadata;
            AutoIncrement = true;
        }
        field(4; "Agent Task ID"; BigInteger)
        {
            Caption = 'Agent Task ID';
            DataClassification = SystemMetadata;
            TableRelation = "Agent Task".ID;
        }
        field(5; Outcome; RecordId)
        {
            Caption = 'Outcome';
            DataClassification = CustomerContent;
        }
        field(6; "Admission Status"; Enum "PA Work Item Admission Status")
        {
            Caption = 'Admission Status';
            DataClassification = SystemMetadata;
        }
        field(7; "Rejection Reason"; Text[250])
        {
            Caption = 'Rejection Reason';
            DataClassification = SystemMetadata;
        }
        field(8; "Source Id"; Guid)
        {
            Caption = 'Source ID';
            DataClassification = SystemMetadata;
        }
        field(9; "Source Type"; Enum "PA Source Type")
        {
            Caption = 'Source Type';
            DataClassification = SystemMetadata;
        }
        field(10; "Source Name"; Text[100])
        {
            Caption = 'Source Name';
            DataClassification = CustomerContent;
        }
        field(11; "Source Item Id"; Text[2048])
        {
            Caption = 'Source Item ID';
            DataClassification = CustomerContent;
        }
        field(12; "Work Kind"; Enum "PA Work Kind")
        {
            Caption = 'Kind of Work';
            DataClassification = SystemMetadata;
        }
        field(13; "Linked Record"; RecordId)
        {
            Caption = 'Linked Record';
            DataClassification = CustomerContent;
        }
        field(14; "Content Type"; Enum "PA Content Type")
        {
            Caption = 'Content Type';
            DataClassification = SystemMetadata;
        }
        field(15; "Review Policy at Admission"; Enum "PA Email Review Policy")
        {
            Caption = 'Review Policy at Admission';
            DataClassification = SystemMetadata;
            Editable = false;
        }
        field(16; "Finished At"; DateTime)
        {
            Caption = 'Finished At';
            DataClassification = SystemMetadata;
        }
        field(17; "Last Error"; Text[250])
        {
            Caption = 'Last Error';
            DataClassification = CustomerContent;
        }
        field(18; "Sender Address"; Text[250])
        {
            Caption = 'Sender Address';
            DataClassification = CustomerContent;
        }
        field(19; "Sender Name"; Text[250])
        {
            Caption = 'Sender Name';
            DataClassification = CustomerContent;
        }
        field(20; Subject; Text[250])
        {
            Caption = 'Subject';
            DataClassification = CustomerContent;
        }
        field(21; "Received At"; DateTime)
        {
            Caption = 'Received At';
            DataClassification = CustomerContent;
        }
        field(22; "Item Id Prefix"; Text[64])
        {
            Caption = 'Item ID Prefix';
            DataClassification = CustomerContent;
            Editable = false;
        }
        field(23; "File Name"; Text[250])
        {
            Caption = 'File Name';
            DataClassification = CustomerContent;
        }
        field(24; "Admission Blocked"; Boolean)
        {
            Caption = 'Admission Blocked';
            DataClassification = SystemMetadata;
            Editable = false;
        }
#if not CLEANSCHEMA33
        field(25; "Email Inbox Id"; BigInteger)
        {
            Caption = 'Email Inbox Id';
            DataClassification = SystemMetadata;
            TableRelation = "Email Inbox".Id;
            ObsoleteReason = 'Use Linked Record to identify the stored original.';
#if not CLEAN30
            ObsoleteState = Pending;
            ObsoleteTag = '30.0';
#else
            ObsoleteState = Removed;
            ObsoleteTag = '33.0';
#endif
        }
#endif
        field(26; "Conflicting Task ID"; BigInteger)
        {
            Caption = 'Conflicting Task ID';
            DataClassification = SystemMetadata;
            Editable = false;
        }
        field(27; "Admission Attempts"; Integer)
        {
            Caption = 'Admission Attempts';
            DataClassification = SystemMetadata;
            Editable = false;
        }
        field(40; "File Content"; Media)
        {
            Caption = 'File Content';
            DataClassification = CustomerContent;
        }
        field(41; "Extracted Text"; Blob)
        {
            Caption = 'Extracted Text';
            DataClassification = CustomerContent;
        }
    }

    keys
    {
        key(PK; "Entry No.")
        {
            Clustered = true;
        }
        key(AgentTaskID; "Agent Task ID")
        {
        }
        key(ByOutcome; Outcome)
        {
        }
        key(ByLinkedRecord; "Linked Record")
        {
        }
        key(IdentityLookup; "Source Id", "Item Id Prefix")
        {
        }
        key(ByAdmissionStatus; "Admission Status", "Agent Task ID")
        {
        }
        key(AdmissionQueue; "Source Id", "Admission Status", "Admission Blocked", "Agent Task ID", "Entry No.")
        {
        }
    }

    trigger OnInsert()
    begin
        Rec."Item Id Prefix" := CopyStr(Rec."Source Item Id", 1, MaxStrLen(Rec."Item Id Prefix"));
    end;

    var
        NoFileContentErr: Label 'There is no file to show.';

    procedure GetFileContent(var TempBlob: Codeunit "Temp Blob")
    var
        FileOutStream: OutStream;
    begin
        if not Rec."File Content".HasValue() then
            Error(NoFileContentErr);
        TempBlob.CreateOutStream(FileOutStream);
        Rec."File Content".ExportStream(FileOutStream);
    end;

    procedure HasExtractedText(): Boolean
    begin
        Rec.CalcFields("Extracted Text");
        exit(Rec."Extracted Text".HasValue());
    end;

    procedure GetExtractedText() ExtractedText: Text
    var
        TextInStream: InStream;
    begin
        if not HasExtractedText() then
            exit('');
        Rec."Extracted Text".CreateInStream(TextInStream, TextEncoding::UTF8);
        TextInStream.Read(ExtractedText);
    end;

    procedure SetExtractedText(NewExtractedText: Text)
    var
        TextOutStream: OutStream;
    begin
        Clear(Rec."Extracted Text");
        Rec."Extracted Text".CreateOutStream(TextOutStream, TextEncoding::UTF8);
        TextOutStream.WriteText(NewExtractedText);
    end;
}
