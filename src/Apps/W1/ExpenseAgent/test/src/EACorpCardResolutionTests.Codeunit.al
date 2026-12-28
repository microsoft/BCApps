// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Test.ExpenseAgent;

using Microsoft.ExpenseAgent;
using Microsoft.Finance.GeneralLedger.Setup;
using System.IO;

// [FEATURE] [Expense Agent] [Corporate Card] [Card Resolution]
codeunit 148362 EACorpCardResolutionTests
{
    Subtype = Test;
    TestType = IntegrationTest;
    TestPermissions = Disabled;

    var
        Assert: Codeunit Assert;
        CorpCardTestLib: Codeunit EACorpCardTestLib;
        LibraryExpense: Codeunit "Library - Expense";
        CsvProviderCodeTok: Label 'CORPCARDCSV', Locked = true;
        XmlProviderCodeTok: Label 'CORPCARDXML', Locked = true;

    [Test]
    procedure LastFourResolvesConfiguredCard()
    var
        CorpCard: Record "EA Corp Card";
        CorpCardTrans: Record "EA Corp Card Trans";
        CorpCardValidateMgt: Codeunit "EA Corp Card Validate Mgt";
        ValidationReason: Text[250];
    begin
        Initialize();
        CorpCard.Get('CORPCARD-0001');
        Assert.AreEqual('****0001', CorpCard."Masked Card No.", 'The fixture must configure the masked card suffix.');
        CorpCardTrans."Provider Code" := CsvProviderCodeTok;
        CorpCardTrans."Provider Trans Id" := 'RESOLVE-1';
        CorpCardTrans."Trans Date" := WorkDate();
        CorpCardTrans."Card Last 4" := '0001';
        Assert.AreEqual('', CorpCardTrans."Card Identification Digits", 'Historical transactions only have the legacy field populated.');
        Assert.AreEqual('0001', CorpCardTrans.GetIdentificationDigits(), 'Historical transactions must display their legacy suffix.');

        Assert.IsTrue(CorpCardValidateMgt.ValidateTrans(CorpCardTrans, ValidationReason), ValidationReason);

        Assert.AreEqual(CorpCard."Card Id", CorpCardTrans."Card Id", 'Validation must resolve the configured card.');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure CsvLastFourResolvesUnrelatedInternalId()
    var
        CorpCard: Record "EA Corp Card";
        CorpCardStatement: Record "EA Corp Card Statement";
        CorpCardTrans: Record "EA Corp Card Trans";
    begin
        Initialize();
        CorpCard.Get('CORPCARD-0001');
        CorpCard.Rename('INTERNAL-CARD-ALPHA');
        SetCsvPayload('0001', false);

        RunImport(CsvProviderCodeTok, CorpCardStatement);

        CorpCardTestLib.FindTransInStatementByProviderTransId(CorpCardStatement."Statement Entry No.", CsvProviderCodeTok, 'RESOLVE-1', CorpCardTrans);
        Assert.AreEqual(CorpCard."Card Id", CorpCardTrans."Card Id", 'The internal card identifier must be resolved, not read from the file.');
        Assert.AreEqual('0001', CorpCardTrans."Card Last 4", 'Leading zeroes in the suffix must be preserved.');
        Assert.AreEqual(CorpCardTrans.Status::DraftCreated, CorpCardTrans.Status, 'A uniquely identified card must support draft creation.');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure XmlLastFourResolvesInternalId()
    var
        CorpCardStatement: Record "EA Corp Card Statement";
        CorpCardTrans: Record "EA Corp Card Trans";
    begin
        Initialize();
        SetXmlPayload('9001', false);

        RunImport(XmlProviderCodeTok, CorpCardStatement);

        CorpCardTestLib.FindTransInStatementByProviderTransId(CorpCardStatement."Statement Entry No.", XmlProviderCodeTok, 'RESOLVE-1', CorpCardTrans);
        Assert.AreEqual('XML-CARD-SAMPLE', CorpCardTrans."Card Id", 'Mapped XML must resolve the internal identifier from the suffix.');
        Assert.AreEqual('9001', CorpCardTrans."Card Last 4", 'Mapped XML must retain only the last four digits.');
        Assert.AreEqual(19.63, CorpCardTrans.Amount, 'Mapped XML must import the transaction amount from the parsed fields.');
        Assert.AreEqual('USD', CorpCardTrans."Currency Code", 'Mapped XML must import the transaction currency from the parsed fields.');
        Assert.AreEqual('Contoso Air', CorpCardTrans."Merchant Raw", 'Mapped XML must import the merchant from the parsed fields.');
        Assert.AreEqual('4511', CorpCardTrans.MCC, 'Mapped XML must import the MCC from the parsed fields.');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure XmlFallbackKeepsFieldValuesScopedToEachLine()
    var
        CorpCardProvider: Record "EA Corp Card Provider";
        CorpCardStatement: Record "EA Corp Card Statement";
        CorpCardTrans: Record "EA Corp Card Trans";
        DataExchFieldMapping: Record "Data Exch. Field Mapping";
        Payload: Text;
        TransactionXml: Text;
    begin
        Initialize();
        CorpCardProvider.Get(XmlProviderCodeTok);
        DataExchFieldMapping.SetRange("Data Exch. Def Code", CorpCardProvider."Data Exch Def Code");
        DataExchFieldMapping.SetRange("Data Exch. Line Def Code", CorpCardProvider."Data Exch Map Code");
        DataExchFieldMapping.SetRange("Table ID", Database::"EA Corp Card Trans");
        DataExchFieldMapping.SetFilter("Column No.", '%1|%2|%3', 2, 4, 8);
        DataExchFieldMapping.FindSet();
        repeat
            DataExchFieldMapping.Rename(
                DataExchFieldMapping."Data Exch. Def Code",
                DataExchFieldMapping."Data Exch. Line Def Code",
                DataExchFieldMapping."Table ID",
                DataExchFieldMapping."Column No.",
                CorpCardTrans.FieldNo("Merchant Norm"));
        until DataExchFieldMapping.Next() = 0;

        Payload := '<?xml version="1.0" encoding="utf-8"?><CorporateCardTransactions>' + BuildXmlRow('CACHE-1', '9001');
        TransactionXml := BuildXmlRow('CACHE-2', '9001');
        TransactionXml := TransactionXml.Replace('<MCC>4511</MCC>', '<MCC>7011</MCC>');
        TransactionXml := TransactionXml.Replace(
            '<PostingDate>' + Format(WorkDate(), 0, 9) + '</PostingDate>',
            '<PostingDate>' + Format(WorkDate() + 1, 0, 9) + '</PostingDate>');
        Payload += TransactionXml;
        TransactionXml := BuildXmlRow('CACHE-3', '9001');
        Payload += TransactionXml.Replace('<MCC>4511</MCC>', '') + '</CorporateCardTransactions>';
        CorpCardTestLib.SetProviderSourcePayload(XmlProviderCodeTok, Payload, 'Fallback-cache.xml');

        RunImport(XmlProviderCodeTok, CorpCardStatement);

        Assert.AreEqual(3, CorpCardStatement.Imported, 'Every row must import using fallback values from its own data exchange line.');
        CorpCardTestLib.FindTransInStatementByProviderTransId(CorpCardStatement."Statement Entry No.", XmlProviderCodeTok, 'CACHE-1', CorpCardTrans);
        Assert.AreEqual('9001', CorpCardTrans."Card Last 4", 'Named-column fallback must resolve the card suffix.');
        Assert.AreEqual('4511', CorpCardTrans.MCC, 'The first line must retain its MCC.');
        Assert.AreEqual(WorkDate(), CorpCardTrans."Posting Date", 'The first line must retain its posting date.');
        CorpCardTestLib.FindTransInStatementByProviderTransId(CorpCardStatement."Statement Entry No.", XmlProviderCodeTok, 'CACHE-2', CorpCardTrans);
        Assert.AreEqual('7011', CorpCardTrans.MCC, 'A later line must not reuse the first line''s MCC.');
        Assert.AreEqual(WorkDate() + 1, CorpCardTrans."Posting Date", 'A later line must not reuse the first line''s posting date.');
        CorpCardTestLib.FindTransInStatementByProviderTransId(CorpCardStatement."Statement Entry No.", XmlProviderCodeTok, 'CACHE-3', CorpCardTrans);
        Assert.AreEqual('', CorpCardTrans.MCC, 'A missing column must not retain a cached value from an earlier line.');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure UnknownSuffixDoesNotAbortOtherCsvRows()
    var
        CorpCardStatement: Record "EA Corp Card Statement";
    begin
        Initialize();
        SetCsvPayload('9999', true);

        RunImport(CsvProviderCodeTok, CorpCardStatement);

        AssertMixedImport(CorpCardStatement, 'No corporate card could be identified');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure BlockedCardDoesNotAbortOtherCsvRows()
    var
        CorpCard: Record "EA Corp Card";
        CorpCardStatement: Record "EA Corp Card Statement";
    begin
        Initialize();
        CorpCard.Get('CORPCARD-0001');
        CorpCard.Blocked := true;
        CorpCard.Modify(true);
        SetCsvPayload('0001', true);

        RunImport(CsvProviderCodeTok, CorpCardStatement);

        AssertMixedImport(CorpCardStatement, 'The corporate card is blocked.');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure CsvSuffixSelectsUnblockedCardWhenBlockedCardSharesDigits()
    var
        BlockedCard: Record "EA Corp Card";
        ActiveCard: Record "EA Corp Card";
        CorpCardStatement: Record "EA Corp Card Statement";
        CorpCardTrans: Record "EA Corp Card Trans";
    begin
        // [SCENARIO] CSV card resolution ignores blocked cards sharing an active card's suffix.
        Initialize();

        // [GIVEN] A blocked card sorts before an active card with the same suffix, and the CSV identifies that suffix.
        BlockedCard.Get('CORPCARD-0001');
        BlockedCard.Blocked := true;
        BlockedCard.Modify(true);
        ActiveCard.Get('CORPCARD-0003');
        ActiveCard."Expense User No." := BlockedCard."Expense User No.";
        ActiveCard."Masked Card No." := BlockedCard.GetIdentificationDigits();
        ActiveCard.Modify(true);
        SetCsvPayload('0001', false);

        // [WHEN] The CSV statement is imported.
        RunImport(CsvProviderCodeTok, CorpCardStatement);

        // [THEN] The row imports without ambiguity and creates a draft for the active card.
        Assert.AreEqual(1, CorpCardStatement.Imported, 'A blocked card sharing the suffix must not prevent CSV import.');
        Assert.AreEqual(0, CorpCardStatement.Rejected, 'The unique unblocked match must not be rejected as ambiguous.');
        CorpCardTestLib.FindTransInStatementByProviderTransId(CorpCardStatement."Statement Entry No.", CsvProviderCodeTok, 'RESOLVE-1', CorpCardTrans);
        Assert.AreEqual(ActiveCard."Card Id", CorpCardTrans."Card Id", 'Resolution must skip the blocked card even when it sorts before the unblocked card.');
        Assert.AreEqual(CorpCardTrans.Status::DraftCreated, CorpCardTrans.Status, 'The unblocked match must support draft creation.');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure XmlSuffixSelectsUnblockedCardWhenBlockedCardSharesDigits()
    var
        CorpCard: Record "EA Corp Card";
        BlockedCard: Record "EA Corp Card";
        CorpCardStatement: Record "EA Corp Card Statement";
        CorpCardTrans: Record "EA Corp Card Trans";
    begin
        // [SCENARIO] Mapped XML card resolution ignores blocked cards sharing an active card's suffix.
        Initialize();

        // [GIVEN] An active XML card has a blocked duplicate, and the XML identifies their shared suffix.
        CorpCard.Get('XML-CARD-SAMPLE');
        BlockedCard.Get(CorpCardTestLib.CreateAdditionalCard(CorpCard, CorpCard."Masked Card No."));
        BlockedCard.Blocked := true;
        BlockedCard.Modify(true);
        SetXmlPayload('9001', false);

        // [WHEN] The XML statement is imported.
        RunImport(XmlProviderCodeTok, CorpCardStatement);

        // [THEN] The row imports without ambiguity and creates a draft for the active card.
        Assert.AreEqual(1, CorpCardStatement.Imported, 'A blocked card sharing the suffix must not prevent mapped XML import.');
        Assert.AreEqual(0, CorpCardStatement.Rejected, 'The unique unblocked match must not be rejected as ambiguous.');
        CorpCardTestLib.FindTransInStatementByProviderTransId(CorpCardStatement."Statement Entry No.", XmlProviderCodeTok, 'RESOLVE-1', CorpCardTrans);
        Assert.AreEqual('XML-CARD-SAMPLE', CorpCardTrans."Card Id", 'Mapped XML must resolve the unblocked card, not the blocked duplicate.');
        Assert.AreEqual(CorpCardTrans.Status::DraftCreated, CorpCardTrans.Status, 'The unblocked match must support draft creation.');
    end;

    [Test]
    procedure SuffixWithOnlyBlockedMatchesReportsBlockedWithoutSelectingCard()
    var
        CorpCard: Record "EA Corp Card";
        CorpCardTrans: Record "EA Corp Card Trans";
        CorpCardValidateMgt: Codeunit "EA Corp Card Validate Mgt";
        ValidationReason: Text[250];
    begin
        // [SCENARIO] A suffix matching only blocked cards reports a blocked card rather than ambiguity.
        Initialize();

        // [GIVEN] A transaction's suffix matches two blocked cards.
        CorpCard.Get('CORPCARD-0001');
        CorpCard.Blocked := true;
        CorpCard.Modify(true);
        CorpCardTestLib.CreateAdditionalCard(CorpCard, CorpCard."Masked Card No.");
        CorpCardTrans."Provider Code" := CsvProviderCodeTok;
        CorpCardTrans."Provider Trans Id" := 'BLOCKED-DUPLICATES';
        CorpCardTrans."Trans Date" := WorkDate();
        CorpCardTrans."Card Last 4" := '0001';

        // [WHEN] The transaction is validated.
        Assert.IsFalse(CorpCardValidateMgt.ValidateTrans(CorpCardTrans, ValidationReason), 'Blocked matches must never resolve a card.');

        // [THEN] Validation reports a blocked card and leaves the internal card identifier empty.
        Assert.AreEqual('The corporate card is blocked.', ValidationReason, 'Only blocked matches must produce the blocked-card diagnostic, not ambiguity or no match.');
        Assert.AreEqual('', CorpCardTrans."Card Id", 'Rejected blocked matches must not populate the internal card identifier.');
    end;

    [Test]
    procedure SuffixResolutionIgnoresCardsOutsideTransactionValidityDates()
    var
        CorpCard: Record "EA Corp Card";
        UnavailableCard: Record "EA Corp Card";
        CorpCardTrans: Record "EA Corp Card Trans";
        CorpCardValidateMgt: Codeunit "EA Corp Card Validate Mgt";
        ValidationReason: Text[250];
    begin
        // [SCENARIO] Expired and future cards sharing the suffix do not make a valid same-day card ambiguous.
        Initialize();
        CorpCard.Get('CORPCARD-0001');
        CorpCard."Valid From" := WorkDate();
        CorpCard."Valid To" := WorkDate();
        CorpCard.Modify(true);
        UnavailableCard.Get(CorpCardTestLib.CreateAdditionalCard(CorpCard, CorpCard."Masked Card No."));
        UnavailableCard."Valid From" := 0D;
        UnavailableCard."Valid To" := WorkDate() - 1;
        UnavailableCard.Modify(true);
        UnavailableCard.Get(CorpCardTestLib.CreateAdditionalCard(CorpCard, CorpCard."Masked Card No."));
        UnavailableCard."Valid From" := WorkDate() + 1;
        UnavailableCard."Valid To" := 0D;
        UnavailableCard.Modify(true);
        CorpCardTrans."Provider Code" := CsvProviderCodeTok;
        CorpCardTrans."Provider Trans Id" := 'DATE-VALID-SUFFIX';
        CorpCardTrans."Trans Date" := WorkDate();
        CorpCardTrans."Card Last 4" := '0001';

        Assert.IsTrue(CorpCardValidateMgt.ValidateTrans(CorpCardTrans, ValidationReason), ValidationReason);

        CorpCardTrans.TestField("Card Id", CorpCard."Card Id");
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure ExpiredCardDoesNotAbortOtherCsvRows()
    var
        CorpCard: Record "EA Corp Card";
        CorpCardStatement: Record "EA Corp Card Statement";
    begin
        // [SCENARIO] An expired card produces a row exception while valid statement rows still import.
        Initialize();
        CorpCard.Get('CORPCARD-0001');
        CorpCard."Valid To" := WorkDate() - 1;
        CorpCard.Modify(true);
        SetCsvPayload('0001', true);

        RunImport(CsvProviderCodeTok, CorpCardStatement);

        AssertMixedImport(CorpCardStatement, 'is not valid on transaction date');
    end;

    [Test]
    procedure PreselectedCardRequiresTransactionWithinValidityDates()
    var
        CorpCard: Record "EA Corp Card";
        CorpCardTrans: Record "EA Corp Card Trans";
        CorpCardValidateMgt: Codeunit "EA Corp Card Validate Mgt";
        ValidationReason: Text[250];
    begin
        // [SCENARIO] An already resolved card accepts both boundary dates but not dates outside its validity period.
        Initialize();
        CorpCard.Get('CORPCARD-0001');
        CorpCard."Valid From" := WorkDate();
        CorpCard."Valid To" := WorkDate() + 1;
        CorpCard.Modify(true);
        CorpCardTrans."Provider Code" := CsvProviderCodeTok;
        CorpCardTrans."Provider Trans Id" := 'PRESELECTED-DATES';
        CorpCardTrans."Card Id" := CorpCard."Card Id";

        CorpCardTrans."Trans Date" := CorpCard."Valid From";
        Assert.IsTrue(CorpCardValidateMgt.ValidateTrans(CorpCardTrans, ValidationReason), ValidationReason);
        CorpCardTrans."Trans Date" := CorpCard."Valid To";
        Assert.IsTrue(CorpCardValidateMgt.ValidateTrans(CorpCardTrans, ValidationReason), ValidationReason);
        CorpCardTrans."Trans Date" := CorpCard."Valid From" - 1;
        Assert.IsFalse(CorpCardValidateMgt.ValidateTrans(CorpCardTrans, ValidationReason), 'A card must not match before its first valid day.');
        Assert.IsTrue(StrPos(ValidationReason, 'is not valid on transaction date') > 0, ValidationReason);
        CorpCardTrans."Trans Date" := CorpCard."Valid To" + 1;
        Assert.IsFalse(CorpCardValidateMgt.ValidateTrans(CorpCardTrans, ValidationReason), 'A card must not match after its last valid day.');
        Assert.IsTrue(StrPos(ValidationReason, 'is not valid on transaction date') > 0, ValidationReason);
    end;

    [Test]
    procedure ExpenseFallbackIgnoresBlockedExpiredAndFutureCards()
    var
        CorpCard: Record "EA Corp Card";
        UnavailableCard: Record "EA Corp Card";
        CorpCardTrans: Record "EA Corp Card Trans";
        Expense: Record Expense;
        CorpCardValidateMgt: Codeunit "EA Corp Card Validate Mgt";
        ValidationReason: Text[250];
    begin
        // [SCENARIO] Only available cards count toward ambiguity when resolving a transaction through an existing expense.
        Initialize();
        CreateMatchingExpense(Expense);
        CorpCard.Get('CORPCARD-0001');
        UnavailableCard.Get(CorpCardTestLib.CreateAdditionalCard(CorpCard, '1111'));
        UnavailableCard.Blocked := true;
        UnavailableCard.Modify(true);
        UnavailableCard.Get(CorpCardTestLib.CreateAdditionalCard(CorpCard, '2222'));
        UnavailableCard."Valid To" := WorkDate() - 1;
        UnavailableCard.Modify(true);
        UnavailableCard.Get(CorpCardTestLib.CreateAdditionalCard(CorpCard, '3333'));
        UnavailableCard."Valid From" := WorkDate() + 1;
        UnavailableCard.Modify(true);
        CorpCardTrans."Provider Code" := CsvProviderCodeTok;
        CorpCardTrans."Provider Trans Id" := 'EXPENSE-VALID-CARD';
        CorpCardTrans."Trans Date" := WorkDate();
        CorpCardTrans.Amount := Expense.Amount;
        CorpCardTrans."Currency Code" := Expense."Currency Code";

        Assert.IsTrue(CorpCardValidateMgt.ValidateTrans(CorpCardTrans, ValidationReason), ValidationReason);

        CorpCardTrans.TestField("Card Id", CorpCard."Card Id");
        CorpCardTrans.TestField("Expense Match No.", Expense."No.");
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure ExpiredCardAfterStagingDoesNotCreateDraft()
    var
        CorpCard: Record "EA Corp Card";
        CorpCardProvider: Record "EA Corp Card Provider";
        CorpCardStatement: Record "EA Corp Card Statement";
        CorpCardTrans: Record "EA Corp Card Trans";
        Expense: Record Expense;
        CorpCardDataExchProv: Codeunit "EA Corp Card Data Exch Prov";
        CorpCardExpenseWriter: Codeunit "EA Corp Card Expense Writer";
        CorpCardPostImportOrch: Codeunit "EA Corp Card Post Import Orch";
    begin
        // [SCENARIO] A card that expires after staging becomes an exception before expense matching or draft creation.
        Initialize();
        SetCsvPayload('0001', false);
        CorpCardProvider.Get(CsvProviderCodeTok);
        CorpCardTestLib.CreateStatement(CorpCardStatement, CsvProviderCodeTok, 'EXPIRED-AFTER-STAGING', 19.63, CorpCardStatement.Status::Importing);
        BindSubscription(CorpCardTestLib);
        CorpCardDataExchProv.Download(CorpCardStatement);
        UnbindSubscription(CorpCardTestLib);
        CorpCardDataExchProv.ParseToStaging(CorpCardStatement."Statement Entry No.");
        CorpCardStatement.Get(CorpCardStatement."Statement Entry No.");
        CorpCardStatement.Status := CorpCardStatement.Status::Imported;
        CorpCardStatement.Modify(true);
        CorpCard.Get('CORPCARD-0001');
        CorpCard."Valid To" := WorkDate() - 1;
        CorpCard.Modify(true);
        Commit();

        CorpCardPostImportOrch.ProcessStatementPostImport(CorpCardStatement."Statement Entry No.", CorpCardExpenseWriter);

        CorpCardTestLib.FindTransInStatementByProviderTransId(CorpCardStatement."Statement Entry No.", CsvProviderCodeTok, 'RESOLVE-1', CorpCardTrans);
        CorpCardTrans.TestField(Status, CorpCardTrans.Status::Exception);
        CorpCardTrans.TestField("Expense No.", '');
        Assert.IsTrue(StrPos(CorpCardTrans."Reject Reason", 'is not valid on transaction date') > 0, CorpCardTrans."Reject Reason");
        Assert.IsTrue(Expense.IsEmpty(), 'An invalid card must not create an expense draft.');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure AmbiguousSuffixNeverSelectsFirstCard()
    var
        CorpCard: Record "EA Corp Card";
        CorpCardStatement: Record "EA Corp Card Statement";
    begin
        Initialize();
        CorpCard.Get('CORPCARD-0003');
        CorpCard."Masked Card No." := '0001';
        CorpCard.Modify(true);
        SetCsvPayload('0001', true);

        RunImport(CsvProviderCodeTok, CorpCardStatement);

        AssertMixedImport(CorpCardStatement, 'More than one corporate card matches');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure SuffixResolutionIsProviderScoped()
    var
        CorpCard: Record "EA Corp Card";
        CorpCardStatement: Record "EA Corp Card Statement";
        CorpCardTrans: Record "EA Corp Card Trans";
    begin
        Initialize();
        CorpCard.Get('XML-CARD-SAMPLE');
        CorpCard."Masked Card No." := '0001';
        CorpCard.Modify(true);
        SetCsvPayload('0001', false);

        RunImport(CsvProviderCodeTok, CorpCardStatement);

        CorpCardTestLib.FindTransInStatementByProviderTransId(CorpCardStatement."Statement Entry No.", CsvProviderCodeTok, 'RESOLVE-1', CorpCardTrans);
        Assert.AreEqual('CORPCARD-0001', CorpCardTrans."Card Id", 'Another provider with the same suffix must not affect card identification.');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure FullNumberIsRejectedWithoutDisclosureInCsv()
    var
        CorpCardStatement: Record "EA Corp Card Statement";
    begin
        Initialize();
        SetCsvPayload('4111111111111111', true);

        RunImport(CsvProviderCodeTok, CorpCardStatement);

        AssertMixedImport(CorpCardStatement, 'Card identification must contain exactly 4 digits.');
        AssertNoFullNumberRetained(CorpCardStatement);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure FullNumberIsRejectedBeforeMappedFieldConversion()
    var
        CorpCardStatement: Record "EA Corp Card Statement";
    begin
        Initialize();
        SetXmlPayload('4111111111111111', true);

        RunImport(XmlProviderCodeTok, CorpCardStatement);

        AssertMixedImport(CorpCardStatement, 'Card identification must contain exactly 4 digits.');
        AssertNoFullNumberRetained(CorpCardStatement);
    end;

    [Test]
    procedure InternalCardIdentifierCannotBeMapped()
    var
        CorpCardProvider: Record "EA Corp Card Provider";
        CorpCardTrans: Record "EA Corp Card Trans";
        DataExchFieldMapping: Record "Data Exch. Field Mapping";
        CorpCardMapMgt: Codeunit "EA Corp Card Map Mgt";
    begin
        Initialize();
        CorpCardProvider.Get(CsvProviderCodeTok);
        DataExchFieldMapping."Data Exch. Def Code" := CorpCardProvider."Data Exch Def Code";
        DataExchFieldMapping."Data Exch. Line Def Code" := CorpCardProvider."Data Exch Map Code";
        DataExchFieldMapping."Table ID" := Database::"EA Corp Card Trans";
        DataExchFieldMapping."Field ID" := CorpCardTrans.FieldNo("Card Id");
        DataExchFieldMapping."Column No." := 2;
        DataExchFieldMapping.Insert(true);

        asserterror CorpCardMapMgt.ValidateMandatoryFieldMappings(CorpCardProvider);

        Assert.ExpectedError('is an internal field and cannot be imported');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure UniqueExpenseMatchLinksInsteadOfCreatingDraft()
    var
        CorpCardStatement: Record "EA Corp Card Statement";
        CorpCardTrans: Record "EA Corp Card Trans";
        Expense: Record Expense;
    begin
        // [SCENARIO] A missing card suffix is resolved through a unique existing expense without creating a duplicate.
        Initialize();

        // [GIVEN] One matching credit-card expense has no selected card and the CSV row has no suffix.
        CreateMatchingExpense(Expense);
        SetCsvPayload('', false);

        // [WHEN] The CSV statement is imported.
        RunImport(CsvProviderCodeTok, CorpCardStatement);

        // [THEN] The existing expense and inferred card are linked, with no additional draft.
        CorpCardTestLib.FindTransInStatementByProviderTransId(CorpCardStatement."Statement Entry No.", CsvProviderCodeTok, 'RESOLVE-1', CorpCardTrans);
        Assert.AreEqual('CORPCARD-0001', CorpCardTrans."Card Id", 'The card must be inferred from the unique matching expense user and provider.');
        Assert.AreEqual(Expense."No.", CorpCardTrans."Expense No.", 'AutoDraft must link the unique existing expense instead of creating a duplicate.');
        Assert.AreEqual(CorpCardTrans.Status::Matched, CorpCardTrans.Status, 'The fallback must finish as a matched transaction.');
        Expense.Get(Expense."No.");
        Assert.AreEqual(CorpCardTrans."Entry No.", Expense."Credit Card Feed No.", 'The reverse expense link must be established after import.');
        Assert.AreEqual(1, Expense.Count(), 'No additional draft may be created for a fallback match.');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure AmbiguousExpenseMatchIsRejected()
    var
        CorpCardStatement: Record "EA Corp Card Statement";
        Expense: Record Expense;
    begin
        // [SCENARIO] A missing card suffix cannot be resolved through multiple matching expenses.
        Initialize();

        // [GIVEN] Two expenses match the row without a suffix, alongside a valid row.
        CreateMatchingExpense(Expense);
        Clear(Expense);
        CreateMatchingExpense(Expense);
        SetCsvPayload('', true);

        // [WHEN] The CSV statement is imported.
        RunImport(CsvProviderCodeTok, CorpCardStatement);

        // [THEN] The ambiguous row is rejected with a diagnostic while the valid row imports.
        AssertMixedImport(CorpCardStatement, 'More than one expense or corporate card matches');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure ExpenseMatchWithMultipleCardsIsRejected()
    var
        CorpCard: Record "EA Corp Card";
        CorpCardStatement: Record "EA Corp Card Statement";
        Expense: Record Expense;
    begin
        // [SCENARIO] A unique expense cannot identify a card when its user has multiple cards with the provider.
        Initialize();

        // [GIVEN] A matching expense has no selected card, its user has two cards, and the CSV includes a valid row.
        CreateMatchingExpense(Expense);
        CorpCard.Get('CORPCARD-0001');
        CorpCard."Card Id" := CopyStr(Format(CreateGuid()), 1, MaxStrLen(CorpCard."Card Id"));
        CorpCard."Masked Card No." := '7777';
        CorpCard.Insert(true);
        SetCsvPayload('', true);

        // [WHEN] The CSV statement is imported.
        RunImport(CsvProviderCodeTok, CorpCardStatement);

        // [THEN] The ambiguous row is rejected with a diagnostic while the valid row imports.
        AssertMixedImport(CorpCardStatement, 'More than one expense or corporate card matches');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure SuppliedUnknownSuffixNeverFallsBackToExpense()
    var
        CorpCardStatement: Record "EA Corp Card Statement";
        Expense: Record Expense;
    begin
        // [SCENARIO] An unknown supplied suffix must not trigger expense-based card resolution.
        Initialize();

        // [GIVEN] An otherwise matching expense exists and the CSV contains an unknown suffix and a valid row.
        CreateMatchingExpense(Expense);
        SetCsvPayload('9999', true);

        // [WHEN] The CSV statement is imported.
        RunImport(CsvProviderCodeTok, CorpCardStatement);

        // [THEN] The unknown suffix is rejected, the valid row imports, and the existing expense remains unlinked.
        AssertMixedImport(CorpCardStatement, 'No corporate card could be identified');
        Expense.Get(Expense."No.");
        Assert.AreEqual(0, Expense."Credit Card Feed No.", 'A supplied unknown suffix must not be ignored to match another card.');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure MissingSuffixWithoutExpenseNeverSelectsFirstCard()
    var
        CorpCardStatement: Record "EA Corp Card Statement";
    begin
        Initialize();
        SetCsvPayload('', true);

        RunImport(CsvProviderCodeTok, CorpCardStatement);

        AssertMixedImport(CorpCardStatement, 'No corporate card could be identified');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure FallbackRequiresExactDateAndCurrency()
    var
        CorpCardStatement: Record "EA Corp Card Statement";
        Expense: Record Expense;
    begin
        // [SCENARIO] Expense-based card resolution requires both the transaction date and currency to match.
        Initialize();

        // [GIVEN] One expense has a different date and another has a different currency, alongside a valid CSV row.
        CreateMatchingExpense(Expense);
        Expense.Validate("Expense Date", WorkDate() - 1);
        Expense.Modify(true);
        Clear(Expense);
        CreateMatchingExpense(Expense);
        Expense.Validate("Currency Code", '');
        Expense.Modify(true);
        SetCsvPayload('', true);

        // [WHEN] The CSV statement is imported.
        RunImport(CsvProviderCodeTok, CorpCardStatement);

        // [THEN] Neither expense resolves the missing suffix, while the valid row imports.
        AssertMixedImport(CorpCardStatement, 'No corporate card could be identified');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure FallbackRejectsNonCreditCardExpenses()
    var
        CorpCardStatement: Record "EA Corp Card Statement";
        Expense: Record Expense;
        ExpensePaymentMethod: Record "Expense Payment Method";
    begin
        // [SCENARIO] Expense-based card resolution excludes expenses paid by non-credit-card methods.
        Initialize();

        // [GIVEN] An otherwise matching expense uses a non-credit-card payment method, alongside a valid CSV row.
        CreateMatchingExpense(Expense);
        ExpensePaymentMethod.SetFilter("Reimbursement Type", '<>%1', ExpensePaymentMethod."Reimbursement Type"::"Credit Card");
        Assert.IsTrue(ExpensePaymentMethod.FindFirst(), 'The fixture must provide a non-credit-card payment method.');
        Expense.Validate("Payment Method Code", ExpensePaymentMethod.Code);
        Expense.Modify(true);
        SetCsvPayload('', true);

        // [WHEN] The CSV statement is imported.
        RunImport(CsvProviderCodeTok, CorpCardStatement);

        // [THEN] The unresolved row is rejected, the valid row imports, and the expense remains unlinked.
        AssertMixedImport(CorpCardStatement, 'No corporate card could be identified');
        Expense.Get(Expense."No.");
        Assert.AreEqual(0, Expense."Credit Card Feed No.", 'A non-credit-card expense must not be linked by the fallback.');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure FallbackRejectsUnassignedExpenseAndCard()
    var
        CorpCard: Record "EA Corp Card";
        CorpCardStatement: Record "EA Corp Card Statement";
        Expense: Record Expense;
    begin
        // [SCENARIO] An expense and card without an assigned user cannot establish a fallback match.
        Initialize();

        // [GIVEN] An otherwise matching expense and card have no user, and the CSV includes a valid row.
        CreateMatchingExpense(Expense);
        Expense."Expense User No." := '';
        Expense.Modify(true);
        CorpCard.Get('CORPCARD-0001');
        CorpCard."Expense User No." := '';
        CorpCard.Modify(true);
        SetCsvPayload('', true);

        // [WHEN] The CSV statement is imported.
        RunImport(CsvProviderCodeTok, CorpCardStatement);

        // [THEN] The unresolved row is rejected, the valid row imports, and the expense remains unlinked.
        AssertMixedImport(CorpCardStatement, 'No corporate card could be identified');
        Expense.Get(Expense."No.");
        Assert.AreEqual(0, Expense."Credit Card Feed No.", 'An unassigned expense must not identify an unassigned card.');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure StaleExpenseCandidateDoesNotCreateDraft()
    var
        CorpCardProvider: Record "EA Corp Card Provider";
        CorpCardStatement: Record "EA Corp Card Statement";
        CorpCardTrans: Record "EA Corp Card Trans";
        Expense: Record Expense;
        CorpCardDataExchProv: Codeunit "EA Corp Card Data Exch Prov";
        CorpCardExpenseWriter: Codeunit "EA Corp Card Expense Writer";
        CorpCardPostImportOrch: Codeunit "EA Corp Card Post Import Orch";
    begin
        // [SCENARIO] An expense changed after staging must not be linked or replaced by a new draft.
        Initialize();

        // [GIVEN] A row without a suffix is staged against a matching expense whose amount is then changed.
        CreateMatchingExpense(Expense);
        SetCsvPayload('', false);
        CorpCardProvider.Get(CsvProviderCodeTok);
        CorpCardTestLib.CreateStatement(CorpCardStatement, CsvProviderCodeTok, 'STALE-MATCH', 19.63, CorpCardStatement.Status::Importing);
        BindSubscription(CorpCardTestLib);
        CorpCardDataExchProv.Download(CorpCardStatement);
        UnbindSubscription(CorpCardTestLib);
        CorpCardDataExchProv.ParseToStaging(CorpCardStatement."Statement Entry No.");
        CorpCardStatement.Get(CorpCardStatement."Statement Entry No.");
        CorpCardStatement.Status := CorpCardStatement.Status::Imported;
        CorpCardStatement.Modify(true);
        Expense.Validate(Amount, 20);
        Expense.Modify(true);
        Commit();

        // [WHEN] Post-import processing revalidates the staged expense candidate.
        CorpCardPostImportOrch.ProcessStatementPostImport(CorpCardStatement."Statement Entry No.", CorpCardExpenseWriter);

        // [THEN] The stale candidate becomes an exception and the original expense remains the only, unlinked expense.
        CorpCardTestLib.FindTransInStatementByProviderTransId(CorpCardStatement."Statement Entry No.", CsvProviderCodeTok, 'RESOLVE-1', CorpCardTrans);
        Assert.AreEqual(CorpCardTrans.Status::Exception, CorpCardTrans.Status, 'A changed fallback match must become a transaction-level exception.');
        Assert.AreEqual('', CorpCardTrans."Expense No.", 'A stale candidate must not be linked.');
        Assert.AreEqual(1, Expense.Count(), 'A stale fallback must not silently create a new draft.');
        Expense.Get(Expense."No.");
        Assert.AreEqual(0, Expense."Credit Card Feed No.", 'The original expense must remain unlinked.');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure FiveDigitCsvDistinguishesCardsSharingLastFour()
    var
        CorpCard: Record "EA Corp Card";
        CorpCardProvider: Record "EA Corp Card Provider";
        CorpCardStatement: Record "EA Corp Card Statement";
        CorpCardTrans: Record "EA Corp Card Trans";
    begin
        // [SCENARIO] A legacy CSV mapping preserves five identification digits to distinguish cards sharing their last four.
        Initialize();

        // [GIVEN] A five-digit provider has cards ending in 00001 and 10001, and the CSV maps 00001 to the legacy field.
        CorpCardProvider.Get(CsvProviderCodeTok);
        CorpCardProvider."No. of Identification Digits" := CorpCardProvider."No. of Identification Digits"::"5";
        CorpCardProvider.Modify();
        CorpCard.Get('CORPCARD-0001');
        CorpCard."Masked Card No." := '****00001';
        CorpCard.Modify();
        CorpCardTestLib.CreateAdditionalCard(CorpCard, '****10001');
        SetSuffixFieldMapping(CsvProviderCodeTok, CorpCardTrans.FieldNo("Card Last 4"));
        SetCsvPayload('00001', false);

        // [WHEN] The CSV statement is imported.
        RunImport(CsvProviderCodeTok, CorpCardStatement);

        // [THEN] All five digits select the correct card and create a draft, while the legacy field retains only four digits.
        CorpCardTestLib.FindTransInStatementByProviderTransId(CorpCardStatement."Statement Entry No.", CsvProviderCodeTok, 'RESOLVE-1', CorpCardTrans);
        Assert.AreEqual('CORPCARD-0001', CorpCardTrans."Card Id", 'All five configured digits must identify the card.');
        Assert.AreEqual('00001', CorpCardTrans."Card Identification Digits", 'Legacy CSV mappings must preserve all five digits, including leading zeroes.');
        Assert.AreEqual('0001', CorpCardTrans."Card Last 4", 'The legacy field must retain only the last four digits.');
        Assert.AreEqual(CorpCardTrans.Status::DraftCreated, CorpCardTrans.Status, 'A five-digit suffix must support draft creation.');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure SixDigitXmlDistinguishesCardsSharingLastFour()
    var
        CorpCard: Record "EA Corp Card";
        CorpCardProvider: Record "EA Corp Card Provider";
        CorpCardStatement: Record "EA Corp Card Statement";
        CorpCardTrans: Record "EA Corp Card Trans";
    begin
        // [SCENARIO] Mapped XML preserves six identification digits to distinguish cards sharing their last four.
        Initialize();

        // [GIVEN] A six-digit provider has cards ending in 009001 and 109001, and the XML identifies 009001.
        CorpCardProvider.Get(XmlProviderCodeTok);
        CorpCardProvider."No. of Identification Digits" := CorpCardProvider."No. of Identification Digits"::"6";
        CorpCardProvider.Modify();
        CorpCard.Get('XML-CARD-SAMPLE');
        CorpCard."Masked Card No." := '****009001';
        CorpCard.Modify();
        CorpCardTestLib.CreateAdditionalCard(CorpCard, '****109001');
        SetSuffixFieldMapping(XmlProviderCodeTok, CorpCardTrans.FieldNo("Card Identification Digits"));
        SetXmlPayload('009001', false);

        // [WHEN] The XML statement is imported.
        RunImport(XmlProviderCodeTok, CorpCardStatement);

        // [THEN] All six digits select the correct card and create a draft, while the legacy field retains only four digits.
        CorpCardTestLib.FindTransInStatementByProviderTransId(CorpCardStatement."Statement Entry No.", XmlProviderCodeTok, 'RESOLVE-1', CorpCardTrans);
        Assert.AreEqual('XML-CARD-SAMPLE', CorpCardTrans."Card Id", 'All six configured digits must identify the card.');
        Assert.AreEqual('009001', CorpCardTrans."Card Identification Digits", 'Mapped XML must not truncate six-digit suffixes.');
        Assert.AreEqual('9001', CorpCardTrans."Card Last 4", 'The legacy field must retain only the last four digits.');
        Assert.AreEqual(CorpCardTrans.Status::DraftCreated, CorpCardTrans.Status, 'A six-digit suffix must support draft creation.');
    end;

    [Test]
    procedure LegacyFourDigitsCannotResolveSixDigitProvider()
    var
        CorpCardProvider: Record "EA Corp Card Provider";
        CorpCardTrans: Record "EA Corp Card Trans";
        CorpCardValidateMgt: Codeunit "EA Corp Card Validate Mgt";
        ValidationReason: Text[250];
    begin
        // [SCENARIO] A legacy four-digit suffix cannot bypass a provider's six-digit identification requirement.
        Initialize();

        // [GIVEN] A six-digit provider's transaction contains only the legacy four-digit suffix.
        CorpCardProvider.Get(CsvProviderCodeTok);
        CorpCardProvider."No. of Identification Digits" := CorpCardProvider."No. of Identification Digits"::"6";
        CorpCardProvider.Modify();
        CorpCardTrans."Provider Code" := CsvProviderCodeTok;
        CorpCardTrans."Provider Trans Id" := 'LEGACY-4';
        CorpCardTrans."Trans Date" := WorkDate();
        CorpCardTrans."Card Last 4" := '0001';

        // [WHEN] The transaction is validated.
        // [THEN] Validation requires six digits and does not resolve a card.
        Assert.IsFalse(CorpCardValidateMgt.ValidateTrans(CorpCardTrans, ValidationReason), 'A legacy four-digit suffix must not bypass the configured six-digit length.');
        Assert.IsTrue(StrPos(ValidationReason, 'exactly 6 digits') > 0, 'The diagnostic must require all configured digits.');
        Assert.AreEqual('', CorpCardTrans."Card Id", 'Insufficient identification digits must not resolve a card.');
    end;

    [Test]
    procedure ConfiguredSuffixRejectsWrongLengthsAndNonDigits()
    var
        CorpCardProvider: Record "EA Corp Card Provider";
        CorpCardTrans: Record "EA Corp Card Trans";
        CorpCardValidateMgt: Codeunit "EA Corp Card Validate Mgt";
        InvalidSuffixes: List of [Text];
        CardSuffix: Text;
        ValidationReason: Text[250];
    begin
        // [SCENARIO] Card identification accepts only the configured number of numeric digits.
        Initialize();

        // [GIVEN] A five-digit provider receives suffixes that are too short, too long, nonnumeric, or full card numbers.
        CorpCardProvider.Get(CsvProviderCodeTok);
        CorpCardProvider."No. of Identification Digits" := CorpCardProvider."No. of Identification Digits"::"5";
        CorpCardProvider.Modify();
        CorpCardTrans."Provider Code" := CsvProviderCodeTok;
        InvalidSuffixes.Add('0001');
        InvalidSuffixes.Add('000001');
        InvalidSuffixes.Add('00A01');
        InvalidSuffixes.Add('4111111111111111');
        foreach CardSuffix in InvalidSuffixes do begin
            // [WHEN] The invalid suffix is assigned to the transaction.
            // [THEN] Validation requires five digits and leaves both identification fields empty.
            Assert.IsFalse(CorpCardValidateMgt.TrySetCardLast4(CardSuffix, CorpCardTrans, ValidationReason), 'Only exactly five numeric digits may be accepted.');
            Assert.IsTrue(StrPos(ValidationReason, 'exactly 5 digits') > 0, 'The diagnostic must state the configured length.');
            Assert.AreEqual('', CorpCardTrans."Card Last 4", 'An invalid suffix must not be copied into staging.');
            Assert.AreEqual('', CorpCardTrans."Card Identification Digits", 'An invalid suffix must not be copied into the new field.');
        end;
    end;

    [Test]
    procedure ProviderSuffixValidationAndClearingFlow()
    var
        CorpCardProvider: Record "EA Corp Card Provider";
        CorpCardTrans: Record "EA Corp Card Trans";
        CorpCardValidateMgt: Codeunit "EA Corp Card Validate Mgt";
        ValidationReason: Text[250];
    begin
        // [SCENARIO] An identification-validation flow switches from CSV to XML, preserves accepted digits on invalid input, and finally clears identification.
        Initialize();

        // [GIVEN] CSV requires five identification digits and XML requires six.
        CorpCardProvider.Get(CsvProviderCodeTok);
        CorpCardProvider."No. of Identification Digits" := CorpCardProvider."No. of Identification Digits"::"5";
        CorpCardProvider.Modify();
        CorpCardProvider.Get(XmlProviderCodeTok);
        CorpCardProvider."No. of Identification Digits" := CorpCardProvider."No. of Identification Digits"::"6";
        CorpCardProvider.Modify();

        // [WHEN] The flow starts by assigning five-digit and six-digit suffixes to a CSV transaction.
        // [THEN] Only five digits are accepted, preserving the full suffix and its legacy last four digits.
        CorpCardTrans."Provider Code" := CsvProviderCodeTok;
        Assert.IsTrue(CorpCardValidateMgt.TrySetCardLast4('00001', CorpCardTrans, ValidationReason), 'The CSV provider must accept five digits.');
        Assert.AreEqual('00001', CorpCardTrans.GetIdentificationDigits(), 'Full identification must take precedence over the legacy trailing four digits.');
        Assert.AreEqual('0001', CorpCardTrans."Card Last 4", 'The legacy field must contain the trailing four digits.');
        Assert.IsFalse(CorpCardValidateMgt.TrySetCardLast4('000001', CorpCardTrans, ValidationReason), 'Another provider using six digits must not change CSV validation.');
        Assert.AreEqual('00001', CorpCardTrans.GetIdentificationDigits(), 'Invalid input must preserve the CSV identification before switching providers.');

        // [WHEN] The same transaction switches to XML and receives six-digit and five-digit suffixes.
        // [THEN] Six digits are accepted, and invalid input leaves the previously accepted identification unchanged.
        CorpCardTrans."Provider Code" := XmlProviderCodeTok;
        Assert.IsTrue(CorpCardValidateMgt.TrySetCardLast4('000001', CorpCardTrans, ValidationReason), 'The XML provider must accept six digits.');
        Assert.AreEqual('000001', CorpCardTrans."Card Identification Digits", 'The new field must retain all six digits.');
        Assert.AreEqual('0001', CorpCardTrans."Card Last 4", 'The legacy field must not widen to hold the full identification.');
        Assert.IsFalse(CorpCardValidateMgt.TrySetCardLast4('00001', CorpCardTrans, ValidationReason), 'Another provider using five digits must not change XML validation.');
        Assert.AreEqual('000001', CorpCardTrans.GetIdentificationDigits(), 'Invalid input must not overwrite previously accepted identification digits.');

        // [WHEN] The flow finishes by clearing identification to allow expense-based resolution.
        // [THEN] Both the full identification and the legacy suffix are cleared.
        Assert.IsTrue(CorpCardValidateMgt.TrySetCardLast4('', CorpCardTrans, ValidationReason), 'Empty identification must still support expense-based resolution.');
        Assert.AreEqual('', CorpCardTrans."Card Identification Digits", 'Clearing identification must clear the new field.');
        Assert.AreEqual('', CorpCardTrans."Card Last 4", 'Clearing identification must not leave a stale legacy suffix.');
    end;

    [Test]
    procedure SixDigitAmbiguityDoesNotResolveCard()
    var
        CorpCard: Record "EA Corp Card";
        CorpCardProvider: Record "EA Corp Card Provider";
        CorpCardTrans: Record "EA Corp Card Trans";
        CorpCardValidateMgt: Codeunit "EA Corp Card Validate Mgt";
        ValidationReason: Text[250];
    begin
        // [SCENARIO] Duplicate six-digit suffixes are ambiguous and cannot resolve a card.
        Initialize();

        // [GIVEN] A six-digit provider has two cards matching the transaction's full suffix.
        CorpCardProvider.Get(CsvProviderCodeTok);
        CorpCardProvider."No. of Identification Digits" := CorpCardProvider."No. of Identification Digits"::"6";
        CorpCardProvider.Modify();
        CorpCard.Get('CORPCARD-0001');
        CorpCard."Masked Card No." := '****000001';
        CorpCard.Modify();
        CorpCardTestLib.CreateAdditionalCard(CorpCard, CorpCard."Masked Card No.");
        CorpCardTrans."Provider Code" := CsvProviderCodeTok;
        CorpCardTrans."Provider Trans Id" := 'AMBIGUOUS-6';
        CorpCardTrans."Trans Date" := WorkDate();
        CorpCardTrans."Card Identification Digits" := '000001';

        // [WHEN] The transaction is validated.
        // [THEN] Validation reports ambiguity and leaves the internal card identifier empty.
        Assert.IsFalse(CorpCardValidateMgt.ValidateTrans(CorpCardTrans, ValidationReason), 'Duplicate six-digit suffixes must not select a card.');
        Assert.IsTrue(StrPos(ValidationReason, 'More than one corporate card matches') > 0, 'The diagnostic must identify ambiguity.');
        Assert.AreEqual('', CorpCardTrans."Card Id", 'An ambiguous suffix must not populate the internal card identifier.');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure LegacyEnsureCardAndCreateTransactionFlow()
    var
        CorpCard: Record "EA Corp Card";
        CorpCardTrans: Record "EA Corp Card Trans";
        ExpenseUser: Record "Expense User";
        ExpenseTestHandlerAPI: Codeunit "Expense Test Handler API";
        Response: JsonObject;
        Value: JsonToken;
    begin
        // [SCENARIO] A legacy-service flow ensures a four-digit card and then creates a draft transaction for that same card.
        Initialize();

        // [GIVEN] An expense user has a card ending in 0001 on a four-digit provider.
        CorpCard.Get('CORPCARD-0001');
        ExpenseUser.Get(CorpCard."Expense User No.");

        // [WHEN] The flow first ensures the user's card through the original service.
        Response.ReadFrom(ExpenseTestHandlerAPI.EnsureCorporateCard(ExpenseUser.SystemId, '0001'));

        // [THEN] It returns the existing card.
        Response.Get('cardId', Value);
        Assert.AreEqual(CorpCard."Card Id", Value.AsValue().AsText(), 'The original service must reuse the four-digit card.');

        // [WHEN] The flow then creates a transaction for the ensured card through the original service.
        Response.ReadFrom(ExpenseTestHandlerAPI.CreateCorporateCardTransaction(
            ExpenseUser.SystemId, '0001', WorkDate(), 19.63, 'USD', 'Contoso Air', '4511', 'LEGACY-SERVICE-4'));

        // [THEN] A draft is created for that card without changing its four-digit identification.
        Response.Get('transactionEntryNo', Value);
        CorpCardTrans.Get(Value.AsValue().AsInteger());
        CorpCardTrans.TestField("Card Id", CorpCard."Card Id");
        CorpCardTrans.TestField("Card Last 4", '0001');
        Assert.AreEqual('0001', CorpCardTrans.GetIdentificationDigits(), 'The original transaction service must retain all four digits.');
        CorpCardTrans.TestField(Status, CorpCardTrans.Status::DraftCreated);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure FiveDigitCardServicesPreserveLeadingZeroes()
    begin
        // [SCENARIO] Versioned card services support five identification digits without truncation.
        // [GIVEN] The CSV provider requires five identification digits.
        // [WHEN] A card and transaction are created through the V2 services using 00001.
        // [THEN] Both retain all five digits, and the transaction's legacy field retains only the last four.
        CheckVersionedCardServices(Enum::"EA Corp Card ID Length"::"5", '00001');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure SixDigitCardServicesPreserveLeadingZeroes()
    begin
        // [SCENARIO] Versioned card services support six identification digits without truncation.
        // [GIVEN] The CSV provider requires six identification digits.
        // [WHEN] A card and transaction are created through the V2 services using 000001.
        // [THEN] Both retain all six digits, and the transaction's legacy field retains only the last four.
        CheckVersionedCardServices(Enum::"EA Corp Card ID Length"::"6", '000001');
    end;

    local procedure CheckVersionedCardServices(IdentificationLength: Enum "EA Corp Card ID Length"; IdentificationDigits: Text[6])
    var
        CorpCard: Record "EA Corp Card";
        CorpCardProvider: Record "EA Corp Card Provider";
        CorpCardTrans: Record "EA Corp Card Trans";
        ExpenseUser: Record "Expense User";
        ExpenseTestHandlerAPI: Codeunit "Expense Test Handler API";
        Response: JsonObject;
        Value: JsonToken;
    begin
        Initialize();
        CorpCard.Get('CORPCARD-0001');
        ExpenseUser.Get(CorpCard."Expense User No.");
        CorpCardProvider.Get(CsvProviderCodeTok);
        CorpCardProvider."No. of Identification Digits" := IdentificationLength;
        CorpCardProvider.Modify();

        Response.ReadFrom(ExpenseTestHandlerAPI.EnsureCorporateCardV2(ExpenseUser.SystemId, IdentificationDigits));

        Response.Get('cardId', Value);
        CorpCard.Get(Value.AsValue().AsText());
        CorpCard.TestField("Expense User No.", ExpenseUser."No.");
        CorpCard.TestField("Masked Card No.", IdentificationDigits);
        Response.Get('identificationDigits', Value);
        Assert.AreEqual(IdentificationDigits, Value.AsValue().AsText(), 'The V2 card service must return all configured digits.');

        Response.ReadFrom(ExpenseTestHandlerAPI.CreateCorporateCardTransactionV2(
            ExpenseUser.SystemId, IdentificationDigits, WorkDate(), 19.63, 'USD', 'Contoso Air', '4511', 'VERSIONED-SERVICE'));

        Response.Get('transactionEntryNo', Value);
        CorpCardTrans.Get(Value.AsValue().AsInteger());
        CorpCardTrans.TestField("Card Id", CorpCard."Card Id");
        Assert.AreEqual(IdentificationDigits, CorpCardTrans.GetIdentificationDigits(), 'The V2 transaction service must import all configured digits.');
        CorpCardTrans.TestField("Card Last 4", CopyStr(IdentificationDigits, StrLen(IdentificationDigits) - 3));
        CorpCardTrans.TestField(Status, CorpCardTrans.Status::DraftCreated);
    end;

    local procedure Initialize()
    var
        GeneralLedgerSetup: Record "General Ledger Setup";
    begin
        Clear(CorpCardTestLib);
        CorpCardTestLib.InitializeCorpCardData();
        LibraryExpense.SetupNumberSeriesInExpenseMgmt();
        GeneralLedgerSetup.Get();
        GeneralLedgerSetup."LCY Code" := 'EUR';
        GeneralLedgerSetup.Modify(true);
    end;

    local procedure CreateMatchingExpense(var Expense: Record Expense)
    var
        CorpCard: Record "EA Corp Card";
        ExpensePaymentMethod: Record "Expense Payment Method";
    begin
        CorpCard.Get('CORPCARD-0001');
        LibraryExpense.CreateExpense(Expense, CorpCard."Expense User No.", 'AIRLINE', '', '', false, 'USD', 19.63);
        LibraryExpense.FindExpensePaymentMethod(ExpensePaymentMethod, ExpensePaymentMethod."Reimbursement Type"::"Credit Card");
        Expense.Validate("Payment Method Code", ExpensePaymentMethod.Code);
        Expense.Validate("Corporate Card Id", '');
        Expense.Modify(true);
    end;

    local procedure SetSuffixFieldMapping(ProviderCode: Code[20]; FieldId: Integer)
    var
        CorpCardProvider: Record "EA Corp Card Provider";
        DataExchFieldMapping: Record "Data Exch. Field Mapping";
    begin
        CorpCardProvider.Get(ProviderCode);
        DataExchFieldMapping.SetRange("Data Exch. Def Code", CorpCardProvider."Data Exch Def Code");
        DataExchFieldMapping.SetRange("Data Exch. Line Def Code", CorpCardProvider."Data Exch Map Code");
        DataExchFieldMapping.SetRange("Table ID", Database::"EA Corp Card Trans");
        DataExchFieldMapping.SetRange("Column No.", 2);
        DataExchFieldMapping.FindFirst();
        if DataExchFieldMapping."Field ID" <> FieldId then
            DataExchFieldMapping.Rename(
                DataExchFieldMapping."Data Exch. Def Code",
                DataExchFieldMapping."Data Exch. Line Def Code",
                DataExchFieldMapping."Table ID",
                DataExchFieldMapping."Column No.",
                FieldId);
    end;

    local procedure SetCsvPayload(CardLast4: Text; IncludeValidRow: Boolean)
    var
        CsvPayload: TextBuilder;
    begin
        CsvPayload.AppendLine('ProviderTransId,CardLast4,TransDate,PostingDate,Amount,CurrencyCode,MerchantRaw,MCC,Country,Notes');
        CsvPayload.AppendLine(BuildCsvRow('RESOLVE-1', CardLast4));
        if IncludeValidRow then
            CsvPayload.AppendLine(BuildCsvRow('RESOLVE-2', '0002'));
        CorpCardTestLib.SetProviderSourcePayload(CsvProviderCodeTok, CsvPayload.ToText(), 'Card-resolution.csv');
    end;

    local procedure BuildCsvRow(ProviderTransId: Text; CardLast4: Text): Text
    begin
        exit(ProviderTransId + ',' + CardLast4 + ',' + Format(WorkDate(), 0, 9) + ',' + Format(WorkDate(), 0, 9) + ',19.63,USD,Contoso Air,4511,US,Card resolution');
    end;

    local procedure SetXmlPayload(CardLast4: Text; IncludeValidRow: Boolean)
    var
        Payload: Text;
    begin
        Payload := '<?xml version="1.0" encoding="utf-8"?><CorporateCardTransactions>' + BuildXmlRow('RESOLVE-1', CardLast4);
        if IncludeValidRow then
            Payload += BuildXmlRow('RESOLVE-2', '9001');
        Payload += '</CorporateCardTransactions>';
        CorpCardTestLib.SetProviderSourcePayload(XmlProviderCodeTok, Payload, 'Card-resolution.xml');
    end;

    local procedure BuildXmlRow(ProviderTransId: Text; CardLast4: Text): Text
    begin
        exit(
            '<Transaction><ProviderTransId>' + ProviderTransId + '</ProviderTransId><CardLast4>' + CardLast4 +
            '</CardLast4><TransDate>' + Format(WorkDate(), 0, 9) + '</TransDate><PostingDate>' + Format(WorkDate(), 0, 9) +
            '</PostingDate><Amount>19.63</Amount><CurrencyCode>USD</CurrencyCode><MerchantRaw>Contoso Air</MerchantRaw><MCC>4511</MCC><Country>US</Country></Transaction>');
    end;

    local procedure RunImport(ProviderCode: Code[20]; var CorpCardStatement: Record "EA Corp Card Statement")
    var
        CorpCardException: Record "EA Corp Card Exception";
        CorpCardProvider: Record "EA Corp Card Provider";
        CorpCardImportOrch: Codeunit "EA Corp Card Import Orch";
    begin
        CorpCardProvider.Get(ProviderCode);
        BindSubscription(CorpCardTestLib);
        CorpCardImportOrch.RunProvider(CorpCardProvider, false);
        UnbindSubscription(CorpCardTestLib);
        CorpCardProvider.Get(ProviderCode);
        CorpCardStatement.Get(CorpCardProvider."Last Statement Entry No.");
        if CorpCardStatement.Status = CorpCardStatement.Status::Failed then begin
            CorpCardException.SetRange("Statement Entry No.", CorpCardStatement."Statement Entry No.");
            if CorpCardException.FindFirst() then
                Assert.Fail(CorpCardException.Message);
            Assert.Fail('The import failed without a row diagnostic.');
        end;
    end;

    local procedure AssertMixedImport(CorpCardStatement: Record "EA Corp Card Statement"; ExpectedReason: Text)
    var
        CorpCardException: Record "EA Corp Card Exception";
    begin
        Assert.AreEqual(CorpCardStatement.Status::Imported, CorpCardStatement.Status, 'An invalid card must not abort other valid rows.');
        Assert.AreEqual(1, CorpCardStatement.Imported, 'Only the valid row must be imported.');
        Assert.AreEqual(1, CorpCardStatement.Rejected, 'The invalid row must be rejected.');
        Assert.AreEqual(1, CorpCardStatement.Exceptions, 'The invalid row must retain its diagnostic.');
        CorpCardException.SetRange("Statement Entry No.", CorpCardStatement."Statement Entry No.");
        Assert.IsTrue(CorpCardException.FindFirst(), 'The invalid row must have an exception.');
        Assert.IsTrue(StrPos(CorpCardException.Message, ExpectedReason) > 0, 'Unexpected card-resolution diagnostic: ' + CorpCardException.Message);
    end;

    local procedure AssertNoFullNumberRetained(CorpCardStatement: Record "EA Corp Card Statement")
    var
        CorpCardException: Record "EA Corp Card Exception";
        CorpCardTrans: Record "EA Corp Card Trans";
    begin
        CorpCardException.SetRange("Statement Entry No.", CorpCardStatement."Statement Entry No.");
        CorpCardException.FindSet();
        repeat
            Assert.AreEqual(0, StrPos(CorpCardException.Message, '4111111111111111'), 'Validation diagnostics must not disclose a supplied full card number.');
        until CorpCardException.Next() = 0;
        CorpCardTrans.SetRange("Statement Entry No.", CorpCardStatement."Statement Entry No.");
        CorpCardTrans.FindSet();
        repeat
            Assert.AreEqual(0, StrPos(CorpCardTrans."Card Id", '4111111111111111'), 'Imported internal card identifiers must not contain the supplied full number.');
            Assert.AreEqual(4, StrLen(CorpCardTrans."Card Last 4"), 'Only the accepted four-digit suffix may be staged.');
            Assert.AreEqual(CorpCardTrans."Card Last 4", CorpCardTrans.GetIdentificationDigits(), 'The new field must not retain an invalid full card number.');
        until CorpCardTrans.Next() = 0;
        CorpCardTestLib.AssertNoSourceFile(CorpCardStatement);
    end;
}
