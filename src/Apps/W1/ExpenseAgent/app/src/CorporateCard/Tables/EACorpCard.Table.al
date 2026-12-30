// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.ExpenseAgent;

using Microsoft.Finance.Currency;
using Microsoft.Foundation.NoSeries;

table 7421 "EA Corp Card"
{
    Access = Internal;
    Caption = 'Corp Card';
    DataCaptionFields = "Card Id", Description;
    DataClassification = CustomerContent;
    LookupPageId = "EA Corp Card Cards";
    DrillDownPageId = "EA Corp Card Cards";
    ReplicateData = false;

    fields
    {
        field(1; "Card Id"; Code[50])
        {
            Caption = 'Card Id';
            DataClassification = AccountData;
            ToolTip = 'Specifies the internal Business Central identifier for the card, not its card identification digits. Leave it blank to assign an ID from the provider''s Corp Card ID No. Series. Manual entry must be allowed by the configured number series. Statement files must not contain this identifier.';

            trigger OnValidate()
            begin
                if "Card Id" = xRec."Card Id" then
                    exit;
                CheckManualCardId();
                "No. Series" := '';
            end;
        }
        field(2; "Provider Code"; Code[20])
        {
            Caption = 'Provider Code';
            DataClassification = SystemMetadata;
            TableRelation = "EA Corp Card Provider".Code;
            ToolTip = 'Specifies the provider code for the card.';

            trigger OnValidate()
            begin
                CheckMaskedCardNo();
                CheckNewCardProvider();
            end;
        }
        field(3; "External Card Ref"; Code[50])
        {
            Caption = 'External Card Reference';
            DataClassification = AccountData;
            ToolTip = 'Specifies the external reference for the card.';
        }
        field(4; "Masked Card No."; Text[30])
        {
            Caption = 'Card Identification Digits';
            DataClassification = AccountData;
            ToolTip = 'Specifies the card identification digits. Enter exactly the number of digits configured on the provider, without masking symbols, spaces, or other characters.';

            trigger OnValidate()
            begin
                TestField("Masked Card No.");
                CheckMaskedCardNoDigitsOnly();
                CheckMaskedCardNo();
            end;
        }
        field(5; "Expense User No."; Code[20])
        {
            Caption = 'Expense User No.';
            DataClassification = EndUserPseudonymousIdentifiers;
            TableRelation = "Expense User"."No.";
            ToolTip = 'Specifies the expense user number associated with the card.';
        }
        field(6; "Currency Code"; Code[10])
        {
            Caption = 'Currency Code';
            DataClassification = AccountData;
            TableRelation = Currency.Code;
            ToolTip = 'Specifies the currency code for the card.';
        }
        field(7; Blocked; Boolean)
        {
            Caption = 'Blocked';
            DataClassification = SystemMetadata;
            ToolTip = 'Specifies whether the card is blocked.';
        }
        field(8; "Valid From"; Date)
        {
            Caption = 'Valid From';
            DataClassification = AccountData;
            ToolTip = 'Specifies the date from which the card is valid.';

            trigger OnValidate()
            begin
                CheckValidityDates();
            end;
        }
        field(9; "Valid To"; Date)
        {
            Caption = 'Valid To';
            DataClassification = AccountData;
            ToolTip = 'Specifies the date until which the card is valid.';

            trigger OnValidate()
            begin
                CheckValidityDates();
            end;
        }
        field(11; "Provider Short Name"; Text[4])
        {
            Caption = 'Provider Short Name';
            FieldClass = FlowField;
            CalcFormula = lookup("EA Corp Card Provider"."Short Name" where(Code = field("Provider Code")));
            Editable = false;
            ToolTip = 'Specifies the short name of the corporate card provider.';
        }
        field(12; "Expense User Full Name"; Text[100])
        {
            Caption = 'Expense User Full Name';
            FieldClass = FlowField;
            CalcFormula = lookup("Expense User".Name where("No." = field("Expense User No.")));
            Editable = false;
            ToolTip = 'Specifies the full name of the expense user associated with the card.';
        }
        field(13; Description; Text[100])
        {
            Caption = 'Description';
            DataClassification = CustomerContent;
            ToolTip = 'Specifies a description to distinguish this card from others, such as Travel card or Purchasing card. Defaults to the provider, identification digits, and internal card identifier.';
        }
        field(14; "No. Series"; Code[20])
        {
            Caption = 'No. Series';
            DataClassification = SystemMetadata;
            Editable = false;
            TableRelation = "No. Series";
            ToolTip = 'Specifies the number series used to assign the internal card identifier automatically.';
        }
    }

    keys
    {
        key(PK; "Card Id")
        {
            Clustered = true;
        }
        key(ProviderCardRef; "Provider Code", "External Card Ref")
        {
        }
        key(ExpenseUser; "Expense User No.")
        {
        }
    }

    trigger OnInsert()
    begin
        CheckValidityDates();
        TestField("Masked Card No.");
        CheckMaskedCardNoDigitsOnly();
        CheckMaskedCardNo();
        InitializeCardId();
        InitializeDescription();
    end;

    trigger OnModify()
    var
        StoredCorpCard: Record "EA Corp Card";
    begin
        CheckValidityDates();
        TestField("Masked Card No.");
        // Read the stored value because direct assignments do not reliably populate xRec.
        StoredCorpCard.Get("Card Id");
        if "Masked Card No." <> StoredCorpCard."Masked Card No." then
            CheckMaskedCardNoDigitsOnly();
        CheckMaskedCardNo();
    end;

    trigger OnDelete()
    var
        CorpCardTrans: Record "EA Corp Card Trans";
        Expense: Record Expense;
        ExpenseReportLine: Record "Expense Report Line";
        PostedExpenseReportLine: Record "Posted Expense Report Line";
    begin
        if "Card Id" = '' then
            exit;

        Expense.SetRange("Corporate Card Id", "Card Id");
        if not Expense.IsEmpty() then
            Error(CardHasExpensesErr, "Card Id");
        ExpenseReportLine.SetRange("Corporate Card Id", "Card Id");
        if not ExpenseReportLine.IsEmpty() then
            Error(CardHasExpensesErr, "Card Id");
        PostedExpenseReportLine.SetRange("Corporate Card Id", "Card Id");
        if not PostedExpenseReportLine.IsEmpty() then
            Error(CardHasExpensesErr, "Card Id");
        CorpCardTrans.SetRange("Card Id", "Card Id");
        if not CorpCardTrans.IsEmpty() then
            Error(CardHasTransactionsErr, "Card Id");
    end;

    internal procedure AssistEdit(): Boolean
    var
        CorpCardProvider: Record "EA Corp Card Provider";
        NoSeries: Codeunit "No. Series";
    begin
        TestField("Provider Code");
        CorpCardProvider.Get("Provider Code");
        CorpCardProvider.TestField("Corp Card ID No. Series");
        if NoSeries.LookupRelatedNoSeries(CorpCardProvider."Corp Card ID No. Series", "No. Series", "No. Series") then begin
            AssignNextCardId();
            exit(true);
        end;
    end;

    internal procedure InitializeCardId()
    var
        CorpCardProvider: Record "EA Corp Card Provider";
    begin
        if "Card Id" <> '' then
            exit;

        TestField("Provider Code");
        CorpCardProvider.Get("Provider Code");
        CorpCardProvider.TestField("Corp Card ID No. Series");
        "No. Series" := CorpCardProvider."Corp Card ID No. Series";
        AssignNextCardId();
    end;

    local procedure AssignNextCardId()
    var
        CorpCard: Record "EA Corp Card";
        NoSeries: Codeunit "No. Series";
    begin
        "Card Id" := NoSeries.GetNextNo("No. Series", WorkDate());
        CorpCard.ReadIsolation(IsolationLevel::ReadUncommitted);
        CorpCard.SetLoadFields("Card Id");
        while CorpCard.Get("Card Id") do
            "Card Id" := NoSeries.GetNextNo("No. Series", WorkDate());
    end;

    local procedure CheckValidityDates()
    begin
        if ("Valid From" <> 0D) and ("Valid To" <> 0D) and ("Valid To" < "Valid From") then
            Error(InvalidValidityDatesErr, FieldCaption("Valid To"), FieldCaption("Valid From"));
    end;

    local procedure CheckNewCardProvider()
    var
        CorpCardProvider: Record "EA Corp Card Provider";
        NoSeries: Codeunit "No. Series";
    begin
        if not IsNullGuid(SystemId) then
            exit;
        if "No. Series" = '' then begin
            CheckManualCardId();
            exit;
        end;

        if "Provider Code" <> '' then begin
            CorpCardProvider.Get("Provider Code");
            if NoSeries.IsAutomatic(CorpCardProvider."Corp Card ID No. Series") then
                if NoSeries.AreRelated(CorpCardProvider."Corp Card ID No. Series", "No. Series") then
                    exit;
        end;

        "Card Id" := '';
        "No. Series" := '';
    end;

    local procedure InitializeDescription()
    var
        CorpCardSelectionMgt: Codeunit "EA Corp Card Selection Mgt";
    begin
        if Description <> '' then
            exit;
        CalcFields("Provider Short Name");
        Description := CopyStr(
            StrSubstNo(DefaultCardDescriptionLbl, CorpCardSelectionMgt.GetCardDisplay(Rec, "Provider Short Name"), "Card Id"),
            1, MaxStrLen(Description));
    end;

    local procedure CheckManualCardId()
    var
        CorpCardProvider: Record "EA Corp Card Provider";
        NoSeries: Codeunit "No. Series";
    begin
        if ("Card Id" = '') or ("Provider Code" = '') then
            exit;
        CorpCardProvider.Get("Provider Code");
        NoSeries.TestManual(CorpCardProvider."Corp Card ID No. Series");
    end;

    local procedure CheckMaskedCardNoDigitsOnly()
    begin
        if DelChr("Masked Card No.", '=', '0123456789') <> '' then
            Error(MaskedCardNoDigitsOnlyErr);
    end;

    local procedure CheckMaskedCardNo()
    begin
        if "Masked Card No." = '' then
            exit;
        CheckMaskedCardNo(GetIdentificationLength());
    end;

    internal procedure CheckMaskedCardNo(RequiredDigits: Integer)
    begin
        if StrLen("Masked Card No.") - StrLen(DelChr("Masked Card No.", '=', '0123456789')) <> RequiredDigits then
            Error(MaskedCardNoDigitCountErr, "Card Id", RequiredDigits, "Provider Code");
    end;

    internal procedure GetLastFourDigits(): Text[4]
    begin
        exit(CopyStr(GetTrailingDigits(4), 1, 4));
    end;

    internal procedure GetIdentificationDigits(): Text[6]
    begin
        exit(GetIdentificationDigits(GetIdentificationLength()));
    end;

    internal procedure GetIdentificationDigits(IdentificationLength: Integer): Text[6]
    begin
        exit(GetTrailingDigits(IdentificationLength));
    end;

    internal procedure GetIdentificationLength(): Integer
    var
        CorpCardProvider: Record "EA Corp Card Provider";
    begin
        if "Provider Code" = '' then
            exit(4);
        CorpCardProvider.Get("Provider Code");
        exit(CorpCardProvider.GetIdentificationLength());
    end;

    local procedure GetTrailingDigits(DigitCount: Integer): Text[6]
    var
        CardSuffix: Text;
    begin
        if StrLen("Masked Card No.") < DigitCount then
            exit('');
        CardSuffix := CopyStr("Masked Card No.", StrLen("Masked Card No.") - DigitCount + 1);
        if DelChr(CardSuffix, '=', '0123456789') <> '' then
            exit('');
        exit(CopyStr(CardSuffix, 1, 6));
    end;

    var
        InvalidValidityDatesErr: Label '%1 must not be before %2.', Comment = '%1 = Valid To field caption, %2 = Valid From field caption';
        DefaultCardDescriptionLbl: Label '%1 (%2)', Comment = '%1 = provider short name and card identification digits, %2 = internal card identifier';
        MaskedCardNoDigitsOnlyErr: Label 'Card identification digits must contain only digits, without masking symbols, spaces, or other characters.';
        MaskedCardNoDigitCountErr: Label 'Card identification digits for corporate card %1 must contain exactly %2 digits for provider %3.', Comment = '%1 = internal corporate card identifier, %2 = required number of identification digits, %3 = provider code';
        CardHasTransactionsErr: Label 'Corporate card %1 cannot be deleted because one or more transactions exist.', Comment = '%1 = Card Id';
        CardHasExpensesErr: Label 'Corporate card %1 cannot be deleted because it is referenced by an expense or expense report.', Comment = '%1 = card identifier';
}