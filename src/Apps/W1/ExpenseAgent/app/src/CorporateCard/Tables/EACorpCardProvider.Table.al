// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.ExpenseAgent;

using Microsoft.Bank.BankAccount;
using Microsoft.Foundation.NoSeries;
using System.IO;
using System.Threading;

table 7426 "EA Corp Card Provider"
{
    Access = Internal;
    Caption = 'Corp Card Provider';
    DataClassification = CustomerContent;
    LookupPageId = "EA Corp Card Providers";
    DrillDownPageId = "EA Corp Card Providers";
    ReplicateData = false;
    Permissions =
        tabledata "EA Corp Card" = rimd,
        tabledata "EA Corp Card Statement" = rimd,
        tabledata "EA Corp Card Exception" = rimd,
        tabledata "EA Corp Card Trans" = rimd,
        tabledata "EA Corp Card Trans Detail" = rimd,
        tabledata "Data Exch." = rimd,
        tabledata "EA Corp Card Provider" = rimd,
        tabledata "Expense Agent Setup" = rm;

    fields
    {
        field(1; Code; Code[20])
        {
            Caption = 'Code';
            DataClassification = SystemMetadata;
            ToolTip = 'Specifies the code of the corporate card provider.';
        }
        field(2; Description; Text[100])
        {
            Caption = 'Description';
            DataClassification = CustomerContent;
            ToolTip = 'Specifies the description of the corporate card provider.';
        }
        field(3; Enabled; Boolean)
        {
            Caption = 'Enabled';
            DataClassification = SystemMetadata;
            ToolTip = 'Specifies whether the corporate card provider is enabled.';
        }
        field(4; "Feed Type"; Enum "EA Corp Card Feed Type")
        {
            Caption = 'Feed Type';
            DataClassification = SystemMetadata;
            ToolTip = 'Specifies the feed type for the corporate card provider.';
        }
        field(6; "Data Exch Def Code"; Code[20])
        {
            Caption = 'Data Exchange Definition Code';
            DataClassification = SystemMetadata;
            TableRelation = "Data Exch. Def";
            ToolTip = 'Specifies the data exchange definition code for the corporate card provider.';
        }
        field(7; "Data Exch Map Code"; Code[20])
        {
            Caption = 'Data Exchange Mapping Code';
            DataClassification = SystemMetadata;
            ToolTip = 'Specifies the data exchange mapping code for the corporate card provider.';
        }
        field(10; "Import Frequency (Min)"; Integer)
        {
            Caption = 'Import Frequency (Min.)';
            DataClassification = SystemMetadata;
            MinValue = 0;
            ToolTip = 'Specifies the import frequency in minutes for the corporate card provider.';
        }
        field(11; "Last Import DT"; DateTime)
        {
            Caption = 'Last Import Date-Time';
            DataClassification = SystemMetadata;
            Editable = false;
            ToolTip = 'Specifies the date and time of the last import for the corporate card provider.';
        }
        field(12; "Last Statement Entry No."; Integer)
        {
            Caption = 'Last Statement Entry No.';
            DataClassification = SystemMetadata;
            Editable = false;
            ToolTip = 'Specifies the last imported statement entry for the corporate card provider.';
        }
        field(16; "Corp Card Bank Account No."; Code[20])
        {
            Caption = 'Corporate Card Bank Account No.';
            DataClassification = AccountData;
            TableRelation = "Bank Account"."No.";
            ToolTip = 'Specifies the bank account that represents the provider liability and receives corporate card settlement transfers.';

            trigger OnValidate()
            begin
                CheckSettlementAccountsDiffer();
            end;
        }
        field(17; "Payment Bank Account No."; Code[20])
        {
            Caption = 'Payment Bank Account No.';
            DataClassification = AccountData;
            TableRelation = "Bank Account"."No.";
            ToolTip = 'Specifies the real bank account from which settlements for this provider are paid.';

            trigger OnValidate()
            begin
                CheckSettlementAccountsDiffer();
            end;
        }
        field(18; "Short Name"; Text[4])
        {
            Caption = 'Short Name';
            DataClassification = CustomerContent;
            ToolTip = 'Specifies the provider name, up to four characters, shown with the configured card identification digits in card selections.';
        }
        field(19; "No. of Identification Digits"; Enum "EA Corp Card ID Length")
        {
            Caption = 'No. of Identification Digits';
            DataClassification = SystemMetadata;
            ToolTip = 'Specifies whether the last 4, 5, or 6 digits identify cards from this provider. Card identification values cannot exceed this length, and imported suffixes must contain exactly this number of digits.';

            trigger OnValidate()
            begin
                CheckCardIdentificationDigits();
            end;
        }
        field(20; "Corp Card ID No. Series"; Code[20])
        {
            Caption = 'Corp Card ID No. Series';
            DataClassification = SystemMetadata;
            TableRelation = "No. Series";
            ToolTip = 'Specifies the number series used to assign internal corporate card IDs for this provider. Use distinct prefixes for providers with separate number series because card IDs must be unique across all providers.';
        }
    }

    keys
    {
        key(PK; Code)
        {
            Clustered = true;
        }
    }

    trigger OnInsert()
    begin
        if "Short Name" = '' then
            "Short Name" := CopyStr(Code, 1, MaxStrLen("Short Name"));
    end;

    trigger OnModify()
    begin
        if "No. of Identification Digits" <> xRec."No. of Identification Digits" then
            CheckCardIdentificationDigits();
    end;

    trigger OnDelete()
    begin
        if HasRelatedData() then
            if not Confirm(DeleteProviderWithRelatedDataQst, false, Code) then
                Error(DeleteProviderCanceledErr);

        DeleteRelatedData();
    end;

    internal procedure IsFileBasedImport(): Boolean
    begin
        exit("Feed Type" in ["Feed Type"::DataExch, "Feed Type"::CSV, "Feed Type"::XML]);
    end;

    internal procedure GetIdentificationLength(): Integer
    var
        IdentificationLengthErrorInfo: ErrorInfo;
    begin
        case "No. of Identification Digits" of
            "No. of Identification Digits"::"4":
                exit(4);
            "No. of Identification Digits"::"5":
                exit(5);
            "No. of Identification Digits"::"6":
                exit(6);
        end;
        IdentificationLengthErrorInfo.Message := StrSubstNo(InvalidIdentificationLengthErr, "No. of Identification Digits".AsInteger());
        IdentificationLengthErrorInfo.ErrorType := ErrorType::Internal;
        IdentificationLengthErrorInfo.DataClassification := DataClassification::SystemMetadata;
        Error(IdentificationLengthErrorInfo);
    end;

    internal procedure IsValidCardSuffix(CardSuffix: Text): Boolean
    begin
        exit((StrLen(CardSuffix) = GetIdentificationLength()) and (DelChr(CardSuffix, '=', '0123456789') = ''));
    end;

    local procedure CheckCardIdentificationDigits()
    var
        CorpCard: Record "EA Corp Card";
        MaxDigits: Integer;
    begin
        MaxDigits := GetIdentificationLength();
        CorpCard.SetRange("Provider Code", Code);
        CorpCard.SetLoadFields("Card Id", "Provider Code", "Masked Card No.");
        if CorpCard.FindSet() then
            repeat
                CorpCard.CheckMaskedCardNo(MaxDigits);
            until CorpCard.Next() = 0;
    end;

    local procedure CheckSettlementAccountsDiffer()
    begin
        if ("Corp Card Bank Account No." <> '') and
           ("Corp Card Bank Account No." = "Payment Bank Account No.")
        then
            Error(SettlementAccountsMustDifferErr);
    end;

    local procedure HasRelatedData(): Boolean
    var
        CorpCard: Record "EA Corp Card";
        CorpCardSettlement: Record "EA Corp Card Settlement";
        CorpCardStatement: Record "EA Corp Card Statement";
        CorpCardTrans: Record "EA Corp Card Trans";
        DataExch: Record "Data Exch.";
        JobQueueEntry: Record "Job Queue Entry";
    begin
        CorpCard.SetRange("Provider Code", Code);
        if not CorpCard.IsEmpty() then
            exit(true);

        CorpCardSettlement.SetRange("Provider Code", Code);
        if not CorpCardSettlement.IsEmpty() then
            exit(true);

        CorpCardStatement.SetRange("Provider Code", Code);
        if not CorpCardStatement.IsEmpty() then
            exit(true);

        CorpCardTrans.SetRange("Provider Code", Code);
        if not CorpCardTrans.IsEmpty() then
            exit(true);

        DataExch.SetRange("Related Record", RecordId);
        if not DataExch.IsEmpty() then
            exit(true);

        JobQueueEntry.SetRange("Record ID to Process", RecordId);
        exit(not JobQueueEntry.IsEmpty());
    end;

    local procedure DeleteRelatedData()
    var
        CorpCard: Record "EA Corp Card";
        CorpCardSettlement: Record "EA Corp Card Settlement";
        CorpCardStatement: Record "EA Corp Card Statement";
        CorpCardTrans: Record "EA Corp Card Trans";
        DataExch: Record "Data Exch.";
        ExpenseAgentSetup: Record "Expense Agent Setup";
        JobQueueEntry: Record "Job Queue Entry";
    begin
        JobQueueEntry.SetRange("Record ID to Process", RecordId);
        JobQueueEntry.DeleteAll(true);

        if ExpenseAgentSetup.Get() then
            if ExpenseAgentSetup."Corp Card Default Provider" = Code then begin
                ExpenseAgentSetup."Corp Card Default Provider" := '';
                ExpenseAgentSetup.Modify();
            end;

        DataExch.SetRange("Related Record", RecordId);
        DataExch.DeleteAll(true);

        CorpCardSettlement.SetRange("Provider Code", Code);
        CorpCardSettlement.DeleteAll(true);

        CorpCardStatement.SetRange("Provider Code", Code);
        CorpCardStatement.DeleteAll(true);

        CorpCardTrans.SetRange("Provider Code", Code);
        CorpCardTrans.DeleteAll(true);

        CorpCard.SetRange("Provider Code", Code);
        CorpCard.DeleteAll(true);
    end;

    var
        InvalidIdentificationLengthErr: Label 'Unsupported corporate card identification length enum value %1.', Comment = '%1 = identification length enum ordinal';
        DeleteProviderWithRelatedDataQst: Label 'Provider %1 has related corp card data or setup. Do you want to delete the provider and all related records?', Comment = '%1 = Provider code';
        DeleteProviderCanceledErr: Label 'Deletion canceled.';
        SettlementAccountsMustDifferErr: Label 'The corporate card bank account and payment bank account must be different.';
}