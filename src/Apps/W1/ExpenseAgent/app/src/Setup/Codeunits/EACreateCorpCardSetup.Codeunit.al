namespace Microsoft.ExpenseAgent;

using Microsoft.Bank.BankAccount;
using Microsoft.Bank.Ledger;
using Microsoft.Bank.Setup;
using Microsoft.Finance.Currency;
using Microsoft.Finance.GeneralLedger.Account;
using Microsoft.Foundation.NoSeries;
using System.Environment;
using System.IO;
using System.Utilities;

codeunit 7442 "EA Create Corp Card Setup"
{
    Access = Internal;
    InherentEntitlements = X;
    InherentPermissions = X;
    Permissions =
        tabledata "Expense Agent Setup" = rim,
        tabledata "Expense User" = r,
        tabledata "Data Exch. Def" = rimd,
        tabledata "Data Exch. Line Def" = rimd,
        tabledata "Data Exch. Column Def" = rimd,
        tabledata "Data Exch. Mapping" = rimd,
        tabledata "Data Exch. Field Mapping" = rimd,
        tabledata "Bank Account" = rim,
        tabledata "Bank Account Ledger Entry" = r,
        tabledata "Bank Account Posting Group" = rim,
        tabledata "EA Corp Card" = rimd,
        tabledata "EA Corp Card Provider" = rimd,
        tabledata "EA Corp Card Settlement" = rimd,
        tabledata "EA Corp Card Settlement Line" = rimd,
        tabledata "EA Corp Card Statement" = rimd,
        tabledata "EA Corp Card Trans" = rm,
        tabledata Expense = rm,
        tabledata "Expense Category" = rm,
        tabledata "Expense Report Header" = rimd,
        tabledata "No. Series" = rim,
        tabledata "No. Series Line" = rim,
        tabledata "G/L Account" = rim;

    internal procedure CreateDefaults()
    var
        CorpCardProvider: Record "EA Corp Card Provider";
        CorpCardMCCMgt: Codeunit "EA Corp Card MCC Mgt";
        CreateExpenseAgentSetup: Codeunit "Create Expense Agent Setup";
        CreateExpenseCategories: Codeunit "Create Expense Categories";
        SampleCardIds: List of [Code[50]];
    begin
        CreateExpenseAgentSetup.CreateDefaultPaymentMethods();
        CreateExpenseCategories.InsertAccountingDefaults();
        EnsureCorpCardBankAccount();
        EnsureCorpCardProviders();

        CorpCardProvider.SetFilter(Code, '%1|%2', CorpCardCsvProviderCodeTok, CorpCardXmlProviderCodeTok);
        if CorpCardProvider.FindSet() then
            repeat
                EnsureDataExchangeForProvider(CorpCardProvider);
                EnsureSampleCardNoSeries(CorpCardProvider);
            until CorpCardProvider.Next() = 0;

        if IsSampleCreationAllowed() then
            EnsureDefaultCorpCardLinks(CorpCardCsvProviderCodeTok, SampleCardIds);
        EnsureCorpCardSetup(CorpCardCsvProviderCodeTok);
        CorpCardMCCMgt.InitializeDefaultMCCMappings();
        EnsureCorpCardExpenseCategoryPostingGroups();
    end;

    internal procedure IsSampleCreationAllowed(): Boolean
    var
        Company: Record Company;
    begin
        Company.Get(CompanyName());
        exit(Company."Evaluation Company");
    end;

    local procedure EnsureCorpCardExpenseCategoryPostingGroups()
    var
        CorpCardMCCMap: Record "EA Corp Card MCC Map";
        ExpenseCategory: Record "Expense Category";
        TempExpenseCategory: Record "Expense Category" temporary;
        CreateExpenseCategories: Codeunit "Create Expense Categories";
    begin
        CreateExpenseCategories.BuildCategorySeeds(TempExpenseCategory);
        if CorpCardMCCMap.FindSet() then
            repeat
                if ExpenseCategory.Get(CorpCardMCCMap."Expense Category") and
                   (ExpenseCategory."Posting Group" = '') and
                   TempExpenseCategory.Get(ExpenseCategory.Code)
                then begin
                    ExpenseCategory.Validate("Posting Group", TempExpenseCategory."Posting Group");
                    ExpenseCategory.Modify(true);
                end;
            until CorpCardMCCMap.Next() = 0;
    end;

    internal procedure CreateSampleScenario(ProviderCode: Code[20])
    begin
        CreateSampleScenario(ProviderCode, '');
    end;

    internal procedure CreateSampleScenario(ProviderCode: Code[20]; PaymentBankAccountNo: Code[20])
    var
        CorpCardProvider: Record "EA Corp Card Provider";
        FirstCorpCardStatement: Record "EA Corp Card Statement";
        SecondCorpCardStatement: Record "EA Corp Card Statement";
        CorpCardStatementMgt: Codeunit "EA Corp Card Statement Mgt";
    begin
        ImportSampleStatements(ProviderCode, FirstCorpCardStatement, SecondCorpCardStatement);
        CorpCardStatementMgt.ValidateStatement(FirstCorpCardStatement);
        CorpCardStatementMgt.ValidateStatement(SecondCorpCardStatement);
        CorpCardProvider.Get(ProviderCode);
        if PaymentBankAccountNo = '' then
            PaymentBankAccountNo := CorpCardProvider."Payment Bank Account No.";
        if PaymentBankAccountNo = '' then
            PaymentBankAccountNo := FindLcyPaymentBankAccount(CorpCardProvider."Corp Card Bank Account No.");
        ConfigureSampleProviderSettlementAccounts(CorpCardProvider, PaymentBankAccountNo);
        CreateAndPostSampleExpenseReports(FirstCorpCardStatement);
        CreateAndPostSampleExpenseReports(SecondCorpCardStatement);
        CreateAndPostSampleSettlement(CorpCardProvider.Code, FirstCorpCardStatement, 1);
        CreateAndPostSampleSettlement(CorpCardProvider.Code, SecondCorpCardStatement, 2);
    end;

    internal procedure ImportSampleStatements(ProviderCode: Code[20]; var FirstCorpCardStatement: Record "EA Corp Card Statement"; var SecondCorpCardStatement: Record "EA Corp Card Statement")
    var
        CorpCardProvider: Record "EA Corp Card Provider";
        CorpCardTrans: Record "EA Corp Card Trans";
        ExpenseAgentSetup: Record "Expense Agent Setup";
        CorpCardMCCMgt: Codeunit "EA Corp Card MCC Mgt";
        CorpCardImportOrch: Codeunit "EA Corp Card Import Orch";
        CreateExpenseAgentSetup: Codeunit "Create Expense Agent Setup";
        CreateExpenseCategories: Codeunit "Create Expense Categories";
        TempBlob: Codeunit "Temp Blob";
        SampleCardIds: List of [Code[50]];
        SourceInStream: InStream;
        SourceOutStream: OutStream;
        SourceFileName: Text;
        PeriodEndDate: Date;
        PeriodStartDate: Date;
        IsXml: Boolean;
    begin
        if not IsSampleCreationAllowed() then
            Error(SamplesRequireEvaluationCompanyErr);

        CorpCardProvider.Get(ProviderCode);
        CorpCardProvider.TestField(Enabled, true);
        if not CorpCardProvider.IsFileBasedImport() then
            Error(SampleFeedTypeNotSupportedErr, CorpCardProvider."Feed Type");
        CorpCardTrans.SetRange("Provider Code", ProviderCode);
        CorpCardTrans.SetRange("Provider Trans Id", CorpCardSampleFirstTransIdTok);
        if not CorpCardTrans.IsEmpty() then
            Error(SampleScenarioAlreadyExistsErr, ProviderCode);

        CreateExpenseAgentSetup.CreateDefaultPaymentMethods();
        CreateExpenseCategories.InsertAccountingDefaults();
        EnsureCorpCardBankAccount();
        EnsureDataExchangeForProvider(CorpCardProvider);
        EnsureSampleCardNoSeries(CorpCardProvider);
        EnsureDefaultCorpCardLinks(ProviderCode, SampleCardIds);
        EnsureCorpCardSetup(ProviderCode);
        CorpCardMCCMgt.InitializeDefaultMCCMappings();
        EnsureCorpCardExpenseCategoryPostingGroups();

        ExpenseAgentSetup.Get();
        ExpenseAgentSetup.Validate("Require Corporate Card", true);
        ExpenseAgentSetup.Modify(true);

        IsXml := IsXmlFeedType(CorpCardProvider."Feed Type") or IsXmlDefinitionCode(CorpCardProvider."Data Exch Def Code");
        GetSampleExchangeRatePeriod(PeriodStartDate, PeriodEndDate);
        TempBlob.CreateOutStream(SourceOutStream, TextEncoding::UTF8);
        if IsXml then begin
            SourceOutStream.WriteText(BuildXmlSamplePayload(ProviderCode, PeriodStartDate, PeriodEndDate));
            SourceFileName := CorpCardXmlSampleFileNameTok;
        end else begin
            SourceOutStream.WriteText(BuildCsvSamplePayload(ProviderCode, PeriodStartDate, PeriodEndDate));
            SourceFileName := CorpCardCsvSampleFileNameTok;
        end;
        Clear(SourceOutStream);
        TempBlob.CreateInStream(SourceInStream, TextEncoding::UTF8);
        CorpCardImportOrch.RunFileImport(CorpCardProvider, SourceInStream, SourceFileName);

        CorpCardProvider.Get(CorpCardProvider.Code);
        FirstCorpCardStatement.Get(CorpCardProvider."Last Statement Entry No.");
        FirstCorpCardStatement.TestField(Status, FirstCorpCardStatement.Status::Imported);
        if FirstCorpCardStatement.Imported <> GetCorpCardSampleTransactionCount() then
            Error(SampleImportCountErr, GetCorpCardSampleTransactionCount(), FirstCorpCardStatement.Imported);

        SplitSampleStatement(FirstCorpCardStatement, SecondCorpCardStatement, SampleCardIds);
        CompleteSampleStatement(FirstCorpCardStatement, 1);
        CompleteSampleStatement(SecondCorpCardStatement, 2);
    end;

    local procedure SplitSampleStatement(var FirstCorpCardStatement: Record "EA Corp Card Statement"; var SecondCorpCardStatement: Record "EA Corp Card Statement"; SampleCardIds: List of [Code[50]])
    var
        CorpCardTrans: Record "EA Corp Card Trans";
    begin
        Clear(SecondCorpCardStatement);
        SecondCorpCardStatement.Init();
        SecondCorpCardStatement."Provider Code" := FirstCorpCardStatement."Provider Code";
        SecondCorpCardStatement."Started DT" := FirstCorpCardStatement."Started DT";
        SecondCorpCardStatement."Ended DT" := FirstCorpCardStatement."Ended DT";
        SecondCorpCardStatement."Source Ref" := FirstCorpCardStatement."Source Ref";
        SecondCorpCardStatement.Status := SecondCorpCardStatement.Status::Imported;
        SecondCorpCardStatement."Data Exch Entry No." := FirstCorpCardStatement."Data Exch Entry No.";
        SecondCorpCardStatement."Source File Name" := FirstCorpCardStatement."Source File Name";
        SecondCorpCardStatement."Source Payload Hash" := FirstCorpCardStatement."Source Payload Hash";
        SecondCorpCardStatement.Insert(true);

        CorpCardTrans.SetRange("Statement Entry No.", FirstCorpCardStatement."Statement Entry No.");
        CorpCardTrans.SetFilter(
            "Card Id", '%1|%2|%3',
            SampleCardIds.Get(4), SampleCardIds.Get(5), SampleCardIds.Get(6));
        if CorpCardTrans.FindSet(true) then
            repeat
                CorpCardTrans."Statement Entry No." := SecondCorpCardStatement."Statement Entry No.";
                CorpCardTrans.Modify(true);
            until CorpCardTrans.Next() = 0;

        CorpCardTrans.Reset();
        CorpCardTrans.SetRange("Statement Entry No.", FirstCorpCardStatement."Statement Entry No.");
        FirstCorpCardStatement.Imported := CorpCardTrans.Count();
        FirstCorpCardStatement.Modify(true);

        CorpCardTrans.SetRange("Statement Entry No.", SecondCorpCardStatement."Statement Entry No.");
        SecondCorpCardStatement.Imported := CorpCardTrans.Count();
        SecondCorpCardStatement.Modify(true);
    end;

    local procedure CreateAndPostSampleSettlement(ProviderCode: Code[20]; CorpCardStatement: Record "EA Corp Card Statement"; SettlementSequenceNo: Integer)
    var
        CorpCardSettlement: Record "EA Corp Card Settlement";
        CorpCardSettlementLine: Record "EA Corp Card Settlement Line";
        CorpCardSettlementMgt: Codeunit "EA Corp Card Settlement Mgt";
    begin
        CorpCardSettlement.Init();
        CorpCardSettlement.Validate("Provider Code", ProviderCode);
        CorpCardSettlement.Validate("Settlement No.", BuildSampleDocumentNo(ProviderCode, SettlementSequenceNo, true));
        CorpCardSettlement.Validate("Settlement Date", WorkDate());
        CorpCardSettlement.Validate("Currency Code", '');
        CorpCardSettlement.Validate("Settlement Amount", CorpCardStatement.GetTotalInCurrency(''));
        CorpCardSettlement.Insert(true);

        CorpCardSettlementLine.Init();
        CorpCardSettlementLine."Settlement Entry No." := CorpCardSettlement."Settlement Entry No.";
        CorpCardSettlementLine."Line No." := 10000;
        CorpCardSettlementLine.Validate("Statement Entry No.", CorpCardStatement."Statement Entry No.");
        CorpCardSettlementLine.Insert(true);

        CorpCardSettlementMgt.SetReadyToPost(CorpCardSettlement);
        CorpCardSettlementMgt.PostSettlement(CorpCardSettlement);
    end;

    local procedure EnsureCorpCardBankAccount()
    var
        BankAccount: Record "Bank Account";
        BankExportImportSetup: Record "Bank Export/Import Setup";
        NoSeries: Record "No. Series";
        IsModified: Boolean;
    begin
        EnsureCorpCardBankAccountPostingGroup();

        if not BankAccount.Get(CorpCardBankAccountTok) then begin
            BankAccount.Init();
            BankAccount.Validate("No.", CorpCardBankAccountTok);
            BankAccount.Validate(Name, CorpCardBankAccountNameLbl);
            BankAccount."Bank Account No." := CorpCardBankAccountNoTok;
            if NoSeries.Get(PaymentReconciliationNoSeriesTok) then
                BankAccount."Pmt. Rec. No. Series" := NoSeries.Code;
            if BankExportImportSetup.Get(SepaCamtImportFormatTok) then
                BankAccount."Bank Statement Import Format" := BankExportImportSetup.Code;
            BankAccount.Insert(true);
            BankAccount.Validate("Bank Acc. Posting Group", CorpCardBankAccountPostingGroupTok);
            BankAccount.Modify(true);
            exit;
        end;

        if BankAccount."Bank Acc. Posting Group" <> CorpCardBankAccountPostingGroupTok then begin
            BankAccount.Validate("Bank Acc. Posting Group", CorpCardBankAccountPostingGroupTok);
            IsModified := true;
        end;
        if IsModified then
            BankAccount.Modify(true);
    end;

    internal procedure EnsureCorpCardBankAccountPostingGroup(): Code[20]
    var
        BankAccountPostingGroup: Record "Bank Account Posting Group";
        GLAccount: Record "G/L Account";
    begin
        if not GLAccount.Get(CorpCardGLAccountTok) then begin
            GLAccount.Init();
            GLAccount."No." := CorpCardGLAccountTok;
            GLAccount.Validate(Name, CorpCardGLAccountNameLbl);
            GLAccount.Validate("Income/Balance", GLAccount."Income/Balance"::"Balance Sheet");
            GLAccount.Validate("Account Category", GLAccount."Account Category"::Assets);
            GLAccount.Validate("Account Type", GLAccount."Account Type"::Posting);
            GLAccount.Validate("Direct Posting", false);
            GLAccount.Validate("Reconciliation Account", true);
            GLAccount.Insert(true);
        end else begin
            GLAccount.TestField("Account Type", GLAccount."Account Type"::Posting);
            GLAccount.TestField("Income/Balance", GLAccount."Income/Balance"::"Balance Sheet");
        end;

        if not BankAccountPostingGroup.Get(CorpCardBankAccountPostingGroupTok) then begin
            BankAccountPostingGroup.Init();
            BankAccountPostingGroup.Validate(Code, CorpCardBankAccountPostingGroupTok);
            BankAccountPostingGroup.Validate("G/L Account No.", GLAccount."No.");
            BankAccountPostingGroup.Insert(true);
        end else
            BankAccountPostingGroup.TestField("G/L Account No.", GLAccount."No.");

        exit(BankAccountPostingGroup.Code);
    end;

    internal procedure EnsureDataExchangeForProvider(var CorpCardProvider: Record "EA Corp Card Provider")
    var
        IsXmlDefinition: Boolean;
        IsManagedDefaultProvider: Boolean;
    begin
        EnsureProviderDefaults(CorpCardProvider);
        IsXmlDefinition := IsXmlDefinitionCode(CorpCardProvider."Data Exch Def Code") or IsXmlFeedType(CorpCardProvider."Feed Type");
        IsManagedDefaultProvider := IsManagedProviderCode(CorpCardProvider.Code);

        EnsureDataExchDefinition(CorpCardProvider."Data Exch Def Code", IsXmlDefinition);
        if IsManagedDefaultProvider then begin
            EnsureDataExchLineAndColumns(CorpCardProvider."Data Exch Def Code", CorpCardProvider."Data Exch Map Code", IsXmlDefinition);
            EnsureDataExchMapping(CorpCardProvider."Data Exch Def Code", CorpCardProvider."Data Exch Map Code");
            EnsureFieldMappings(CorpCardProvider."Data Exch Def Code", CorpCardProvider."Data Exch Map Code");
        end;

        // Seed all predefined setups so admins can switch source formats without manual rebuild.
        if IsManagedDefaultProvider then begin
            EnsureDataExchDefinition(CorpCardCsvDataExchDefCodeTok, false);
            EnsureDataExchLineAndColumns(CorpCardCsvDataExchDefCodeTok, CorpCardCsvDataExchLineCodeTok, false);
            EnsureDataExchMapping(CorpCardCsvDataExchDefCodeTok, CorpCardCsvDataExchLineCodeTok);
            EnsureFieldMappings(CorpCardCsvDataExchDefCodeTok, CorpCardCsvDataExchLineCodeTok);

            EnsureDataExchDefinition(CorpCardXmlDataExchDefCodeTok, true);
            EnsureDataExchLineAndColumns(CorpCardXmlDataExchDefCodeTok, CorpCardXmlDataExchLineCodeTok, true);
            EnsureDataExchMapping(CorpCardXmlDataExchDefCodeTok, CorpCardXmlDataExchLineCodeTok);
            EnsureFieldMappings(CorpCardXmlDataExchDefCodeTok, CorpCardXmlDataExchLineCodeTok);
        end;
    end;

    local procedure EnsureSampleCardNoSeries(var CorpCardProvider: Record "EA Corp Card Provider")
    var
        CreateExpenseNoSeries: Codeunit "Create Expense No. Series";
        StartingNo: Code[20];
        EndingNo: Code[20];
    begin
        if CorpCardProvider."Corp Card ID No. Series" <> '' then
            exit;

        if CorpCardProvider.Code = CorpCardCsvProviderCodeTok then begin
            StartingNo := CopyStr(BuildLegacyProviderSampleCardId(CorpCardProvider.Code, 1), 1, MaxStrLen(StartingNo));
            EndingNo := CopyStr(BuildLegacyProviderSampleCardId(CorpCardProvider.Code, 9999), 1, MaxStrLen(EndingNo));
        end else begin
            StartingNo := CopyStr(CopyStr(CorpCardProvider.Code, 1, 15) + '-0001', 1, MaxStrLen(StartingNo));
            EndingNo := CopyStr(CopyStr(CorpCardProvider.Code, 1, 15) + '-9999', 1, MaxStrLen(EndingNo));
        end;

        CreateExpenseNoSeries.InsertNoSeries(
            CorpCardProvider.Code, CopyStr(StrSubstNo(CorpCardIDNoSeriesDescriptionLbl, CorpCardProvider.Code), 1, 100),
            StartingNo, EndingNo, '', '', 1, Enum::"No. Series Implementation"::Normal, true);
        CorpCardProvider.Validate("Corp Card ID No. Series", CorpCardProvider.Code);
        CorpCardProvider.Modify(true);
    end;

    local procedure EnsureDefaultCorpCardLinks(ProviderCode: Code[20]; var SampleCardIds: List of [Code[50]])
    var
        CorpCard: Record "EA Corp Card";
        ExpenseUser: Record "Expense User";
        SequenceNo: Integer;
    begin
        Clear(SampleCardIds);
        if not ExpenseUser.FindSet() then
            exit;

        repeat
            SequenceNo += 1;
            EnsureDemoCorpCard(
                CorpCard, SequenceNo,
                ProviderCode, ExpenseUser."No.");
            SampleCardIds.Add(CorpCard."Card Id");
        until (ExpenseUser.Next() = 0) or (SequenceNo = 8);
    end;

    local procedure EnsureDemoCorpCard(var CorpCard: Record "EA Corp Card"; CardSequenceNo: Integer; ProviderCode: Code[20]; ExpenseUserNo: Code[20])
    var
        SampleCardRef: Code[50];
        ExistingCardFound: Boolean;
    begin
        SampleCardRef := CopyStr(CorpCardSampleRefPrefixTok + PadNumberLeft(CardSequenceNo, 4), 1, MaxStrLen(SampleCardRef));
        CorpCard.Reset();
        CorpCard.SetRange("Provider Code", ProviderCode);
        CorpCard.SetRange("External Card Ref", SampleCardRef);
        ExistingCardFound := CorpCard.FindFirst();
        if ExistingCardFound then begin
            if CorpCard.Count() > 1 then
                if not CorpCard.Get(BuildLegacyProviderSampleCardId(ProviderCode, CardSequenceNo)) or
                   (CorpCard."Provider Code" <> ProviderCode) or (CorpCard."External Card Ref" <> SampleCardRef)
                then
                    Error(SampleCardReferenceAmbiguousErr, SampleCardRef, ProviderCode);
        end else begin
            CorpCard.Reset();
            ExistingCardFound := CorpCard.Get(BuildLegacyProviderSampleCardId(ProviderCode, CardSequenceNo));
            if ExistingCardFound then
                // A generated ID can coincide with another sample's legacy ID.
                ExistingCardFound := (CorpCard."Provider Code" = ProviderCode) and
                    (CopyStr(CorpCard."External Card Ref", 1, StrLen(CorpCardSampleRefPrefixTok)) <> CorpCardSampleRefPrefixTok);
        end;
        CorpCard.Reset();

        if not ExistingCardFound then begin
            Clear(CorpCard);
            CorpCard.Init();
            CorpCard."Provider Code" := ProviderCode;
        end;

        CorpCard.TestField("Provider Code", ProviderCode);
        CorpCard."Expense User No." := ExpenseUserNo;
        CorpCard."External Card Ref" := SampleCardRef;
        CorpCard."Masked Card No." := GetCorpCardSampleSuffix(CardSequenceNo, ProviderCode);
        CorpCard."Valid From" := 0D;
        if ExistingCardFound then
            CorpCard.Modify(true)
        else
            CorpCard.Insert(true);
    end;

    local procedure PadNumberLeft(Value: Integer; TotalLength: Integer): Text
    var
        ValueTxt: Text;
    begin
        ValueTxt := Format(Value);
        while StrLen(ValueTxt) < TotalLength do
            ValueTxt := '0' + ValueTxt;

        exit(ValueTxt);
    end;

    local procedure GetCorpCardSampleSuffix(SequenceNo: Integer; ProviderCode: Code[20]): Text[6]
    var
        CorpCardProvider: Record "EA Corp Card Provider";
        CardSuffix: Text;
    begin
        CorpCardProvider.Get(ProviderCode);
        CardSuffix := SelectStr(SequenceNo, CorpCardSampleLastFourTok);
        while StrLen(CardSuffix) < CorpCardProvider.GetIdentificationLength() do
            CardSuffix := '0' + CardSuffix;
        exit(CopyStr(CardSuffix, 1, 6));
    end;

    local procedure EnsureCorpCardProviders()
    begin
        EnsureCorpCardProvider(CorpCardCsvProviderCodeTok, CorpCardCsvProviderDescriptionLbl, Enum::"EA Corp Card Feed Type"::CSV, CorpCardCsvDataExchDefCodeTok, CorpCardCsvDataExchLineCodeTok);
        EnsureCorpCardProvider(CorpCardXmlProviderCodeTok, CorpCardXmlProviderDescriptionLbl, Enum::"EA Corp Card Feed Type"::XML, CorpCardXmlDataExchDefCodeTok, CorpCardXmlDataExchLineCodeTok);
    end;

    local procedure EnsureCorpCardProvider(ProviderCode: Code[20]; Description: Text[100]; FeedType: Enum "EA Corp Card Feed Type"; DataExchDefCode: Code[20]; DataExchLineCode: Code[20])
    var
        CorpCardProvider: Record "EA Corp Card Provider";
    begin
        if not CorpCardProvider.Get(ProviderCode) then begin
            CorpCardProvider.Init();
            CorpCardProvider.Code := ProviderCode;
            CorpCardProvider.Description := Description;
            CorpCardProvider.Enabled := true;
            CorpCardProvider."Feed Type" := FeedType;
            CorpCardProvider."Data Exch Def Code" := DataExchDefCode;
            CorpCardProvider."Data Exch Map Code" := DataExchLineCode;
            CorpCardProvider."Import Frequency (Min)" := 1440;
            SetDefaultProviderShortName(CorpCardProvider);
            CorpCardProvider.Insert(true);
            exit;
        end;

        if CorpCardProvider.Description = '' then
            CorpCardProvider.Description := Description;
        if CorpCardProvider."Feed Type" = CorpCardProvider."Feed Type"::DataExch then
            CorpCardProvider."Feed Type" := FeedType;
        if CorpCardProvider."Data Exch Def Code" = '' then
            CorpCardProvider."Data Exch Def Code" := DataExchDefCode;
        if CorpCardProvider."Data Exch Map Code" = '' then
            CorpCardProvider."Data Exch Map Code" := DataExchLineCode;
        if CorpCardProvider."Import Frequency (Min)" = 0 then
            CorpCardProvider."Import Frequency (Min)" := 1440;
        SetDefaultProviderShortName(CorpCardProvider);
        CorpCardProvider.Modify(true);
    end;

    internal procedure SetDefaultProviderShortName(var CorpCardProvider: Record "EA Corp Card Provider")
    begin
        if (CorpCardProvider."Short Name" <> '') and
           (CorpCardProvider."Short Name" <> CopyStr(CorpCardProvider.Code, 1, MaxStrLen(CorpCardProvider."Short Name")))
        then
            exit;

        case CorpCardProvider.Code of
            CorpCardCsvProviderCodeTok:
                CorpCardProvider."Short Name" := CorpCardCsvProviderShortNameTok;
            CorpCardXmlProviderCodeTok:
                CorpCardProvider."Short Name" := CorpCardXmlProviderShortNameTok;
            else
                CorpCardProvider."Short Name" := CopyStr(CorpCardProvider.Code, 1, MaxStrLen(CorpCardProvider."Short Name"));
        end;
    end;

    local procedure BuildLegacyProviderSampleCardId(ProviderCode: Code[20]; SequenceNo: Integer): Code[50]
    begin
        if ProviderCode = CorpCardCsvProviderCodeTok then
            exit(CopyStr(StrSubstNo(CorpCardSampleCardIdTok, PadNumberLeft(SequenceNo, 4)), 1, 50));
        exit(CopyStr(ProviderCode + '-SAMPLE-' + PadNumberLeft(SequenceNo, 4), 1, 50));
    end;

    local procedure BuildSampleDocumentNo(ProviderCode: Code[20]; SequenceNo: Integer; IsSettlement: Boolean): Code[50]
    begin
        if ProviderCode = CorpCardCsvProviderCodeTok then begin
            if IsSettlement then
                exit(CopyStr(StrSubstNo(CorpCardSampleSettlementNoTok, SequenceNo), 1, 50));
            exit(CopyStr(StrSubstNo(CorpCardSampleStatementNoTok, SequenceNo), 1, 50));
        end;
        if IsSettlement then
            exit(CopyStr(StrSubstNo(ProviderSampleSettlementNoTok, ProviderCode, SequenceNo), 1, 50));
        exit(CopyStr(StrSubstNo(ProviderSampleStatementNoTok, ProviderCode, SequenceNo), 1, 50));
    end;

    local procedure BuildCsvSamplePayload(ProviderCode: Code[20]; PeriodStartDate: Date; PeriodEndDate: Date): Text
    var
        CsvPayloadBuilder: TextBuilder;
        TransactionNo: Integer;
    begin
        CsvPayloadBuilder.AppendLine('ProviderTransId,CardLast4,TransDate,PostingDate,Amount,CurrencyCode,MerchantRaw,MCC,Country,Notes');
        for TransactionNo := 1 to GetCorpCardSampleTransactionCount() do
            AppendCsvSampleTransaction(CsvPayloadBuilder, ProviderCode, TransactionNo, PeriodStartDate, PeriodEndDate);

        exit(CsvPayloadBuilder.ToText());
    end;

    local procedure AppendCsvSampleTransaction(var CsvPayloadBuilder: TextBuilder; ProviderCode: Code[20]; TransactionNo: Integer; PeriodStartDate: Date; PeriodEndDate: Date)
    var
        TempCorpCardTrans: Record "EA Corp Card Trans" temporary;
    begin
        InitializeSampleTransaction(TempCorpCardTrans, ProviderCode, TransactionNo, PeriodStartDate, PeriodEndDate);
        CsvPayloadBuilder.AppendLine(
            StrSubstNo(
                CorpCardSampleCsvLineTok,
                TempCorpCardTrans."Provider Trans Id", TempCorpCardTrans.GetIdentificationDigits(), FormatDateForSamplePayload(TempCorpCardTrans."Trans Date"),
                Format(TempCorpCardTrans.Amount, 0, 9), TempCorpCardTrans."Merchant Raw", TempCorpCardTrans.MCC, TransactionNo));
    end;

    local procedure BuildXmlSamplePayload(ProviderCode: Code[20]; PeriodStartDate: Date; PeriodEndDate: Date): Text
    var
        TempCorpCardTrans: Record "EA Corp Card Trans" temporary;
        Document: XmlDocument;
        RootElement: XmlElement;
        TransactionElement: XmlElement;
        TransactionNo: Integer;
        Payload: Text;
    begin
        Document := XmlDocument.Create();
        Document.SetDeclaration(XmlDeclaration.Create('1.0', 'utf-8', 'yes'));
        RootElement := XmlElement.Create('CorporateCardTransactions');
        for TransactionNo := 1 to GetCorpCardSampleTransactionCount() do begin
            InitializeSampleTransaction(TempCorpCardTrans, ProviderCode, TransactionNo, PeriodStartDate, PeriodEndDate);
            TransactionElement := XmlElement.Create('Transaction');
            TransactionElement.Add(XmlElement.Create('ProviderTransId', '', TempCorpCardTrans."Provider Trans Id"));
            TransactionElement.Add(XmlElement.Create('CardLast4', '', TempCorpCardTrans.GetIdentificationDigits()));
            TransactionElement.Add(XmlElement.Create('TransDate', '', FormatDateForSamplePayload(TempCorpCardTrans."Trans Date")));
            TransactionElement.Add(XmlElement.Create('PostingDate', '', FormatDateForSamplePayload(TempCorpCardTrans."Posting Date")));
            TransactionElement.Add(XmlElement.Create('Amount', '', Format(TempCorpCardTrans.Amount, 0, 9)));
            TransactionElement.Add(XmlElement.Create('CurrencyCode', '', TempCorpCardTrans."Currency Code"));
            TransactionElement.Add(XmlElement.Create('MerchantRaw', '', TempCorpCardTrans."Merchant Raw"));
            TransactionElement.Add(XmlElement.Create('MCC', '', TempCorpCardTrans.MCC));
            TransactionElement.Add(XmlElement.Create('Country', '', TempCorpCardTrans.Country));
            TransactionElement.Add(XmlElement.Create('Notes', '', StrSubstNo(SampleTransactionNotesTok, TransactionNo)));
            RootElement.Add(TransactionElement);
        end;
        Document.Add(RootElement);
        Document.WriteTo(Payload);
        exit(Payload);
    end;

    local procedure InitializeSampleTransaction(var TempCorpCardTrans: Record "EA Corp Card Trans" temporary; ProviderCode: Code[20]; TransactionNo: Integer; PeriodStartDate: Date; PeriodEndDate: Date)
    var
        AmountInCents: Integer;
        CardSequenceNo: Integer;
        MerchantName: Text;
        MCC: Code[4];
    begin
        TempCorpCardTrans.Init();
        TempCorpCardTrans."Provider Trans Id" := CopyStr('TXN' + PadNumberLeft(TransactionNo, 5), 1, MaxStrLen(TempCorpCardTrans."Provider Trans Id"));
        CardSequenceNo := ((TransactionNo - 1) mod 6) + 1;
        TempCorpCardTrans.Validate("Card Identification Digits", GetCorpCardSampleSuffix(CardSequenceNo, ProviderCode));
        TempCorpCardTrans."Trans Date" := PeriodStartDate + ((TransactionNo - 1) mod (PeriodEndDate - PeriodStartDate + 1));
        TempCorpCardTrans."Posting Date" := TempCorpCardTrans."Trans Date";
        if TransactionNo <= 54 then
            AmountInCents := 1250 + (TransactionNo * 713)
        else
            AmountInCents := 1525 + ((TransactionNo - 55) * 713);
        TempCorpCardTrans.Amount := AmountInCents / 100;
        TempCorpCardTrans."Currency Code" := CorpCardSampleCurrencyCodeTok;
        GetSampleMerchant(TransactionNo, MerchantName, MCC);
        TempCorpCardTrans."Merchant Raw" := CopyStr(MerchantName, 1, MaxStrLen(TempCorpCardTrans."Merchant Raw"));
        TempCorpCardTrans.MCC := MCC;
        TempCorpCardTrans.Country := 'US';
    end;

    local procedure GetSampleExchangeRatePeriod(var PeriodStartDate: Date; var PeriodEndDate: Date)
    var
        CurrencyExchangeRate: Record "Currency Exchange Rate";
    begin
        PeriodEndDate := WorkDate();
        CurrencyExchangeRate.SetRange("Currency Code", CorpCardSampleCurrencyCodeTok);
        CurrencyExchangeRate.SetFilter("Starting Date", '..%1', PeriodEndDate);
        if not CurrencyExchangeRate.FindLast() then
            Error(SampleExchangeRateMissingErr, CorpCardSampleCurrencyCodeTok, PeriodEndDate);

        PeriodStartDate := PeriodEndDate - 27;
        if PeriodStartDate < CurrencyExchangeRate."Starting Date" then
            PeriodStartDate := CurrencyExchangeRate."Starting Date";
    end;

    local procedure FormatDateForSamplePayload(Value: Date): Text
    begin
        exit(Format(Value, 0, 9));
    end;

    local procedure GetSampleMerchant(TransactionNo: Integer; var MerchantName: Text; var MCC: Code[4])
    begin
        case ((TransactionNo - 1) mod 10) + 1 of
            1:
                begin
                    MerchantName := 'Contoso Air';
                    MCC := '4511';
                end;
            2:
                begin
                    MerchantName := 'Fabrikam Hotel';
                    MCC := '7011';
                end;
            3:
                begin
                    MerchantName := 'Northwind Taxi';
                    MCC := '4121';
                end;
            4:
                begin
                    MerchantName := 'Adventure Meals';
                    MCC := '5812';
                end;
            5:
                begin
                    MerchantName := 'Proseware Rail';
                    MCC := '4112';
                end;
            6:
                begin
                    MerchantName := 'Litware Fuel';
                    MCC := '5541';
                end;
            7:
                begin
                    MerchantName := 'Tailspin Office';
                    MCC := '5943';
                end;
            8:
                begin
                    MerchantName := 'Alpine Parking';
                    MCC := '7523';
                end;
            9:
                begin
                    MerchantName := 'Woodgrove Supplies';
                    MCC := '5111';
                end;
            10:
                begin
                    MerchantName := 'BlueYonder Travel';
                    MCC := '4722';
                end;
        end;
    end;

    local procedure GetCorpCardSampleTransactionCount(): Integer
    begin
        exit(60);
    end;

    local procedure CompleteSampleStatement(var CorpCardStatement: Record "EA Corp Card Statement"; StatementSequenceNo: Integer)
    var
        CorpCardTrans: Record "EA Corp Card Trans";
        PeriodEndDate: Date;
        PeriodStartDate: Date;
    begin
        CorpCardTrans.SetRange("Statement Entry No.", CorpCardStatement."Statement Entry No.");
        if not CorpCardTrans.FindFirst() then
            Error(SampleStatementNoTransactionsErr, CorpCardStatement."Statement Entry No.");
        PeriodStartDate := CorpCardTrans."Trans Date";
        PeriodEndDate := CorpCardTrans."Trans Date";

        CorpCardTrans.FindSet();
        repeat
            if CorpCardTrans."Trans Date" < PeriodStartDate then
                PeriodStartDate := CorpCardTrans."Trans Date";
            if CorpCardTrans."Trans Date" > PeriodEndDate then
                PeriodEndDate := CorpCardTrans."Trans Date";
        until CorpCardTrans.Next() = 0;

        CorpCardStatement.CalcFields("Transaction Total");
        CorpCardStatement.Validate("Statement No.", BuildSampleDocumentNo(CorpCardStatement."Provider Code", StatementSequenceNo, false));
        CorpCardStatement.Validate("Statement Date", PeriodEndDate);
        CorpCardStatement.Validate("Period Start Date", PeriodStartDate);
        CorpCardStatement.Validate("Period End Date", PeriodEndDate);
        CorpCardStatement.Validate("Currency Code", CorpCardTrans."Currency Code");
        CorpCardStatement.Validate("Statement Total", CorpCardStatement."Transaction Total");
        CorpCardStatement.Modify(true);
    end;

    local procedure ConfigureSampleProviderSettlementAccounts(var CorpCardProvider: Record "EA Corp Card Provider"; PaymentBankAccountNo: Code[20])
    var
        CorpCardBankAccount: Record "Bank Account";
        PaymentBankAccount: Record "Bank Account";
    begin
        if CorpCardProvider."Corp Card Bank Account No." = '' then
            EnsureSampleBankAccount(
                CorpCardBankAccount, CorpCardBankAccountTok, CorpCardBankAccountNameLbl,
                CorpCardBankAccountNoTok, '')
        else
            CorpCardBankAccount.Get(CorpCardProvider."Corp Card Bank Account No.");
        CorpCardBankAccount.TestField("Bank Acc. Posting Group");
        CorpCardBankAccount.TestField("Currency Code", '');
        ValidateBankAccountPostingGroup(CorpCardBankAccount);
        PaymentBankAccount.Get(PaymentBankAccountNo);
        PaymentBankAccount.TestField("Bank Acc. Posting Group");
        PaymentBankAccount.TestField("Currency Code", '');
        ValidateBankAccountPostingGroup(PaymentBankAccount);

        CorpCardProvider.Validate("Corp Card Bank Account No.", CorpCardBankAccount."No.");
        CorpCardProvider.Validate("Payment Bank Account No.", PaymentBankAccount."No.");
        CorpCardProvider.Modify(true);
    end;

    local procedure EnsureSampleBankAccount(var BankAccount: Record "Bank Account"; BankAccountNo: Code[20]; BankAccountName: Text[100]; ExternalBankAccountNo: Text[30]; CurrencyCode: Code[10])
    var
        BankAccountPostingGroup: Record "Bank Account Posting Group";
        BankExportImportSetup: Record "Bank Export/Import Setup";
        NoSeries: Record "No. Series";
        IsModified: Boolean;
    begin
        BankAccountPostingGroup.Get(CorpCardBankAccountPostingGroupTok);
        BankAccountPostingGroup.TestField("G/L Account No.");

        if not BankAccount.Get(BankAccountNo) then begin
            BankAccount.Init();
            BankAccount.Validate("No.", BankAccountNo);
            BankAccount.Validate(Name, BankAccountName);
            BankAccount."Bank Account No." := ExternalBankAccountNo;
            BankAccount.Validate("Currency Code", CurrencyCode);
            if NoSeries.Get(PaymentReconciliationNoSeriesTok) then
                BankAccount."Pmt. Rec. No. Series" := NoSeries.Code;
            if BankExportImportSetup.Get(SepaCamtImportFormatTok) then
                BankAccount."Bank Statement Import Format" := BankExportImportSetup.Code;
            BankAccount.Insert(true);
            BankAccount.Validate("Bank Acc. Posting Group", BankAccountPostingGroup.Code);
            BankAccount.Modify(true);
            exit;
        end;

        if BankAccount."Currency Code" <> CurrencyCode then
            Error(BankAccountCurrencyMismatchErr, BankAccount."No.", BankAccount."Currency Code", CurrencyCode);
        if BankAccount."Bank Acc. Posting Group" = '' then begin
            BankAccount.Validate("Bank Acc. Posting Group", BankAccountPostingGroup.Code);
            IsModified := true;
        end;
        if BankAccount.Name = '' then begin
            BankAccount.Validate(Name, BankAccountName);
            IsModified := true;
        end;
        if BankAccount."Bank Account No." = '' then begin
            BankAccount."Bank Account No." := ExternalBankAccountNo;
            IsModified := true;
        end;

        if IsModified then
            BankAccount.Modify(true);
    end;

    local procedure FindLcyPaymentBankAccount(CorpCardBankAccountNo: Code[20]): Code[20]
    var
        BankAccount: Record "Bank Account";
        BankAccountPostingGroup: Record "Bank Account Posting Group";
    begin
        BankAccount.SetFilter("No.", '<>%1&<>%2', CorpCardBankAccountTok, CorpCardBankAccountNo);
        BankAccount.SetFilter("Bank Acc. Posting Group", '<>%1', '');
        BankAccount.SetRange("Currency Code", '');
        BankAccount.SetRange(Blocked, false);
        if BankAccount.FindSet() then
            repeat
                if BankAccountPostingGroup.Get(BankAccount."Bank Acc. Posting Group") and
                   (BankAccountPostingGroup."G/L Account No." <> '')
                then
                    exit(BankAccount."No.");
            until BankAccount.Next() = 0;

        Error(NoLcyPaymentBankAccountErr);
    end;

    local procedure ValidateBankAccountPostingGroup(BankAccount: Record "Bank Account")
    var
        BankAccountPostingGroup: Record "Bank Account Posting Group";
    begin
        BankAccountPostingGroup.Get(BankAccount."Bank Acc. Posting Group");
        BankAccountPostingGroup.TestField("G/L Account No.");
    end;

    local procedure CreateAndPostSampleExpenseReports(CorpCardStatement: Record "EA Corp Card Statement")
    var
        CorpCard: Record "EA Corp Card";
        CorpCardTrans: Record "EA Corp Card Trans";
        ExpenseUserNos: Dictionary of [Code[20], Boolean];
        ExpenseUserNo: Code[20];
    begin
        CorpCardTrans.SetRange("Statement Entry No.", CorpCardStatement."Statement Entry No.");
        if CorpCardTrans.FindSet() then
            repeat
                CorpCard.Get(CorpCardTrans."Card Id");
                CorpCard.TestField("Expense User No.");
                if not ExpenseUserNos.ContainsKey(CorpCard."Expense User No.") then
                    ExpenseUserNos.Add(CorpCard."Expense User No.", true);
            until CorpCardTrans.Next() = 0;

        foreach ExpenseUserNo in ExpenseUserNos.Keys() do
            CreateAndPostSampleExpenseReport(CorpCardStatement, ExpenseUserNo);
    end;

    local procedure CreateAndPostSampleExpenseReport(CorpCardStatement: Record "EA Corp Card Statement"; ExpenseUserNo: Code[20])
    var
        CorpCard: Record "EA Corp Card";
        CorpCardTrans: Record "EA Corp Card Trans";
        Expense: Record Expense;
        ExpenseReportHeader: Record "Expense Report Header";
        CreateExpenseReport: Codeunit "Create Expense Report";
        ExpenseReportPost: Codeunit "Expense Report-Post";
        ExpenseAdded: Boolean;
    begin
        CorpCardTrans.SetRange("Statement Entry No.", CorpCardStatement."Statement Entry No.");
        if CorpCardTrans.FindSet() then
            repeat
                CorpCard.Get(CorpCardTrans."Card Id");
                if CorpCard."Expense User No." <> ExpenseUserNo then
                    continue;

                CorpCardTrans.TestField("Expense No.");
                Expense.Get(CorpCardTrans."Expense No.");
                if not ExpenseAdded then begin
                    ExpenseReportHeader.Init();
                    ExpenseReportHeader.Validate("Expense User No.", ExpenseUserNo);
                    ExpenseReportHeader.Validate("Expense Report Date", CorpCardStatement."Statement Date");
                    ExpenseReportHeader.Validate("Posting Date", WorkDate());
                    ExpenseReportHeader.Validate("VAT Bus. Posting Group", Expense."VAT Bus. Posting Group");
                    ExpenseReportHeader.Insert(true);
                end;

                if Expense.Status = Expense.Status::Open then
                    Expense.PerformManualRelease();
                CreateExpenseReport.AddSingleExpenseToExpenseReport(Expense, ExpenseReportHeader);
                ExpenseAdded := true;
            until CorpCardTrans.Next() = 0;

        if not ExpenseAdded then
            Error(NoSampleExpensesErr, ExpenseUserNo);

        ExpenseReportPost.RunWithCheck(ExpenseReportHeader);
        UpdateSampleTransactionAmountsLCY(CorpCardStatement, ExpenseUserNo);
    end;

    local procedure UpdateSampleTransactionAmountsLCY(CorpCardStatement: Record "EA Corp Card Statement"; ExpenseUserNo: Code[20])
    var
        BankAccountLedgerEntry: Record "Bank Account Ledger Entry";
        CorpCard: Record "EA Corp Card";
        CorpCardTrans: Record "EA Corp Card Trans";
    begin
        CorpCardTrans.SetRange("Statement Entry No.", CorpCardStatement."Statement Entry No.");
        if CorpCardTrans.FindSet(true) then
            repeat
                CorpCard.Get(CorpCardTrans."Card Id");
                if CorpCard."Expense User No." <> ExpenseUserNo then
                    continue;

                BankAccountLedgerEntry.SetRange("EA Corp Card Trans Entry No.", CorpCardTrans."Entry No.");
                BankAccountLedgerEntry.SetRange(Reversed, false);
                if not BankAccountLedgerEntry.FindFirst() then
                    Error(CorpCardBankLedgerEntryMissingErr, CorpCardTrans."Entry No.");
                BankAccountLedgerEntry.TestField("Currency Code", '');
                CorpCardTrans."Amount (LCY)" := -BankAccountLedgerEntry.Amount;
                CorpCardTrans.Modify(true);
            until CorpCardTrans.Next() = 0;
    end;

    local procedure EnsureCorpCardSetup(DefaultProviderCode: Code[20])
    var
        ExpenseAgentSetup: Record "Expense Agent Setup";
        SetupChanged: Boolean;
    begin
        if not ExpenseAgentSetup.Get() then begin
            ExpenseAgentSetup.Init();
            ExpenseAgentSetup.Insert(true);
        end;

        if ExpenseAgentSetup."Corp Card Default Provider" = '' then begin
            ExpenseAgentSetup."Corp Card Create Mode" := ExpenseAgentSetup."Corp Card Create Mode"::AutoDraft;
            ExpenseAgentSetup."Corp Card Auto Create Draft" := true;
            ExpenseAgentSetup."Corp Card Date Match Window" := 7;
            ExpenseAgentSetup."Corp Card Amount Tolerance" := 5;
            ExpenseAgentSetup."Corp Card Default Provider" := DefaultProviderCode;
            ExpenseAgentSetup.Modify(true);
            exit;
        end;

        SetupChanged := false;
        if ExpenseAgentSetup."Corp Card Date Match Window" = 0 then begin
            ExpenseAgentSetup."Corp Card Date Match Window" := 7;
            SetupChanged := true;
        end;
        if ExpenseAgentSetup."Corp Card Amount Tolerance" = 0 then begin
            ExpenseAgentSetup."Corp Card Amount Tolerance" := 5;
            SetupChanged := true;
        end;

        if SetupChanged then
            ExpenseAgentSetup.Modify(true);
    end;

    local procedure EnsureProviderDefaults(var CorpCardProvider: Record "EA Corp Card Provider")
    var
        IsModified: Boolean;
        DesiredDefCode: Code[20];
        DesiredLineCode: Code[20];
        IsManagedDefaultProvider: Boolean;
    begin
        ResolveDefaultDataExchByFeedType(CorpCardProvider, DesiredDefCode, DesiredLineCode);
        IsManagedDefaultProvider := IsManagedProviderCode(CorpCardProvider.Code);

        if IsManagedDefaultProvider or (CorpCardProvider."Data Exch Def Code" = '') or IsKnownDefaultDefinition(CorpCardProvider."Data Exch Def Code") then
            if CorpCardProvider."Data Exch Def Code" <> DesiredDefCode then begin
                CorpCardProvider."Data Exch Def Code" := DesiredDefCode;
                IsModified := true;
            end;

        if IsManagedDefaultProvider or (CorpCardProvider."Data Exch Map Code" = '') or IsKnownDefaultLineCode(CorpCardProvider."Data Exch Map Code") then
            if CorpCardProvider."Data Exch Map Code" <> DesiredLineCode then begin
                CorpCardProvider."Data Exch Map Code" := DesiredLineCode;
                IsModified := true;
            end;

        if IsModified then
            CorpCardProvider.Modify(true);
    end;

    local procedure IsManagedProviderCode(ProviderCode: Code[20]): Boolean
    begin
        exit(ProviderCode in [CorpCardCsvProviderCodeTok, CorpCardXmlProviderCodeTok]);
    end;

    local procedure ResolveDefaultDataExchByFeedType(CorpCardProvider: Record "EA Corp Card Provider"; var DesiredDefCode: Code[20]; var DesiredLineCode: Code[20])
    begin
        case CorpCardProvider."Feed Type" of
            CorpCardProvider."Feed Type"::XML:
                begin
                    DesiredDefCode := CorpCardXmlDataExchDefCodeTok;
                    DesiredLineCode := CorpCardXmlDataExchLineCodeTok;
                end;
            CorpCardProvider."Feed Type"::CSV:
                begin
                    DesiredDefCode := CorpCardCsvDataExchDefCodeTok;
                    DesiredLineCode := CorpCardCsvDataExchLineCodeTok;
                end;
            else
                if IsXmlDefinitionCode(CorpCardProvider."Data Exch Def Code") then begin
                    DesiredDefCode := CorpCardXmlDataExchDefCodeTok;
                    DesiredLineCode := CorpCardXmlDataExchLineCodeTok;
                end else begin
                    DesiredDefCode := CorpCardCsvDataExchDefCodeTok;
                    DesiredLineCode := CorpCardCsvDataExchLineCodeTok;
                end;
        end;
    end;

    local procedure IsKnownDefaultDefinition(DataExchDefCode: Code[20]): Boolean
    begin
        exit(DataExchDefCode in [CorpCardCsvDataExchDefCodeTok, CorpCardXmlDataExchDefCodeTok]);
    end;

    local procedure IsKnownDefaultLineCode(LineCode: Code[20]): Boolean
    begin
        exit(LineCode in [CorpCardCsvDataExchLineCodeTok, CorpCardXmlDataExchLineCodeTok]);
    end;

    local procedure IsXmlDefinitionCode(DataExchDefCode: Code[20]): Boolean
    begin
        exit(DataExchDefCode = CorpCardXmlDataExchDefCodeTok);
    end;

    local procedure IsXmlFeedType(FeedType: Enum "EA Corp Card Feed Type"): Boolean
    begin
        exit(FeedType = FeedType::XML);
    end;

    local procedure EnsureDataExchDefinition(DataExchDefCode: Code[20]; IsXml: Boolean)
    var
        DataExchDef: Record "Data Exch. Def";
        IsModified: Boolean;
    begin
        if not DataExchDef.Get(DataExchDefCode) then begin
            DataExchDef.Init();
            DataExchDef.Code := DataExchDefCode;
            if IsXml then
                DataExchDef.Name := CorpCardXmlDataExchDefNameLbl
            else
                DataExchDef.Name := CorpCardCsvDataExchDefNameLbl;
            if IsXml then
                DataExchDef."Header Lines" := 0
            else
                DataExchDef."Header Lines" := 1;
            ApplyTemplateDefaults(DataExchDef, IsXml);
            EnsureDataExchRuntimeSettings(DataExchDef, IsXml);
            DataExchDef.Insert(true);
            exit;
        end;

        if IsXml then begin
            if DataExchDef.Name <> CorpCardXmlDataExchDefNameLbl then begin
                DataExchDef.Name := CorpCardXmlDataExchDefNameLbl;
                IsModified := true;
            end;
        end else
            if DataExchDef.Name <> CorpCardCsvDataExchDefNameLbl then begin
                DataExchDef.Name := CorpCardCsvDataExchDefNameLbl;
                IsModified := true;
            end;

        if ApplyTemplateDefaults(DataExchDef, IsXml) then
            IsModified := true;

        if EnsureDataExchRuntimeSettings(DataExchDef, IsXml) then
            IsModified := true;

        if IsXml then begin
            if DataExchDef."Header Lines" <> 0 then begin
                DataExchDef."Header Lines" := 0;
                IsModified := true;
            end;
        end else
            if DataExchDef."Header Lines" = 0 then begin
                DataExchDef."Header Lines" := 1;
                IsModified := true;
            end;

        if IsModified then
            DataExchDef.Modify(true);
    end;

    local procedure EnsureDataExchRuntimeSettings(var DataExchDef: Record "Data Exch. Def"; IsXml: Boolean) WasModified: Boolean
    begin
        if DataExchDef.Type <> DataExchDef.Type::"Generic Import" then begin
            DataExchDef.Type := DataExchDef.Type::"Generic Import";
            WasModified := true;
        end;

        if DataExchDef."Ext. Data Handling Codeunit" <> Codeunit::"Read Data Exch. from File" then begin
            DataExchDef."Ext. Data Handling Codeunit" := Codeunit::"Read Data Exch. from File";
            WasModified := true;
        end;

        if DataExchDef."Data Handling Codeunit" <> Codeunit::"Process Data Exch." then begin
            DataExchDef."Data Handling Codeunit" := Codeunit::"Process Data Exch.";
            WasModified := true;
        end;

        if IsXml then begin
            if DataExchDef."Reading/Writing Codeunit" <> Codeunit::"Import XML File to Data Exch." then begin
                DataExchDef."Reading/Writing Codeunit" := Codeunit::"Import XML File to Data Exch.";
                WasModified := true;
            end;

            if DataExchDef."Reading/Writing XMLport" <> 0 then begin
                DataExchDef."Reading/Writing XMLport" := 0;
                WasModified := true;
            end;

            if DataExchDef."File Type" <> DataExchDef."File Type"::Xml then begin
                DataExchDef."File Type" := DataExchDef."File Type"::Xml;
                WasModified := true;
            end;
            exit;
        end;

        if DataExchDef."Reading/Writing Codeunit" <> 0 then begin
            DataExchDef."Reading/Writing Codeunit" := 0;
            WasModified := true;
        end;

        if DataExchDef."Reading/Writing XMLport" <> Xmlport::"Data Exch. Import - CSV" then begin
            DataExchDef."Reading/Writing XMLport" := Xmlport::"Data Exch. Import - CSV";
            WasModified := true;
        end;

        if DataExchDef."File Type" <> DataExchDef."File Type"::"Variable Text" then begin
            DataExchDef."File Type" := DataExchDef."File Type"::"Variable Text";
            WasModified := true;
        end;
    end;

    local procedure ApplyTemplateDefaults(var DataExchDef: Record "Data Exch. Def"; PreferXmlTemplate: Boolean) WasModified: Boolean
    var
        DataExchColumnDef: Record "Data Exch. Column Def";
        DataExchDefTemplate: Record "Data Exch. Def";
        FoundTemplate: Boolean;
    begin
        DataExchDefTemplate.Reset();
        DataExchDefTemplate.SetFilter(Code, '<>%1', DataExchDef.Code);
        DataExchDefTemplate.SetFilter("Ext. Data Handling Codeunit", '<>%1', 0);
        if PreferXmlTemplate then begin
            if DataExchDefTemplate.FindSet() then
                repeat
                    DataExchColumnDef.Reset();
                    DataExchColumnDef.SetRange("Data Exch. Def Code", DataExchDefTemplate.Code);
                    DataExchColumnDef.SetFilter(Path, '<>%1', '');
                    if not DataExchColumnDef.IsEmpty() then begin
                        FoundTemplate := true;
                        break;
                    end;
                until DataExchDefTemplate.Next() = 0;

            if not FoundTemplate then
                exit(false);
        end else
            if not DataExchDefTemplate.FindFirst() then
                exit(false);

        if DataExchDef.Type <> DataExchDefTemplate.Type then begin
            DataExchDef.Type := DataExchDefTemplate.Type;
            WasModified := true;
        end;

        if DataExchDef."File Type" <> DataExchDefTemplate."File Type" then begin
            DataExchDef."File Type" := DataExchDefTemplate."File Type";
            WasModified := true;
        end;

        if DataExchDef."Column Separator" <> DataExchDefTemplate."Column Separator" then begin
            DataExchDef."Column Separator" := DataExchDefTemplate."Column Separator";
            WasModified := true;
        end;

        if DataExchDef."File Encoding" <> DataExchDefTemplate."File Encoding" then begin
            DataExchDef."File Encoding" := DataExchDefTemplate."File Encoding";
            WasModified := true;
        end;

        if DataExchDef."Line Separator" <> DataExchDefTemplate."Line Separator" then begin
            DataExchDef."Line Separator" := DataExchDefTemplate."Line Separator";
            WasModified := true;
        end;

        if DataExchDef."Reading/Writing Codeunit" = 0 then begin
            DataExchDef."Reading/Writing Codeunit" := DataExchDefTemplate."Reading/Writing Codeunit";
            WasModified := true;
        end;

        if DataExchDef."Validation Codeunit" = 0 then begin
            DataExchDef."Validation Codeunit" := DataExchDefTemplate."Validation Codeunit";
            WasModified := true;
        end;

        if DataExchDef."Data Handling Codeunit" = 0 then begin
            DataExchDef."Data Handling Codeunit" := DataExchDefTemplate."Data Handling Codeunit";
            WasModified := true;
        end;

        if DataExchDef."User Feedback Codeunit" = 0 then begin
            DataExchDef."User Feedback Codeunit" := DataExchDefTemplate."User Feedback Codeunit";
            WasModified := true;
        end;
    end;

    local procedure EnsureDataExchLineAndColumns(DataExchDefCode: Code[20]; LineDefCode: Code[20]; IsXml: Boolean)
    var
        DataExchLineDef: Record "Data Exch. Line Def";
        IsModified: Boolean;
    begin
        DataExchLineDef.Reset();
        DataExchLineDef.SetRange("Data Exch. Def Code", DataExchDefCode);
        DataExchLineDef.SetRange(Code, LineDefCode);
        if not DataExchLineDef.FindFirst() then begin
            DataExchLineDef.Init();
            DataExchLineDef."Data Exch. Def Code" := DataExchDefCode;
            DataExchLineDef.Code := LineDefCode;
            if IsXml then
                DataExchLineDef.Name := CorpCardXmlDataExchLineNameLbl
            else
                DataExchLineDef.Name := CorpCardCsvDataExchLineNameLbl;
            DataExchLineDef."Column Count" := 10;
            if IsXml then
                DataExchLineDef."Data Line Tag" := CorpCardXmlDataLineTagLbl;
            DataExchLineDef.Insert(true);
        end else begin
            if IsXml then begin
                if DataExchLineDef."Data Line Tag" <> CorpCardXmlDataLineTagLbl then begin
                    DataExchLineDef."Data Line Tag" := CorpCardXmlDataLineTagLbl;
                    IsModified := true;
                end;
                if DataExchLineDef.Name <> CorpCardXmlDataExchLineNameLbl then begin
                    DataExchLineDef.Name := CorpCardXmlDataExchLineNameLbl;
                    IsModified := true;
                end;
            end else
                if DataExchLineDef.Name <> CorpCardCsvDataExchLineNameLbl then begin
                    DataExchLineDef.Name := CorpCardCsvDataExchLineNameLbl;
                    IsModified := true;
                end;

            if DataExchLineDef."Column Count" <> 10 then begin
                DataExchLineDef."Column Count" := 10;
                IsModified := true;
            end;

            if IsModified then
                DataExchLineDef.Modify(true);
        end;

        EnsureColumnDef(DataExchDefCode, LineDefCode, 1, 'ProviderTransId', ResolveXmlPath(IsXml, 'ProviderTransId'));
        EnsureColumnDef(DataExchDefCode, LineDefCode, 2, 'CardLast4', ResolveXmlPath(IsXml, 'CardLast4'));
        EnsureColumnDef(DataExchDefCode, LineDefCode, 3, 'TransDate', ResolveXmlPath(IsXml, 'TransDate'));
        EnsureColumnDef(DataExchDefCode, LineDefCode, 4, 'PostingDate', ResolveXmlPath(IsXml, 'PostingDate'));
        EnsureColumnDef(DataExchDefCode, LineDefCode, 5, 'Amount', ResolveXmlPath(IsXml, 'Amount'));
        EnsureColumnDef(DataExchDefCode, LineDefCode, 6, 'CurrencyCode', ResolveXmlPath(IsXml, 'CurrencyCode'));
        EnsureColumnDef(DataExchDefCode, LineDefCode, 7, 'MerchantRaw', ResolveXmlPath(IsXml, 'MerchantRaw'));
        EnsureColumnDef(DataExchDefCode, LineDefCode, 8, 'MCC', ResolveXmlPath(IsXml, 'MCC'));
        EnsureColumnDef(DataExchDefCode, LineDefCode, 9, 'Country', ResolveXmlPath(IsXml, 'Country'));
        EnsureColumnDef(DataExchDefCode, LineDefCode, 10, 'Notes', ResolveXmlPath(IsXml, 'Notes'));
    end;

    local procedure ResolveXmlPath(IsXml: Boolean; NodeName: Text[250]): Text[250]
    begin
        if not IsXml then
            exit('');

        exit(CopyStr(CorpCardXmlDataLineTagLbl + '/' + NodeName, 1, MaxStrLen(NodeName)));
    end;

    local procedure EnsureColumnDef(DataExchDefCode: Code[20]; LineDefCode: Code[20]; ColumnNo: Integer; ColumnName: Text[250]; PathTxt: Text[250])
    var
        DataExchColumnDef: Record "Data Exch. Column Def";
        IsModified: Boolean;
    begin
        DataExchColumnDef.Reset();
        DataExchColumnDef.SetRange("Data Exch. Def Code", DataExchDefCode);
        DataExchColumnDef.SetRange("Data Exch. Line Def Code", LineDefCode);
        DataExchColumnDef.SetRange("Column No.", ColumnNo);
        if DataExchColumnDef.FindFirst() then begin
            if DataExchColumnDef.Name <> ColumnName then begin
                DataExchColumnDef.Name := ColumnName;
                IsModified := true;
            end;
            if DataExchColumnDef.Path <> PathTxt then begin
                DataExchColumnDef.Path := PathTxt;
                IsModified := true;
            end;
            if not DataExchColumnDef.Show then begin
                DataExchColumnDef.Show := true;
                IsModified := true;
            end;

            if IsModified then
                DataExchColumnDef.Modify(true);
            exit;
        end;

        DataExchColumnDef.Init();
        DataExchColumnDef."Data Exch. Def Code" := DataExchDefCode;
        DataExchColumnDef."Data Exch. Line Def Code" := LineDefCode;
        DataExchColumnDef."Column No." := ColumnNo;
        DataExchColumnDef.Name := ColumnName;
        DataExchColumnDef.Path := PathTxt;
        DataExchColumnDef.Show := true;
        DataExchColumnDef.Insert(true);
    end;

    local procedure EnsureDataExchMapping(DataExchDefCode: Code[20]; LineDefCode: Code[20])
    var
        DataExchMapping: Record "Data Exch. Mapping";
        IsModified: Boolean;
    begin
        // Repair legacy rows that were created without a line definition code.
        DataExchMapping.Reset();
        DataExchMapping.SetRange("Data Exch. Def Code", DataExchDefCode);
        DataExchMapping.SetRange("Table ID", Database::"EA Corp Card Trans");
        if DataExchMapping.FindSet() then
            repeat
                IsModified := false;
                if DataExchMapping."Data Exch. Line Def Code" = '' then begin
                    DataExchMapping."Data Exch. Line Def Code" := LineDefCode;
                    IsModified := true;
                end;
                if DataExchMapping."Mapping Codeunit" = 0 then begin
                    DataExchMapping."Mapping Codeunit" := Codeunit::"EA Corp Card DE Noop";
                    IsModified := true;
                end;
                if IsModified then
                    DataExchMapping.Modify(true);
            until DataExchMapping.Next() = 0;

        DataExchMapping.Reset();
        DataExchMapping.SetRange("Data Exch. Def Code", DataExchDefCode);
        DataExchMapping.SetRange("Data Exch. Line Def Code", LineDefCode);
        DataExchMapping.SetRange("Table ID", Database::"EA Corp Card Trans");
        if DataExchMapping.FindFirst() then begin
            if DataExchMapping."Mapping Codeunit" = 0 then begin
                DataExchMapping."Mapping Codeunit" := Codeunit::"EA Corp Card DE Noop";
                IsModified := true;
            end;

            if IsModified then
                DataExchMapping.Modify(true);
            exit;
        end;

        DataExchMapping.Init();
        DataExchMapping."Data Exch. Def Code" := DataExchDefCode;
        DataExchMapping."Data Exch. Line Def Code" := LineDefCode;
        DataExchMapping."Table ID" := Database::"EA Corp Card Trans";
        DataExchMapping.Name := CorpCardDataExchMappingNameLbl;
        DataExchMapping."Mapping Codeunit" := Codeunit::"EA Corp Card DE Noop";
        DataExchMapping.Insert(true);
    end;

    local procedure EnsureFieldMappings(DataExchDefCode: Code[20]; LineDefCode: Code[20])
    var
        CorpCardTrans: Record "EA Corp Card Trans";
        DataExchFieldMapping: Record "Data Exch. Field Mapping";
    begin
        DataExchFieldMapping.SetRange("Data Exch. Def Code", DataExchDefCode);
        DataExchFieldMapping.SetRange("Data Exch. Line Def Code", LineDefCode);
        DataExchFieldMapping.SetRange("Table ID", Database::"EA Corp Card Trans");
        DataExchFieldMapping.SetRange("Field ID", CorpCardTrans.FieldNo("Card Id"));
        DataExchFieldMapping.DeleteAll(true);
        EnsureFieldMapping(DataExchDefCode, LineDefCode, 1, Database::"EA Corp Card Trans", CorpCardTrans.FieldNo("Provider Trans Id"));
        EnsureFieldMapping(DataExchDefCode, LineDefCode, 2, Database::"EA Corp Card Trans", CorpCardTrans.FieldNo("Card Identification Digits"));
        EnsureFieldMapping(DataExchDefCode, LineDefCode, 3, Database::"EA Corp Card Trans", CorpCardTrans.FieldNo("Trans Date"));
        EnsureFieldMapping(DataExchDefCode, LineDefCode, 4, Database::"EA Corp Card Trans", CorpCardTrans.FieldNo("Posting Date"));
        EnsureFieldMapping(DataExchDefCode, LineDefCode, 5, Database::"EA Corp Card Trans", CorpCardTrans.FieldNo(Amount));
        EnsureFieldMapping(DataExchDefCode, LineDefCode, 6, Database::"EA Corp Card Trans", CorpCardTrans.FieldNo("Currency Code"));
        EnsureFieldMapping(DataExchDefCode, LineDefCode, 7, Database::"EA Corp Card Trans", CorpCardTrans.FieldNo("Merchant Raw"));
        EnsureFieldMapping(DataExchDefCode, LineDefCode, 8, Database::"EA Corp Card Trans", CorpCardTrans.FieldNo(MCC));
        EnsureFieldMapping(DataExchDefCode, LineDefCode, 9, Database::"EA Corp Card Trans", CorpCardTrans.FieldNo(Country));
    end;

    local procedure EnsureFieldMapping(DataExchDefCode: Code[20]; LineDefCode: Code[20]; ColumnNo: Integer; TableId: Integer; FieldId: Integer)
    var
        DataExchFieldMapping: Record "Data Exch. Field Mapping";
    begin
        DataExchFieldMapping.Reset();
        DataExchFieldMapping.SetRange("Data Exch. Def Code", DataExchDefCode);
        DataExchFieldMapping.SetRange("Data Exch. Line Def Code", LineDefCode);
        DataExchFieldMapping.SetRange("Table ID", TableId);
        DataExchFieldMapping.SetRange("Column No.", ColumnNo);
        if DataExchFieldMapping.FindFirst() then
            exit;

        DataExchFieldMapping.Init();
        DataExchFieldMapping."Data Exch. Def Code" := DataExchDefCode;
        DataExchFieldMapping."Data Exch. Line Def Code" := LineDefCode;
        DataExchFieldMapping."Table ID" := TableId;
        DataExchFieldMapping."Column No." := ColumnNo;
        DataExchFieldMapping."Field ID" := FieldId;
        DataExchFieldMapping.Insert(true);
    end;

    var
        CorpCardCsvProviderCodeTok: Label 'CORPCARDCSV', MaxLength = 20, Locked = true;
        CorpCardXmlProviderCodeTok: Label 'CORPCARDXML', MaxLength = 20, Locked = true;
        CorpCardCsvProviderShortNameTok: Label 'CSV', MaxLength = 4, Locked = true;
        CorpCardXmlProviderShortNameTok: Label 'XML', MaxLength = 4, Locked = true;
        CorpCardCsvDataExchDefCodeTok: Label 'EACCARDCSV', MaxLength = 20, Locked = true;
        CorpCardCsvDataExchLineCodeTok: Label 'TRANS', MaxLength = 20, Locked = true;
        CorpCardXmlDataExchDefCodeTok: Label 'EACCARDXML', MaxLength = 20, Locked = true;
        CorpCardXmlDataExchLineCodeTok: Label 'TRANSXML', MaxLength = 20, Locked = true;
        CorpCardCsvDataExchDefNameLbl: Label 'Corporate Card CSV Import';
        CorpCardXmlDataExchDefNameLbl: Label 'Corporate Card XML Import';
        CorpCardCsvDataExchLineNameLbl: Label 'Transactions';
        CorpCardXmlDataExchLineNameLbl: Label 'Transactions';
        CorpCardXmlDataLineTagLbl: Label '/CorporateCardTransactions/Transaction', Locked = true;
        CorpCardDataExchMappingNameLbl: Label 'Corp Card Transaction Mapping';
        CorpCardCsvProviderDescriptionLbl: Label 'Corporate Card CSV Provider';
        CorpCardXmlProviderDescriptionLbl: Label 'Corporate Card XML Provider';
        CorpCardCsvSampleFileNameTok: Label 'CorpCard-Sample-60.csv', Locked = true;
        CorpCardXmlSampleFileNameTok: Label 'CorpCard-Sample-60.xml', Locked = true;
        CorpCardSampleFirstTransIdTok: Label 'TXN00001', MaxLength = 50, Locked = true;
        CorpCardSampleSettlementNoTok: Label 'CSV-SAMPLE-SETTLEMENT-%1', Comment = '%1 = settlement sequence number', MaxLength = 50, Locked = true;
        CorpCardSampleStatementNoTok: Label 'CSV-SAMPLE-STATEMENT-%1', Comment = '%1 = statement sequence number', MaxLength = 50, Locked = true;
        ProviderSampleSettlementNoTok: Label '%1-SAMPLE-SETTLEMENT-%2', Comment = '%1 = provider code, %2 = settlement sequence number', MaxLength = 50, Locked = true;
        ProviderSampleStatementNoTok: Label '%1-SAMPLE-STATEMENT-%2', Comment = '%1 = provider code, %2 = statement sequence number', MaxLength = 50, Locked = true;
        CorpCardSampleCardIdTok: Label 'CORPCARD-%1', Comment = '%1 = card sequence number', MaxLength = 50, Locked = true;
        CorpCardSampleRefPrefixTok: Label 'EA-SAMPLE-', Locked = true;
        CorpCardIDNoSeriesDescriptionLbl: Label 'Corporate Card IDs (%1)', Comment = '%1 = provider code';
        SampleCardReferenceAmbiguousErr: Label 'More than one corporate card has sample reference %1 for provider %2. Specify a unique external card reference before creating samples.', Comment = '%1 = sample reference, %2 = provider code';
        CorpCardSampleLastFourTok: Label '4827,1936,7504,2681,9043,6178,0359,8260', Locked = true;
        CorpCardSampleCurrencyCodeTok: Label 'USD', MaxLength = 10, Locked = true;
        CorpCardSampleCsvLineTok: Label '%1,%2,%3,%3,%4,USD,%5,%6,US,Sample transaction %7', Comment = '%1 = provider transaction ID, %2 = card identification digits, %3 = transaction and posting date, %4 = amount, %5 = merchant name, %6 = merchant category code, %7 = sample transaction number', Locked = true;
        SampleTransactionNotesTok: Label 'Sample transaction %1', Comment = '%1 = sample transaction number', Locked = true;
        CorpCardBankAccountTok: Label 'CORPCARD', Locked = true;
        CorpCardBankAccountNameLbl: Label 'Corporate Card Settlement Account', MaxLength = 100;
        CorpCardBankAccountNoTok: Label '99-55-000', Locked = true;
        CorpCardBankAccountPostingGroupTok: Label 'CORPCARD', MaxLength = 20, Locked = true;
        CorpCardGLAccountTok: Label 'CORPCARD', MaxLength = 20, Locked = true;
        CorpCardGLAccountNameLbl: Label 'Corporate Card Settlement Account', MaxLength = 100;
        PaymentReconciliationNoSeriesTok: Label 'PREC', Locked = true;
        SepaCamtImportFormatTok: Label 'SEPA CAMT', Locked = true;
        SampleImportCountErr: Label 'The sample import must create %1 transactions, but it created %2.', Comment = '%1 = expected transaction count, %2 = actual transaction count';
        SampleScenarioAlreadyExistsErr: Label 'The sample corporate card scenario for provider %1 has already been imported.', Comment = '%1 = provider code';
        SamplesRequireEvaluationCompanyErr: Label 'Corporate card samples can only be created in an evaluation company.';
        SampleFeedTypeNotSupportedErr: Label 'Sample transactions are not available for feed type %1.', Comment = '%1 = feed type';
        SampleExchangeRateMissingErr: Label 'No %1 exchange rate exists on or before %2. Define an exchange rate before creating the sample scenario.', Comment = '%1 = currency code, %2 = work date';
        SampleStatementNoTransactionsErr: Label 'Sample statement entry %1 has no transactions.', Comment = '%1 = statement entry number';
        NoSampleExpensesErr: Label 'No sample expenses were found for expense user %1.', Comment = '%1 = expense user number';
        BankAccountCurrencyMismatchErr: Label 'Bank account %1 uses currency %2, but the sample statement uses currency %3.', Comment = '%1 = bank account number, %2 = bank account currency code, %3 = statement currency code';
        NoLcyPaymentBankAccountErr: Label 'No local-currency bank account with a configured posting group was found for the sample settlement.';
        CorpCardBankLedgerEntryMissingErr: Label 'No corporate card bank account ledger entry was found for transaction %1.', Comment = '%1 = corporate card transaction entry number';
}
