// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Agent.PayablesAgent;

using System.Email;

table 3310 "PA Outlook Setup"
{
    Access = Internal;
    Caption = 'Payables Agent Outlook Settings';
    Extensible = false;
    ReplicateData = false;
    InherentEntitlements = RIMDX;
    DataClassification = CustomerContent;

    fields
    {
        field(1; "Source Id"; Guid)
        {
            Caption = 'Source ID';
            DataClassification = SystemMetadata;
            TableRelation = "PA Source Setup".Id;
        }
        field(2; "Email Account Id"; Guid)
        {
            Caption = 'Email Account ID';
            DataClassification = SystemMetadata;
        }
        field(3; "Email Connector"; Enum "Email Connector")
        {
            Caption = 'Email Connector';
            DataClassification = SystemMetadata;
        }
        field(4; "Folder Name"; Text[2048])
        {
            Caption = 'Folder Name';
        }
        field(5; "Folder Id"; Text[2048])
        {
            Caption = 'Folder ID';
        }
        field(6; "Folder Kind"; Enum "PA Folder Kind")
        {
            Caption = 'Folder Kind';
            Editable = false;
        }
        field(7; "Monitoring Consent"; Boolean)
        {
            Caption = 'Monitoring Consent';
        }
        field(8; "Mark Email as Read"; Boolean)
        {
            Caption = 'Mark Email as Read';
            InitValue = true;
        }
        field(9; "Inbox Folder Id"; Text[2048])
        {
            Caption = 'Inbox Folder ID';
            Editable = false;
        }
    }

    keys
    {
        key(PK; "Source Id") { Clustered = true; }
        key(Account; "Email Account Id") { }
    }

    trigger OnInsert()
    begin
        CheckLocation();
    end;

    trigger OnModify()
    begin
        CheckLocation();
    end;

    trigger OnRename()
    begin
        Error(LockedLocationErr);
    end;

    var
        LockedLocationErr: Label 'The location of this source cannot be changed. Create a new source instead.';
        DuplicateLocationErr: Label 'This mailbox and folder are already configured for ''%1''. Edit that source instead.', Comment = '%1 = name of the conflicting source';

    local procedure CheckLocation()
    var
        Setup: Record "Payables Agent Setup";
        Source: Record "PA Source Setup";
        Previous: Record "PA Outlook Setup";
        Other: Record "PA Outlook Setup";
        Identity: Record "PA Waiting Item";
    begin
        // Serialize saves even when neither draft has a location yet.
        Setup.ReadIsolation := IsolationLevel::UpdLock;
        Setup.FindFirst();
        Source.ReadIsolation := IsolationLevel::UpdLock;
        Source.Get(Rec."Source Id");
        Source.TestField(Type, "PA Source Type"::Email);
        Previous.ReadIsolation := IsolationLevel::ReadCommitted;
        if Previous.Get(Rec."Source Id") then
            if (Source."Start Date" <> 0DT) or not IsNullGuid(Source."Run ID") then
                if (Previous."Email Account Id" <> Rec."Email Account Id") or
                   (Previous."Email Connector" <> Rec."Email Connector") or
                   not Identity.SameItemId(Previous."Folder Id", Rec."Folder Id")
                then
                    Error(LockedLocationErr);

        Rec."Folder Kind" := "PA Folder Kind"::Unknown;
        if IsNullGuid(Rec."Email Account Id") then
            exit;
        if Rec."Inbox Folder Id" <> '' then
            if (Rec."Folder Id" = '') or Identity.SameItemId(Rec."Folder Id", Rec."Inbox Folder Id") then
                Rec."Folder Kind" := "PA Folder Kind"::Inbox
            else
                Rec."Folder Kind" := "PA Folder Kind"::NonInbox;

        Other.ReadIsolation := IsolationLevel::ReadCommitted;
        Other.SetRange("Email Account Id", Rec."Email Account Id");
        Other.SetFilter("Source Id", '<>%1', Rec."Source Id");
        if Other.FindSet() then
            repeat
                if Identity.SameItemId(Other.NormalizedFolderId(), Rec.NormalizedFolderId()) then begin
                    Source.Get(Other."Source Id");
                    Error(DuplicateLocationErr, Source.Name);
                end;
            until Other.Next() = 0;
    end;

    internal procedure NormalizedFolderId(): Text[2048]
    begin
        if Rec."Folder Kind" = "PA Folder Kind"::Inbox then
            exit('');
        exit(Rec."Folder Id");
    end;
}
