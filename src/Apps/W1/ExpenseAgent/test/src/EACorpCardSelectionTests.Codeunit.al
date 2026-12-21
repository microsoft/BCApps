// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Test.ExpenseAgent;

using Microsoft.Bank.BankAccount;
using Microsoft.Bank.Ledger;
using Microsoft.ExpenseAgent;
using Microsoft.Finance.GeneralLedger.Ledger;
using Microsoft.Finance.VAT.Ledger;
using Microsoft.Foundation.NoSeries;
using System.IO;
using System.Utilities;

// [FEATURE] [Expense Agent] [Corporate Card]
codeunit 148364 EACorpCardSelectionTests
{
    Subtype = Test;
    TestType = IntegrationTest;
    TestPermissions = Disabled;
    RequiredTestIsolation = Codeunit;

    var
        Assert: Codeunit Assert;
        CorpCardTestLib: Codeunit EACorpCardTestLib;
        LibraryExpense: Codeunit "Library - Expense";
        LinkedReportLineCannotDeleteErr: Label 'Expense report %1 line %2 cannot be deleted because it is linked to corporate card transaction %3.', Comment = '%1 = expense report number, %2 = report line number, %3 = corporate card transaction entry number';
        CardLineSourceFieldCannotChangeErr: Label '%1 cannot be changed on an expense report line linked to a corporate card transaction.', Comment = '%1 = field caption';
        CardExpenseFieldCannotChangeErr: Label '%1 cannot be changed on an expense linked to a corporate card transaction.', Comment = '%1 = field caption';
        CannotDeleteFeedLinkedExpenseErr: Label 'You cannot delete expense %1 because it is linked to corporate card transaction %2.', Comment = '%1 = expense number, %2 = corporate card transaction entry number';
        CannotDeleteWithExpenseReportErr: Label 'You cannot delete expense %1 because it is associated with expense report %2.', Comment = '%1 = Expense No., %2 = Expense Report No.';
        CardDigitCountErr: Label 'must contain exactly %1 digits', Comment = '%1 = required number of card identification digits';

    [Test]
    procedure NonEvaluationDefaultsDoNotCreateDemoCards()
    var
        CorpCard: Record "EA Corp Card";
        CorpCardProvider: Record "EA Corp Card Provider";
        DataExchDef: Record "Data Exch. Def";
        CreateCorpCardSetup: Codeunit "EA Create Corp Card Setup";
    begin
        // [SCENARIO] Normal setup remains available without generating demo cards in a non-evaluation company.
        Initialize();
        InitializeDefaultBankAccount();
        CorpCard.DeleteAll();
        CorpCardTestLib.SetEvaluationCompany(false);

        CreateCorpCardSetup.CreateDefaults();

        Assert.IsTrue(CorpCard.IsEmpty(), 'Default setup must not create demo card links in a non-evaluation company.');
        CorpCardProvider.SetFilter(Code, '%1|%2', 'CORPCARDCSV', 'CORPCARDXML');
        Assert.AreEqual(2, CorpCardProvider.Count(), 'Both standard providers must remain available.');
        CorpCardProvider.FindSet();
        repeat
            CorpCardProvider.TestField("Corp Card ID No. Series");
            DataExchDef.Get(CorpCardProvider."Data Exch Def Code");
        until CorpCardProvider.Next() = 0;
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure NonEvaluationCompanyRejectsDirectSampleCreation()
    var
        CorpCardStatement: Record "EA Corp Card Statement";
        SecondCorpCardStatement: Record "EA Corp Card Statement";
        CorpCardTrans: Record "EA Corp Card Trans";
        ExpenseAgentSetup: Record "Expense Agent Setup";
        GLEntry: Record "G/L Entry";
        CreateCorpCardSetup: Codeunit "EA Create Corp Card Setup";
        GLEntryCount: Integer;
    begin
        // [SCENARIO] Direct calls fail before sample imports, posting, or company-wide policy changes.
        Initialize();
        CorpCardTestLib.SetEvaluationCompany(false);
        ExpenseAgentSetup.Get();
        ExpenseAgentSetup."Require Corporate Card" := false;
        ExpenseAgentSetup.Modify(true);
        GLEntryCount := GLEntry.Count();
        Commit();

        asserterror CreateCorpCardSetup.CreateSampleScenario('CORPCARDCSV');
        Assert.ExpectedError('Corporate card samples can only be created in an evaluation company.');
        asserterror CreateCorpCardSetup.ImportSampleStatements('CORPCARDXML', CorpCardStatement, SecondCorpCardStatement);
        Assert.ExpectedError('Corporate card samples can only be created in an evaluation company.');

        Assert.IsTrue(CorpCardStatement.IsEmpty(), 'Rejected sample creation must not import statements.');
        Assert.IsTrue(CorpCardTrans.IsEmpty(), 'Rejected sample creation must not import transactions.');
        Assert.AreEqual(GLEntryCount, GLEntry.Count(), 'Rejected sample creation must not post ledger entries.');
        ExpenseAgentSetup.Get();
        ExpenseAgentSetup.TestField("Require Corporate Card", false);
    end;

    [Test]
    procedure DefaultProviderSetupUsesNeutralShortNames()
    var
        CsvProvider: Record "EA Corp Card Provider";
        XmlProvider: Record "EA Corp Card Provider";
        CreateCorpCardSetup: Codeunit "EA Create Corp Card Setup";
    begin
        // [SCENARIO] Generic providers do not imply a particular card network.
        Initialize();

        // [GIVEN] Default providers have a generated CSV abbreviation and no XML abbreviation.
        InitializeDefaultBankAccount();
        CsvProvider.Get('CORPCARDCSV');
        CsvProvider."Short Name" := 'CORP';
        CsvProvider.Modify();
        XmlProvider.Get('CORPCARDXML');
        XmlProvider."Short Name" := '';
        XmlProvider.Modify();

        // [WHEN] Corporate card defaults are created.
        CreateCorpCardSetup.CreateDefaults();

        // [THEN] The generated and missing abbreviations identify the feed formats, not card networks.
        CsvProvider.Get(CsvProvider.Code);
        XmlProvider.Get(XmlProvider.Code);
        Assert.AreEqual('CSV', CsvProvider."Short Name", 'Setup must replace the generated CSV provider abbreviation with a neutral name.');
        Assert.AreEqual('XML', XmlProvider."Short Name", 'Setup must initialize the XML provider abbreviation with a neutral name.');
    end;

    [Test]
    procedure RepeatedDefaultProviderSetupPreservesCustomNames()
    var
        CsvProvider: Record "EA Corp Card Provider";
        CreateCorpCardSetup: Codeunit "EA Create Corp Card Setup";
    begin
        // [SCENARIO] Repeating default setup preserves a customized provider abbreviation.
        Initialize();

        // [GIVEN] Default setup has run and the CSV provider abbreviation is customized.
        InitializeDefaultBankAccount();
        CreateCorpCardSetup.CreateDefaults();
        CsvProvider.Get('CORPCARDCSV');
        CsvProvider."Short Name" := 'BANK';
        CsvProvider.Modify();

        // [WHEN] Corporate card defaults are created again.
        CreateCorpCardSetup.CreateDefaults();

        // [THEN] The custom abbreviation is retained.
        CsvProvider.Get(CsvProvider.Code);
        Assert.AreEqual('BANK', CsvProvider."Short Name", 'Repeating setup must preserve a custom provider short name.');
    end;

    [Test]
    procedure CsvSetupRepairsXmlExporterAndImportsCsvFields()
    var
        CorpCardProvider: Record "EA Corp Card Provider";
        DataExch: Record "Data Exch.";
        DataExchDef: Record "Data Exch. Def";
        DataExchField: Record "Data Exch. Field";
        CreateCorpCardSetup: Codeunit "EA Create Corp Card Setup";
        TempBlob: Codeunit "Temp Blob";
        SourceInStream: InStream;
        SourceOutStream: OutStream;
    begin
        // [SCENARIO] Existing CSV definitions using the XML exporter are repaired before import.
        Initialize();

        // [GIVEN] A CSV provider's data exchange definition incorrectly uses the XML exporter.
        CorpCardProvider.Get('CORPCARDCSV');
        DataExchDef.Get(CorpCardProvider."Data Exch Def Code");
        DataExchDef."Reading/Writing Codeunit" := Codeunit::"Export Generic XML";
        DataExchDef."Reading/Writing XMLport" := 0;
        DataExchDef.Modify();

        // [WHEN] The provider's data exchange setup is ensured.
        CreateCorpCardSetup.EnsureDataExchangeForProvider(CorpCardProvider);

        // [THEN] The definition uses the standard CSV reader instead of the XML exporter.
        DataExchDef.Get(CorpCardProvider."Data Exch Def Code");
        Assert.AreEqual(0, DataExchDef."Reading/Writing Codeunit", 'CSV imports must not run a codeunit instead of the CSV XMLport.');
        Assert.AreEqual(Xmlport::"Data Exch. Import - CSV", DataExchDef."Reading/Writing XMLport", 'CSV imports must use the standard CSV reader.');

        // [GIVEN] A CSV payload has a header and a quoted merchant name containing a comma.
        TempBlob.CreateOutStream(SourceOutStream, TextEncoding::UTF8);
        SourceOutStream.WriteText('ProviderTransId,CardLast4,TransDate,PostingDate,Amount,CurrencyCode,MerchantRaw,MCC,Country,Notes');
        SourceOutStream.WriteText();
        SourceOutStream.WriteText('CSV-READER-TEST,4827,2026-01-01,2026-01-01,12.34,USD,"Sample, merchant",5812,US,CSV reader test');
        TempBlob.CreateInStream(SourceInStream, TextEncoding::UTF8);
        DataExch.InsertRec('sample.csv', SourceInStream, DataExchDef.Code);
        DataExch."Data Exch. Line Def Code" := CorpCardProvider."Data Exch Map Code";
        DataExch.Modify();

        // [WHEN] The repaired definition imports the payload.
        Assert.IsTrue(DataExch.ImportToDataExch(DataExchDef), 'The CSV payload must import successfully.');

        // [THEN] The header is skipped and all ten fields, including the quoted merchant name, are parsed correctly.
        DataExchField.SetRange("Data Exch. No.", DataExch."Entry No.");
        Assert.RecordCount(DataExchField, 10);
        DataExchField.SetRange("Line No.", 1);
        DataExchField.SetRange("Column No.", 1);
        DataExchField.FindFirst();
        Assert.AreEqual('CSV-READER-TEST', DataExchField.Value, 'The header must be skipped and the CSV transaction must be parsed.');
        DataExchField.SetRange("Column No.", 7);
        DataExchField.FindFirst();
        Assert.AreEqual('Sample, merchant', DataExchField.Value, 'Quoted CSV values containing commas must remain intact.');
    end;

    [Test]
    procedure RepeatedDefaultsPreserveConfiguredCardsWithoutTransactions()
    var
        SourceCard: Record "EA Corp Card";
        ConfiguredCard: Record "EA Corp Card";
        TempConfiguredCard: Record "EA Corp Card" temporary;
        CreateCorpCardSetup: Codeunit "EA Create Corp Card Setup";
        LibraryUtility: Codeunit "Library - Utility";
        ProviderIndex: Integer;
    begin
        Initialize();
        InitializeDefaultBankAccount();
        CreateCorpCardSetup.CreateDefaults();
        SourceCard.Get('CORPCARD-0001');
        for ProviderIndex := 1 to 2 do begin
            ConfiguredCard := SourceCard;
            ConfiguredCard."Card Id" := LibraryUtility.GenerateRandomCode(ConfiguredCard.FieldNo("Card Id"), Database::"EA Corp Card");
            if ProviderIndex = 1 then
                ConfiguredCard."Provider Code" := 'CORPCARDCSV'
            else
                ConfiguredCard."Provider Code" := 'CORPCARDXML';
            ConfiguredCard."External Card Ref" := 'CONFIGURED-ACCOUNT-REF';
            ConfiguredCard."Masked Card No." := '5588';
            ConfiguredCard."Currency Code" := 'EUR';
            ConfiguredCard.Blocked := ProviderIndex = 2;
            ConfiguredCard."Valid From" := WorkDate() - 30;
            ConfiguredCard."Valid To" := CalcDate('<1Y>', WorkDate());
            ConfiguredCard.Insert(true);
            TempConfiguredCard := ConfiguredCard;
            TempConfiguredCard.Insert();
        end;

        CreateCorpCardSetup.CreateDefaults();
        CreateCorpCardSetup.CreateDefaults();

        TempConfiguredCard.FindSet();
        repeat
            Assert.IsTrue(ConfiguredCard.Get(TempConfiguredCard."Card Id"), 'Default setup must preserve configured cards before the first import.');
            Assert.AreEqual(TempConfiguredCard.SystemId, ConfiguredCard.SystemId, 'Default setup must not replace a configured card.');
            Assert.AreEqual(TempConfiguredCard."Provider Code", ConfiguredCard."Provider Code", 'The configured provider must remain unchanged.');
            Assert.AreEqual(TempConfiguredCard."Expense User No.", ConfiguredCard."Expense User No.", 'The card-to-employee mapping must remain unchanged.');
            Assert.AreEqual(TempConfiguredCard."External Card Ref", ConfiguredCard."External Card Ref", 'The external card reference must remain unchanged.');
            Assert.AreEqual(TempConfiguredCard."Masked Card No.", ConfiguredCard."Masked Card No.", 'The configured card suffix must remain unchanged.');
            Assert.AreEqual(TempConfiguredCard."Currency Code", ConfiguredCard."Currency Code", 'The configured currency must remain unchanged.');
            Assert.AreEqual(TempConfiguredCard.Blocked, ConfiguredCard.Blocked, 'The configured blocked state must remain unchanged.');
            Assert.AreEqual(TempConfiguredCard."Valid From", ConfiguredCard."Valid From", 'The configured validity start must remain unchanged.');
            Assert.AreEqual(TempConfiguredCard."Valid To", ConfiguredCard."Valid To", 'The configured validity end must remain unchanged.');
        until TempConfiguredCard.Next() = 0;
    end;

    [Test]
    procedure DefaultSetupPreservesConfiguredCardReferencedByManualExpense()
    var
        ConfiguredCard: Record "EA Corp Card";
        Expense: Record Expense;
        CreateCorpCardSetup: Codeunit "EA Create Corp Card Setup";
        LibraryUtility: Codeunit "Library - Utility";
    begin
        // [SCENARIO] Repeating default setup preserves a configured card referenced by a manually created expense.
        Initialize();
        InitializeDefaultBankAccount();

        // [GIVEN] A configured card selected on a manually created expense.
        CreateCorpCardSetup.CreateDefaults();
        ConfiguredCard.Get('CORPCARD-0001');
        ConfiguredCard."Card Id" := LibraryUtility.GenerateRandomCodeWithLength(ConfiguredCard.FieldNo("Card Id"), Database::"EA Corp Card", 10);
        ConfiguredCard."Masked Card No." := '5588';
        ConfiguredCard.Insert(true);
        CorpCardTestLib.InsertExpense(Expense, ConfiguredCard);

        // [WHEN] Default corporate card setup is repeated.
        CreateCorpCardSetup.CreateDefaults();

        // [THEN] The card, expense selection, and employee mapping are retained.
        Assert.IsTrue(ConfiguredCard.Get(ConfiguredCard."Card Id"), 'Default setup must retain a configured card already selected on an expense.');
        Expense.Get(Expense."No.");
        Assert.AreEqual(ConfiguredCard."Card Id", Expense."Corporate Card Id", 'The manual expense must retain its selected card.');
        Assert.AreEqual(ConfiguredCard."Expense User No.", Expense."Expense User No.", 'The card must retain its employee mapping.');
    end;

    [Test]
    procedure DefaultCardSuffixesAreDistinctAndStable()
    var
        CorpCard: Record "EA Corp Card";
        CreateCorpCardSetup: Codeunit "EA Create Corp Card Setup";
        CardIds: List of [Code[50]];
        LastFourDigits: List of [Text[4]];
        CardSequenceNo: Integer;
        CardSuffix: Text[4];
    begin
        // [SCENARIO] Demo cards have distinct realistic suffixes that remain stable when setup is repeated.
        Initialize();
        InitializeDefaultBankAccount();
        CreateCorpCardSetup.CreateDefaults();

        CorpCard.SetRange("Provider Code", 'CORPCARDCSV');
        CorpCard.FindSet();
        repeat
            CardSuffix := CorpCard.GetLastFourDigits();
            Assert.AreEqual(4, StrLen(CardSuffix), 'Every demo card must have a four-digit suffix.');
            Assert.AreNotEqual(
                CopyStr(CorpCard."Card Id", StrLen(CorpCard."Card Id") - 3), CardSuffix,
                'Demo card suffixes must not be derived from sequential internal identifiers.');
            Assert.IsFalse(LastFourDigits.Contains(CardSuffix), 'Demo card suffixes must identify distinct cards within the provider.');
            CardIds.Add(CorpCard."Card Id");
            LastFourDigits.Add(CardSuffix);
        until CorpCard.Next() = 0;

        CreateCorpCardSetup.CreateDefaults();

        for CardSequenceNo := 1 to CardIds.Count() do begin
            CorpCard.Get(CardIds.Get(CardSequenceNo));
            Assert.AreEqual(
                LastFourDigits.Get(CardSequenceNo), CorpCard.GetLastFourDigits(),
                'Repeating demo setup must preserve card suffixes.');
        end;
    end;

    [Test]
    procedure SixDigitDefaultsAndDisplaysPreserveLeadingZeroes()
    var
        CorpCard: Record "EA Corp Card";
        CorpCardProvider: Record "EA Corp Card Provider";
        CorpCardSelectionMgt: Codeunit "EA Corp Card Selection Mgt";
        CreateCorpCardSetup: Codeunit "EA Create Corp Card Setup";
    begin
        // [SCENARIO] Six-digit sample identification preserves leading zeroes in storage and card displays.
        Initialize();

        // [GIVEN] The CSV provider uses six identification digits and the CSV display prefix.
        InitializeDefaultBankAccount();
        CorpCardProvider.Get('CORPCARDCSV');
        CorpCardProvider."Short Name" := 'CSV';
        CorpCardProvider."No. of Identification Digits" := CorpCardProvider."No. of Identification Digits"::"6";
        CorpCardProvider.Modify();

        // [WHEN] Default cards are created.
        CreateCorpCardSetup.CreateDefaults();

        // [THEN] Storage and display retain all six digits, while legacy extraction returns the trailing four.
        CorpCard.Get('CORPCARD-0001');
        Assert.AreEqual('004827', CorpCard."Masked Card No.", 'Sample cards must contain only the provider-configured identification digits.');
        Assert.AreEqual('CSV 004827', CorpCardSelectionMgt.GetCardDisplay(CorpCard."Card Id"), 'Card displays must retain all six digits.');
        Assert.AreEqual('4827', CorpCard.GetLastFourDigits(), 'Legacy four-digit extraction must remain unchanged.');
    end;

    [Test]
    procedure SixDigitIdentificationDoesNotPadLegacyValues()
    var
        CorpCard: Record "EA Corp Card";
        CorpCardProvider: Record "EA Corp Card Provider";
    begin
        // [SCENARIO] Legacy four-digit card identification is not padded to satisfy a six-digit provider.
        Initialize();

        // [GIVEN] A six-digit provider's card has a legacy masked number containing only four digits.
        CorpCardProvider.Get('CORPCARDCSV');
        CorpCardProvider."No. of Identification Digits" := CorpCardProvider."No. of Identification Digits"::"6";
        CorpCardProvider.Modify();
        CorpCard.Get('CORPCARD-0001');
        CorpCard."Masked Card No." := '****4827';

        // [WHEN] The provider-configured identification digits are extracted.
        // [THEN] Identification remains unresolved rather than padding or guessing missing digits.
        Assert.AreEqual('', CorpCard.GetIdentificationDigits(), 'A four-digit masked number must not be padded or guessed for a real card.');
    end;

    [Test]
    procedure DefaultCardSeriesSetupAndRepeatFlow()
    var
        CorpCard: Record "EA Corp Card";
        CsvProvider: Record "EA Corp Card Provider";
        XmlProvider: Record "EA Corp Card Provider";
        CreateCorpCardSetup: Codeunit "EA Create Corp Card Setup";
        NoSeries: Codeunit "No. Series";
        LegacyCardSystemId: Guid;
        NextCardId: Code[20];
    begin
        // [SCENARIO] Creating and repeating provider-specific card series setup preserves legacy card identity without consuming numbers on repeat.
        Initialize();

        // [GIVEN] A legacy sample card already exists.
        InitializeDefaultBankAccount();
        CorpCard.Get('CORPCARD-0001');
        LegacyCardSystemId := CorpCard.SystemId;

        // [WHEN] Corporate card defaults first assign the provider-specific card number series.
        CreateCorpCardSetup.CreateDefaults();

        // [THEN] Each provider has its own series and the legacy card retains its identity.
        CsvProvider.Get('CORPCARDCSV');
        XmlProvider.Get('CORPCARDXML');
        CsvProvider.TestField("Corp Card ID No. Series");
        XmlProvider.TestField("Corp Card ID No. Series");
        Assert.AreNotEqual(CsvProvider."Corp Card ID No. Series", XmlProvider."Corp Card ID No. Series", 'Default providers must have separate card number series.');
        CorpCard.Get('CORPCARD-0001');
        Assert.AreEqual(LegacyCardSystemId, CorpCard.SystemId, 'Setting up a series must retain the existing sample card.');
        CorpCard.TestField("No. Series", '');
        NextCardId := NoSeries.PeekNextNo(CsvProvider."Corp Card ID No. Series");

        // [WHEN] The same default setup is repeated without changing the providers or legacy card.
        CreateCorpCardSetup.CreateDefaults();

        // [THEN] No card numbers are consumed and the legacy card remains unchanged.
        Assert.AreEqual(NextCardId, NoSeries.PeekNextNo(CsvProvider."Corp Card ID No. Series"), 'Repeating setup must not consume card numbers.');
        CorpCard.Get('CORPCARD-0001');
        Assert.AreEqual(LegacyCardSystemId, CorpCard.SystemId, 'Repeating setup must preserve legacy card IDs.');
    end;

    [Test]
    procedure NumberedSampleCardsKeepIdsWhenProviderSeriesChanges()
    var
        CorpCard: Record "EA Corp Card";
        CreateCorpCardSetup: Codeunit "EA Create Corp Card Setup";
        NoSeries: Codeunit "No. Series";
        SampleCardSystemId: Guid;
        OriginalSeriesCode: Code[20];
        NewSeriesCode: Code[20];
    begin
        // [SCENARIO] Changing a provider's number series does not replace existing numbered sample cards.
        Initialize();

        // [GIVEN] Sample cards are created from one series before the provider switches to another series.
        InitializeDefaultBankAccount();
        CorpCard.SetRange("Provider Code", 'CORPCARDCSV');
        CorpCard.DeleteAll();
        OriginalSeriesCode := CorpCardTestLib.SetProviderCardNoSeries('CORPCARDCSV', 'AUTO0001', 'AUTO9999');

        CreateCorpCardSetup.CreateDefaults();

        CorpCard.Get('AUTO0001');
        SampleCardSystemId := CorpCard.SystemId;
        NewSeriesCode := CorpCardTestLib.SetProviderCardNoSeries('CORPCARDCSV', 'NEXT0001', 'NEXT9999');

        // [WHEN] Default setup runs with the replacement series.
        CreateCorpCardSetup.CreateDefaults();

        // [THEN] All eight sample cards are reused without consuming numbers from the replacement series.
        Assert.AreEqual(8, CorpCard.Count(), 'Repeating defaults must reuse the numbered sample cards.');
        CorpCard.Get('AUTO0001');
        Assert.AreEqual(SampleCardSystemId, CorpCard.SystemId, 'Changing the series must not replace an existing sample card.');
        CorpCard.TestField("No. Series", OriginalSeriesCode);
        Assert.AreEqual('NEXT0001', NoSeries.PeekNextNo(NewSeriesCode), 'Reusing sample cards must not consume numbers from the replacement series.');
    end;

    [Test]
    procedure OverlappingSampleCardIdsCreationAndRepeatFlow()
    var
        CorpCard: Record "EA Corp Card";
        CreateCorpCardSetup: Codeunit "EA Create Corp Card Setup";
        NoSeries: Codeunit "No. Series";
        SeriesCode: Code[20];
        NextCardId: Code[20];
    begin
        // [SCENARIO] Creating and repeating sample setup with a series overlapping legacy-style identifiers keeps samples distinct and reuses their cards.
        Initialize();

        // [GIVEN] The CSV provider has no cards and its series starts at another sample's legacy-style identifier.
        InitializeDefaultBankAccount();
        CorpCard.SetRange("Provider Code", 'CORPCARDCSV');
        CorpCard.DeleteAll();
        SeriesCode := CorpCardTestLib.SetProviderCardNoSeries('CORPCARDCSV', 'CORPCARD-0002', 'CORPCARD-9999');

        // [WHEN] Default sample cards are first created using the overlapping series.
        CreateCorpCardSetup.CreateDefaults();

        // [THEN] Each sample receives its own card and expected identification digits.
        Assert.AreEqual(8, CorpCard.Count(), 'Every sample sequence must receive a distinct card.');
        CorpCard.Get('CORPCARD-0002');
        CorpCard.TestField("Masked Card No.", '4827');
        CorpCard.Get('CORPCARD-0003');
        CorpCard.TestField("Masked Card No.", '1936');
        NextCardId := NoSeries.PeekNextNo(SeriesCode);

        // [WHEN] Default setup is repeated with the same overlapping series.
        CreateCorpCardSetup.CreateDefaults();

        // [THEN] The same eight cards are reused without consuming more numbers or changing their digits.
        Assert.AreEqual(8, CorpCard.Count(), 'Repeating defaults must retain the same eight sample cards.');
        Assert.AreEqual(NextCardId, NoSeries.PeekNextNo(SeriesCode), 'Repeating defaults must not allocate replacement cards.');
        CorpCard.Get('CORPCARD-0002');
        CorpCard.TestField("Masked Card No.", '4827');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure CsvThenXmlSamplesRemainIndependent()
    begin
        // [SCENARIO] Importing CSV samples before XML samples keeps both providers independent.
        // [GIVEN] CSV and XML providers have separate card series and five-digit and six-digit identification.
        // [WHEN] CSV samples are imported, followed by XML samples and a repeat CSV import.
        // [THEN] Each provider retains its own cards, transactions, and import state, and the repeat is rejected.
        AssertProviderSamplesRemainIndependent('CORPCARDCSV', 'CORPCARDXML');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure XmlThenCsvSamplesRemainIndependent()
    begin
        // [SCENARIO] Importing XML samples before CSV samples keeps both providers independent.
        // [GIVEN] CSV and XML providers have separate card series and five-digit and six-digit identification.
        // [WHEN] XML samples are imported, followed by CSV samples and a repeat XML import.
        // [THEN] Each provider retains its own cards, transactions, and import state, and the repeat is rejected.
        AssertProviderSamplesRemainIndependent('CORPCARDXML', 'CORPCARDCSV');
    end;

    [Test]
    procedure CorporateCardIdsUseEachProvidersNumberSeries()
    var
        CorpCard: Record "EA Corp Card";
        CsvSeriesCode: Code[20];
        XmlSeriesCode: Code[20];
    begin
        // [SCENARIO] Automatic card numbering uses each provider's own series.
        Initialize();

        // [GIVEN] CSV and XML providers have separate card number series.
        CsvSeriesCode := CorpCardTestLib.SetProviderCardNoSeries('CORPCARDCSV', 'CSV0001', 'CSV9999');
        XmlSeriesCode := CorpCardTestLib.SetProviderCardNoSeries('CORPCARDXML', 'XML0001', 'XML9999');

        // [WHEN] Cards are created alternately for CSV and XML.
        // [THEN] Each card receives the next number from its own provider's series.
        CreateAutoNumberedCorpCard(CorpCard, 'CORPCARDCSV');
        CorpCard.TestField("Card Id", 'CSV0001');
        CorpCard.TestField("No. Series", CsvSeriesCode);
        CreateAutoNumberedCorpCard(CorpCard, 'CORPCARDXML');
        CorpCard.TestField("Card Id", 'XML0001');
        CorpCard.TestField("No. Series", XmlSeriesCode);
        CreateAutoNumberedCorpCard(CorpCard, 'CORPCARDCSV');
        CorpCard.TestField("Card Id", 'CSV0002');
        CorpCard.TestField("No. Series", CsvSeriesCode);
    end;

    [Test]
    procedure BlockingCorporateCardPreservesAssignedNumber()
    var
        CorpCard: Record "EA Corp Card";
        SeriesCode: Code[20];
    begin
        // [SCENARIO] Blocking an automatically numbered card preserves its identifier and number series.
        Initialize();

        // [GIVEN] A corporate card has an identifier assigned from its provider's number series.
        SeriesCode := CorpCardTestLib.SetProviderCardNoSeries('CORPCARDCSV', 'CSV0001', 'CSV9999');
        CreateAutoNumberedCorpCard(CorpCard, 'CORPCARDCSV');

        // [WHEN] The card is blocked.
        CorpCard.Blocked := true;
        CorpCard.Modify(true);

        // [THEN] Its saved identifier and assigned number series are unchanged.
        CorpCard.Get('CSV0001');
        CorpCard.TestField("No. Series", SeriesCode);
    end;

    [Test]
    procedure DefaultDescriptionsDistinguishCardsSharingSuffix()
    var
        FirstCorpCard: Record "EA Corp Card";
        SecondCorpCard: Record "EA Corp Card";
        CorpCardProvider: Record "EA Corp Card Provider";
    begin
        // [SCENARIO] New cards sharing a provider and suffix get distinct descriptions.
        Initialize();

        // [GIVEN] A provider uses the CSV short name and automatic card numbering.
        CorpCardProvider.Get('CORPCARDCSV');
        CorpCardProvider."Short Name" := 'CSV';
        CorpCardProvider.Modify();
        CorpCardTestLib.SetProviderCardNoSeries(CorpCardProvider.Code, 'CSV0001', 'CSV9999');

        // [WHEN] Two cards with the same provider and identification digits are created.
        CreateAutoNumberedCorpCard(FirstCorpCard, CorpCardProvider.Code);
        CreateAutoNumberedCorpCard(SecondCorpCard, CorpCardProvider.Code);

        // [THEN] Each description includes its provider, full suffix, and distinct internal identifier.
        FirstCorpCard.TestField(Description, 'CSV 0001 (CSV0001)');
        SecondCorpCard.TestField(Description, 'CSV 0001 (CSV0002)');
    end;

    [Test]
    procedure ChangingCardDigitsPreservesEditedDescription()
    var
        CorpCard: Record "EA Corp Card";
    begin
        // [SCENARIO] Changing card digits does not overwrite a user-edited description.
        Initialize();

        // [GIVEN] An automatically numbered card has a user-edited description.
        CorpCardTestLib.SetProviderCardNoSeries('CORPCARDCSV', 'CSV0001', 'CSV9999');
        CreateAutoNumberedCorpCard(CorpCard, 'CORPCARDCSV');
        CorpCard.Validate(Description, 'Travel card');
        CorpCard.Modify(true);

        // [WHEN] The card's identification digits are changed.
        CorpCard.Validate("Masked Card No.", '9999');
        CorpCard.Modify(true);

        // [THEN] The edited description is retained.
        CorpCard.Get(CorpCard."Card Id");
        CorpCard.TestField(Description, 'Travel card');
    end;

    [Test]
    procedure NewCardPreservesEnteredDescription()
    var
        CorpCard: Record "EA Corp Card";
    begin
        // [SCENARIO] A description entered before saving a new card is not replaced by the generated default.
        Initialize();

        // [GIVEN] A new card has provider-configured automatic numbering and a user-entered description.
        CorpCardTestLib.SetProviderCardNoSeries('CORPCARDCSV', 'CSV0001', 'CSV9999');
        CorpCard.Validate("Provider Code", 'CORPCARDCSV');
        CorpCard.Validate("Masked Card No.", '0001');
        CorpCard.Validate(Description, 'Purchasing card');

        // [WHEN] The card is saved and its identifier is assigned.
        CorpCard.Insert(true);

        // [THEN] The user's description is preserved.
        CorpCard.Get('CSV0001');
        CorpCard.TestField(Description, 'Purchasing card');
    end;

    [Test]
    procedure AutomaticCorporateCardIdsSkipExistingIdsAcrossProviders()
    var
        CorpCard: Record "EA Corp Card";
        ExistingCorpCard: Record "EA Corp Card";
    begin
        // [SCENARIO] Automatic card identifiers avoid collisions with cards belonging to other providers.
        Initialize();

        // [GIVEN] The first number in the CSV series already identifies an XML card.
        CorpCardTestLib.SetProviderCardNoSeries('CORPCARDCSV', 'CSV0001', 'CSV9999');
        ExistingCorpCard.Get('CORPCARD-0001');
        ExistingCorpCard."Card Id" := 'CSV0001';
        ExistingCorpCard."Provider Code" := 'CORPCARDXML';
        ExistingCorpCard."Masked Card No." := ExistingCorpCard.GetIdentificationDigits();
        ExistingCorpCard.Insert(true);

        // [WHEN] A CSV card is automatically numbered.
        CreateAutoNumberedCorpCard(CorpCard, 'CORPCARDCSV');

        // [THEN] The occupied number is skipped and the existing XML card remains unchanged.
        CorpCard.TestField("Card Id", 'CSV0002');
        ExistingCorpCard.Get('CSV0001');
        ExistingCorpCard.TestField("Provider Code", 'CORPCARDXML');
    end;

    [Test]
    procedure AutomaticCorporateCardIdsRequireNumberSeries()
    var
        CorpCard: Record "EA Corp Card";
        CorpCardProvider: Record "EA Corp Card Provider";
    begin
        // [SCENARIO] Automatic card numbering requires a configured number series for the provider.
        Initialize();

        // [GIVEN] The CSV provider has no card number series.
        // [WHEN] A CSV card is created without an explicit identifier.
        asserterror CreateAutoNumberedCorpCard(CorpCard, 'CORPCARDCSV');

        // [THEN] The missing provider number series is reported.
        Assert.ExpectedTestFieldError(CorpCardProvider.FieldCaption("Corp Card ID No. Series"), '');
    end;

    [Test]
    procedure AutomaticCorporateCardIdsRequireProvider()
    var
        CorpCard: Record "EA Corp Card";
    begin
        // [SCENARIO] Automatic card numbering requires a provider.
        Initialize();

        // [GIVEN] A new card has no provider or explicit identifier.
        // [WHEN] A card is created without a provider.
        asserterror CreateAutoNumberedCorpCard(CorpCard, '');

        // [THEN] The missing provider is reported.
        Assert.ExpectedTestFieldError(CorpCard.FieldCaption("Provider Code"), '');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure ManualCardNumberValidationAndInsertionFlow()
    var
        CorpCard: Record "EA Corp Card";
        NoSeries: Record "No. Series";
    begin
        // [SCENARIO] A manual identifier is rejected in both entry orders, then inserted after manual numbering is enabled without consuming the next automatic number.
        Initialize();

        // [GIVEN] The CSV provider's number series does not allow manual numbering.
        NoSeries.Get(CorpCardTestLib.SetProviderCardNoSeries('CORPCARDCSV', 'CSV0001', 'CSV9999'));
        CorpCard.Validate("Provider Code", 'CORPCARDCSV');
        Commit();

        // [WHEN] A manual card identifier is entered.
        asserterror CorpCard.Validate("Card Id", 'MANUAL-CARD');

        // [THEN] Manual numbering is rejected.
        Assert.ExpectedError('may not enter numbers manually');

        // [WHEN] The same manual identifier is retried before its provider on a new card.
        Clear(CorpCard);
        CorpCard.Validate("Card Id", 'MANUAL-CARD');
        asserterror CorpCard.Validate("Provider Code", 'CORPCARDCSV');

        // [THEN] Assigning the provider also rejects manual numbering.
        Assert.ExpectedError('may not enter numbers manually');

        // [WHEN] Manual numbering is then enabled and the identifier-first card is completed and inserted.
        NoSeries."Manual Nos." := true;
        NoSeries.Modify(true);
        CorpCard.Validate("Provider Code", 'CORPCARDCSV');
        CorpCard.Validate("Card Id", 'MANUAL-CARD');
        CorpCard.Validate("Masked Card No.", '0001');
        CorpCard.Insert(true);

        // [THEN] The manual identifier is retained.
        CorpCard.TestField("Card Id", 'MANUAL-CARD');
        CorpCard.TestField("No. Series", '');
        CorpCard.TestField(Description);

        // [WHEN] Another card is automatically numbered from the same provider's series after the manual insertion.
        CreateAutoNumberedCorpCard(CorpCard, 'CORPCARDCSV');

        // [THEN] The first automatic number is still available.
        CorpCard.TestField("Card Id", 'CSV0001');
        CorpCard.TestField("No. Series", NoSeries.Code);
    end;

    [Test]
    procedure ExistingCardProviderValidationDoesNotRequireManualNumbering()
    var
        CorpCard: Record "EA Corp Card";
    begin
        // [SCENARIO] Validating the provider of an existing card does not apply new-card manual numbering restrictions.
        Initialize();

        // [GIVEN] A legacy card exists and its provider is configured with an automatic-only number series.
        CorpCardTestLib.SetProviderCardNoSeries('CORPCARDCSV', 'CSV0001', 'CSV9999');
        CorpCard.Get('CORPCARD-0001');

        // [WHEN] Its provider is validated and the existing card is saved.
        CorpCard.Validate("Provider Code", 'CORPCARDCSV');
        CorpCard.Modify(true);

        // [THEN] The legacy identifier and its lack of automatic number-series provenance are preserved.
        CorpCard.Get('CORPCARD-0001');
        CorpCard.TestField("Provider Code", 'CORPCARDCSV');
        CorpCard.TestField("No. Series", '');
    end;

    [Test]
    procedure ManualCardIdClearsAssignedNumberSeries()
    var
        CorpCard: Record "EA Corp Card";
        NoSeries: Record "No. Series";
    begin
        // [SCENARIO] Replacing an automatically assigned card identifier clears its recorded number series.
        Initialize();

        // [GIVEN] An automatically numbered card uses a series that also permits manual numbering.
        NoSeries.Get(CorpCardTestLib.SetProviderCardNoSeries('CORPCARDCSV', 'CSV0001', 'CSV9999'));
        NoSeries."Manual Nos." := true;
        NoSeries.Modify(true);
        CreateAutoNumberedCorpCard(CorpCard, 'CORPCARDCSV');
        CorpCard.TestField("No. Series", NoSeries.Code);

        // [WHEN] A manual identifier longer than twenty characters is entered.
        CorpCard.Validate("Card Id", 'MANUALLY-ASSIGNED-CORPORATE-CARD');

        // [THEN] The identifier is not shortened and no longer claims assignment from the automatic series.
        CorpCard.TestField("Card Id", 'MANUALLY-ASSIGNED-CORPORATE-CARD');
        CorpCard.TestField("No. Series", '');
    end;

    [Test]
    procedure IdentificationCardDigitsAllowOnlyProviderConfiguredDigits()
    begin
        // [SCENARIO] Card identification requires exactly the provider's configured four, five, or six digits.
        Initialize();

        // [GIVEN] The provider is configured with each supported identification length.
        // [WHEN] Identification values at, below, and above each limit are validated.
        // [THEN] Only values with exactly the configured number of digits are accepted.
        CheckIdentificationCardDigitsCount(Enum::"EA Corp Card ID Length"::"4", 4, '0001');
        CheckIdentificationCardDigitsCount(Enum::"EA Corp Card ID Length"::"5", 5, '00001');
        CheckIdentificationCardDigitsCount(Enum::"EA Corp Card ID Length"::"6", 6, '000001');
    end;

    [Test]
    procedure IdentificationCardDigitsRejectSymbolsAndSpaces()
    var
        CorpCard: Record "EA Corp Card";
        InvalidValues: List of [Text];
        InvalidValue: Text;
    begin
        // [SCENARIO] Card identification rejects masking symbols, spaces, and letters.
        Initialize();

        // [GIVEN] A four-digit card receives identification values containing non-digit characters.
        CorpCard.Get('CORPCARD-0001');
        InvalidValues.Add('****0001');
        InvalidValues.Add('12A4');
        InvalidValues.Add('12 34');
        InvalidValues.Add('1234 ');
        InvalidValues.Add('-1234');
        foreach InvalidValue in InvalidValues do begin
            // [WHEN] The identification value is validated.
            asserterror CorpCard.Validate("Masked Card No.", CopyStr(InvalidValue, 1, MaxStrLen(CorpCard."Masked Card No.")));

            // [THEN] Non-digit characters are rejected.
            Assert.ExpectedError('must contain only digits');
        end;
    end;

    [Test]
    procedure IdentificationCardDigitsRejectFullNumberWithoutDisclosure()
    var
        CorpCard: Record "EA Corp Card";
    begin
        // [SCENARIO] A full card number is rejected without disclosing it in the error.
        Initialize();

        // [GIVEN] An existing card's provider allows four identification digits.
        CorpCard.Get('CORPCARD-0001');

        // [WHEN] A full card number is entered.
        asserterror CorpCard.Validate("Masked Card No.", '4111111111111111');

        // [THEN] The digit limit is enforced without disclosing the supplied number in the error.
        Assert.ExpectedError('must contain exactly 4 digits');
        Assert.AreEqual(0, StrPos(GetLastErrorText(), '4111111111111111'), 'The error must not disclose the supplied card number.');
    end;

    [Test]
    procedure IdentificationCardDigitsCannotBeCleared()
    var
        CorpCard: Record "EA Corp Card";
    begin
        // [SCENARIO] A card's required identification digits cannot be cleared through field validation.
        Initialize();

        // [GIVEN] An existing card has identification digits.
        CorpCard.Get('CORPCARD-0001');

        // [WHEN] Its identification digits are cleared.
        asserterror CorpCard.Validate("Masked Card No.", '');

        // [THEN] Validation reports the required identification field.
        Assert.ExpectedTestFieldError(CorpCard.FieldCaption("Masked Card No."), '');
    end;

    [Test]
    procedure IdentificationCardDigitsAreRequiredOnRecordWrites()
    var
        CorpCard: Record "EA Corp Card";
    begin
        // [SCENARIO] Card insert and modify triggers require identification even when field validation is bypassed.
        Initialize();

        // [GIVEN] A new card has a provider but no identification digits.
        CorpCard.Init();
        CorpCard."Card Id" := 'MISSING-CARD-DIGITS';
        CorpCard.Validate("Provider Code", 'CORPCARDCSV');

        // [WHEN] The card is inserted with table triggers.
        asserterror CorpCard.Insert(true);

        // [THEN] The required field error prevents insertion.
        Assert.ExpectedTestFieldError(CorpCard.FieldCaption("Masked Card No."), '');
        Assert.IsFalse(CorpCard.Get('MISSING-CARD-DIGITS'), 'A card without identification digits must not be inserted.');

        // [GIVEN] An existing card's identification digits are cleared without field validation.
        CorpCard.Get('CORPCARD-0001');
        CorpCard."Masked Card No." := '';

        // [WHEN] The card is modified with table triggers.
        asserterror CorpCard.Modify(true);

        // [THEN] The required field error prevents saving the empty identification.
        Assert.ExpectedTestFieldError(CorpCard.FieldCaption("Masked Card No."), '');
        CorpCard.Get('CORPCARD-0001');
        CorpCard.TestField("Masked Card No.");
    end;

    [Test]
    procedure CardInsertRejectsNonDigitIdentification()
    var
        CorpCard: Record "EA Corp Card";
        InvalidValues: List of [Text];
        InvalidValue: Text;
    begin
        // [SCENARIO] New cards cannot bypass digits-only validation through direct field assignment.
        Initialize();

        InvalidValues.Add('12A4');
        InvalidValues.Add('12 34');
        InvalidValues.Add('12-34');
        InvalidValues.Add('****0001');
        foreach InvalidValue in InvalidValues do begin
            // [GIVEN] A new card has letters, spaces, punctuation, or masking characters in its identification.
            CorpCard.Init();
            CorpCard."Card Id" := 'INVALID-CARD-DIGITS';
            CorpCard."Provider Code" := 'CORPCARDCSV';
            CorpCard."Masked Card No." := CopyStr(InvalidValue, 1, MaxStrLen(CorpCard."Masked Card No."));

            // [WHEN] The card is inserted with table triggers.
            asserterror CorpCard.Insert(true);

            // [THEN] Digits-only validation rejects the write without inserting a card.
            Assert.ExpectedError('must contain only digits');
            Assert.IsFalse(CorpCard.Get('INVALID-CARD-DIGITS'), 'A card with non-digit identification must not be inserted.');
        end;
    end;

    [Test]
    procedure CardModifyRejectsChangedNonDigitIdentification()
    var
        CorpCard: Record "EA Corp Card";
        InvalidValues: List of [Text];
        InvalidValue: Text;
        OriginalMaskedCardNo: Text[30];
    begin
        // [SCENARIO] Changed identification cannot bypass digits-only validation through direct field assignment.
        Initialize();

        CorpCard.Get('CORPCARD-0001');
        OriginalMaskedCardNo := CorpCard."Masked Card No.";
        InvalidValues.Add('12A4');
        InvalidValues.Add('12 34');
        InvalidValues.Add('12-34');
        InvalidValues.Add('****0002');
        foreach InvalidValue in InvalidValues do begin
            // [GIVEN] An existing card is assigned different identification containing non-digit characters.
            CorpCard."Masked Card No." := CopyStr(InvalidValue, 1, MaxStrLen(CorpCard."Masked Card No."));

            // [WHEN] The card is modified with table triggers.
            asserterror CorpCard.Modify(true);

            // [THEN] Digits-only validation rejects the write and preserves the stored identification.
            Assert.ExpectedError('must contain only digits');
            CorpCard.Get('CORPCARD-0001');
            CorpCard.TestField("Masked Card No.", OriginalMaskedCardNo);
        end;
    end;

    [Test]
    procedure LegacyMaskedCardAllowsUnrelatedChanges()
    var
        CorpCard: Record "EA Corp Card";
    begin
        // [SCENARIO] Existing masked identification does not prevent unrelated edits to a legacy card.
        Initialize();

        // [GIVEN] A historical card has masked identification.
        CorpCard.Get('CORPCARD-0001');
        CorpCard.TestField("Masked Card No.", '****0001');

        // [WHEN] Its description is changed without changing the identification.
        CorpCard.Validate(Description, 'Legacy travel card');
        CorpCard.Modify(true);

        // [THEN] The description is saved and the legacy masked identification remains unchanged.
        CorpCard.Get('CORPCARD-0001');
        CorpCard.TestField(Description, 'Legacy travel card');
        CorpCard.TestField("Masked Card No.", '****0001');
    end;

    [Test]
    procedure IdentificationCardDigitsCountAppliesOnModify()
    var
        CorpCard: Record "EA Corp Card";
        InvalidValues: List of [Text];
        InvalidValue: Text;
    begin
        // [SCENARIO] The card modify trigger rejects both too few and too many identification digits.
        Initialize();

        InvalidValues.Add('001');
        InvalidValues.Add('001234');
        foreach InvalidValue in InvalidValues do begin
            CorpCard.Get('CORPCARD-0001');
            CorpCard."Masked Card No." := CopyStr(InvalidValue, 1, MaxStrLen(CorpCard."Masked Card No."));

            asserterror CorpCard.Modify(true);
            Assert.ExpectedError('must contain exactly 4 digits');
        end;
    end;

    [Test]
    procedure IdentificationCardDigitsCountAppliesOnInsert()
    var
        CorpCard: Record "EA Corp Card";
        InvalidValues: List of [Text];
        InvalidValue: Text;
    begin
        // [SCENARIO] The card insert trigger rejects both too few and too many identification digits.
        Initialize();

        InvalidValues.Add('001');
        InvalidValues.Add('001234');
        foreach InvalidValue in InvalidValues do begin
            CorpCard.Init();
            CorpCard."Card Id" := 'INVALID-DIGIT-COUNT';
            CorpCard."Provider Code" := 'CORPCARDCSV';
            CorpCard."Masked Card No." := CopyStr(InvalidValue, 1, MaxStrLen(CorpCard."Masked Card No."));

            asserterror CorpCard.Insert(true);
            Assert.ExpectedError('must contain exactly 4 digits');
        end;
    end;

    [Test]
    procedure ChangingCardProviderChecksIdentificationCardDigits()
    var
        CorpCard: Record "EA Corp Card";
        CorpCardProvider: Record "EA Corp Card Provider";
    begin
        // [SCENARIO] Changing a card's provider validates its identification against the new provider's digit limit.
        Initialize();

        // [GIVEN] A CSV card has six identification digits while XML allows only four.
        CorpCardProvider.Get('CORPCARDCSV');
        CorpCardProvider."No. of Identification Digits" := CorpCardProvider."No. of Identification Digits"::"6";
        CorpCardProvider.Modify();
        CorpCard.Get('CORPCARD-0001');
        CorpCard.Validate("Masked Card No.", '001234');

        // [WHEN] The card is assigned to the XML provider.
        asserterror CorpCard.Validate("Provider Code", 'CORPCARDXML');

        // [THEN] The change is rejected with the new provider's digit limit and code.
        Assert.ExpectedError('must contain exactly 4 digits');
        Assert.ExpectedError('CORPCARDXML');
    end;

    [Test]
    procedure ChangingCardProviderRejectsTooFewDigits()
    var
        CorpCard: Record "EA Corp Card";
        CorpCardProvider: Record "EA Corp Card Provider";
    begin
        // [SCENARIO] Changing to a provider requiring more digits rejects the card's shorter identification.
        Initialize();
        CorpCardProvider.Get('CORPCARDXML');
        CorpCardProvider."No. of Identification Digits" := CorpCardProvider."No. of Identification Digits"::"6";
        CorpCardProvider.Modify();
        CorpCard.Get('CORPCARD-0001');

        asserterror CorpCard.Validate("Provider Code", 'CORPCARDXML');

        Assert.ExpectedError('must contain exactly 6 digits');
        Assert.ExpectedError('CORPCARDXML');
    end;

    [Test]
    procedure ReducingProviderDigitLimitChecksItsExistingCards()
    var
        CorpCard: Record "EA Corp Card";
        CorpCardProvider: Record "EA Corp Card Provider";
    begin
        // [SCENARIO] Reducing a provider's digit limit checks its own cards without affecting other providers.
        Initialize();

        // [GIVEN] CSV has a card with six identification digits.
        CorpCard.SetRange("Provider Code", 'CORPCARDCSV');
        CorpCard.ModifyAll("Masked Card No.", '001234');
        CorpCard.Reset();
        CorpCardProvider.Get('CORPCARDCSV');
        CorpCardProvider.Validate("No. of Identification Digits", CorpCardProvider."No. of Identification Digits"::"6");
        CorpCardProvider.Modify(true);
        CorpCard.Get('CORPCARD-0001');
        CorpCard.Validate("Masked Card No.", '001234');
        CorpCard.Modify(true);

        // [WHEN] XML is validated with a four-digit limit.
        CorpCardProvider.Get('CORPCARDXML');
        CorpCardProvider.Validate("No. of Identification Digits", CorpCardProvider."No. of Identification Digits"::"4");

        // [THEN] The other provider's six-digit card does not prevent validation.
        CorpCardProvider.Get('CORPCARDCSV');

        // [WHEN] CSV's limit is reduced to four digits.
        asserterror CorpCardProvider.Validate("No. of Identification Digits", CorpCardProvider."No. of Identification Digits"::"4");

        // [THEN] The existing CSV card prevents the reduction and is identified in the error.
        Assert.ExpectedError('must contain exactly 4 digits');
        Assert.ExpectedError(CorpCard."Card Id");
    end;

    [Test]
    procedure IncreasingProviderDigitCountChecksItsExistingCards()
    var
        CorpCardProvider: Record "EA Corp Card Provider";
    begin
        // [SCENARIO] A provider cannot require more identification digits than its existing cards contain.
        Initialize();
        CorpCardProvider.Get('CORPCARDCSV');

        asserterror CorpCardProvider.Validate("No. of Identification Digits", CorpCardProvider."No. of Identification Digits"::"5");

        Assert.ExpectedError('must contain exactly 5 digits');
        Assert.ExpectedError('CORPCARDCSV');
    end;

    local procedure CheckIdentificationCardDigitsCount(IdentificationLength: Enum "EA Corp Card ID Length"; RequiredDigits: Integer; CardSuffix: Text[6])
    begin
        ValidateIdentificationCardDigitsCount(IdentificationLength, CardSuffix);

        // Configure the provider inside each expected-error call because the error rolls its changes back.
        asserterror ValidateIdentificationCardDigitsCount(IdentificationLength, CopyStr(CardSuffix, 1, StrLen(CardSuffix) - 1));
        Assert.ExpectedError(StrSubstNo(CardDigitCountErr, RequiredDigits));

        asserterror ValidateIdentificationCardDigitsCount(IdentificationLength, '0' + CardSuffix);
        Assert.ExpectedError(StrSubstNo(CardDigitCountErr, RequiredDigits));
    end;

    local procedure ValidateIdentificationCardDigitsCount(IdentificationLength: Enum "EA Corp Card ID Length"; CardSuffix: Text)
    var
        CorpCard: Record "EA Corp Card";
        CorpCardProvider: Record "EA Corp Card Provider";
    begin
        CorpCard.SetRange("Provider Code", 'CORPCARDCSV');
        CorpCard.DeleteAll();
        CorpCardProvider.Get('CORPCARDCSV');
        CorpCardProvider.Validate("No. of Identification Digits", IdentificationLength);
        CorpCardProvider.Modify(true);
        CorpCard.Init();
        CorpCard."Provider Code" := 'CORPCARDCSV';
        CorpCard.Validate("Masked Card No.", CopyStr(CardSuffix, 1, MaxStrLen(CorpCard."Masked Card No.")));
    end;

    [Test]
    procedure DefaultCardsCanBeSelectedForHistoricalExpenses()
    var
        CorpCard: Record "EA Corp Card";
        Expense: Record Expense;
        CreateCorpCardSetup: Codeunit "EA Create Corp Card Setup";
    begin
        // [SCENARIO] Default card registration supports expenses incurred before the current year.
        Initialize();

        // [GIVEN] A default card belongs to the user of an expense dated one year ago.
        InitializeDefaultBankAccount();
        CreateCorpCardSetup.CreateDefaults();
        CorpCard.Get('CORPCARD-0001');
        CorpCardTestLib.InitializeExpense(Expense, CorpCard);
        Expense."Expense Date" := CalcDate('<-1Y>', WorkDate());

        // [WHEN] The default card is selected for the historical expense.
        Expense.Validate("Corporate Card Id", CorpCard."Card Id");

        // [THEN] The card selection is accepted.
        Assert.AreEqual(CorpCard."Card Id", Expense."Corporate Card Id", 'Registered demo cards must also support historical sample expenses.');
    end;

    [Test]
    procedure CardDisplayWithoutShortNameUsesAtMostFourProviderCodeCharacters()
    var
        CorpCard: Record "EA Corp Card";
        CorpCardProvider: Record "EA Corp Card Provider";
        CorpCardSelectionMgt: Codeunit "EA Corp Card Selection Mgt";
    begin
        // [SCENARIO] A provider without an abbreviation still has a compact card display.
        Initialize();

        // [GIVEN] The selected card's provider has no short name.
        CorpCard.Get('CORPCARD-0001');
        CorpCardProvider.Get(CorpCard."Provider Code");
        CorpCardProvider."Short Name" := '';
        CorpCardProvider.Modify();

        // [WHEN] The card display is generated.
        // [THEN] The fallback provider prefix is limited to four characters and followed by the card suffix.
        Assert.AreEqual(
            CopyStr(CorpCard."Provider Code", 1, 4) + ' 0001',
            CorpCardSelectionMgt.GetCardDisplay(CorpCard."Card Id"),
            'Existing providers without a short name must still have a compact card label.');
    end;

    [Test]
    procedure ReportCardDisplaysBatchLoadsOpenReport()
    var
        CorpCard: Record "EA Corp Card";
        SecondCorpCard: Record "EA Corp Card";
        OtherCorpCard: Record "EA Corp Card";
        CorpCardSelectionMgt: Codeunit "EA Corp Card Selection Mgt";
        CardDisplays: Dictionary of [Code[50], Text[150]];
        ReportNo: Code[20];
    begin
        // [SCENARIO] Open report displays load all referenced cards together without including other reports.
        Initialize();

        // [GIVEN] A report uses two cards, including a repeated card and a provider without a short name.
        CreateReportCardDisplayFixtures(CorpCard, SecondCorpCard, OtherCorpCard, ReportNo);

        // [WHEN] Card displays are loaded for the open report.
        CorpCardSelectionMgt.LoadReportCardDisplays(ReportNo, CardDisplays);

        // [THEN] Each card retains its own display, including the provider-code fallback.
        Assert.AreEqual('VISA 0001', CardDisplays.Get(CorpCard."Card Id"), 'The batch must include the first card with its provider and suffix.');
        Assert.AreEqual('CORP 0042', CardDisplays.Get(SecondCorpCard."Card Id"), 'The batch must include the second card with the provider-code prefix.');
        Assert.IsFalse(CardDisplays.ContainsKey(OtherCorpCard."Card Id"), 'Cards belonging only to another report must not be loaded.');
    end;

    [Test]
    procedure ReportCardDisplaysBatchLoadsPostedReport()
    var
        CorpCard: Record "EA Corp Card";
        SecondCorpCard: Record "EA Corp Card";
        OtherCorpCard: Record "EA Corp Card";
        CorpCardSelectionMgt: Codeunit "EA Corp Card Selection Mgt";
        CardDisplays: Dictionary of [Code[50], Text[150]];
        ReportNo: Code[20];
    begin
        // [SCENARIO] Posted report displays replace a previous batch without including other reports.
        Initialize();

        // [GIVEN] A posted report uses two cards, including a repeated card and a provider without a short name.
        CreateReportCardDisplayFixtures(CorpCard, SecondCorpCard, OtherCorpCard, ReportNo);

        // [GIVEN] The previous batch contains outdated displays and a card belonging to another report.
        CardDisplays.Add(CorpCard."Card Id", 'Previous first card display');
        CardDisplays.Add(SecondCorpCard."Card Id", 'Previous second card display');
        CardDisplays.Add(OtherCorpCard."Card Id", 'Stale display');

        // [WHEN] Card displays are loaded for the posted report.
        CorpCardSelectionMgt.LoadPostedReportCardDisplays(ReportNo, CardDisplays);

        // [THEN] Posted lines use the same formatting and report scope.
        Assert.AreEqual('VISA 0001', CardDisplays.Get(CorpCard."Card Id"), 'The posted batch must include the first card display.');
        Assert.AreEqual('CORP 0042', CardDisplays.Get(SecondCorpCard."Card Id"), 'The posted batch must include the second card display.');
        Assert.IsFalse(CardDisplays.ContainsKey(OtherCorpCard."Card Id"), 'The posted query must not load another report''s cards.');
    end;

    [Test]
    procedure CardSelectionRejectsAnotherExpenseUsersCard()
    var
        CorpCard: Record "EA Corp Card";
        Expense: Record Expense;
    begin
        // [SCENARIO] Card ownership prevents one expense user from selecting another user's card.
        Initialize();

        // [GIVEN] The expense belongs to a user other than the card owner.
        CorpCard.Get('CORPCARD-0001');
        CorpCardTestLib.InitializeExpense(Expense, CorpCard);
        Expense."Expense User No." := 'OTHER-USER';

        // [WHEN] The other user's card is selected.
        asserterror Expense.Validate("Corporate Card Id", CorpCard."Card Id");

        // [THEN] The ownership mismatch is reported.
        Assert.ExpectedError(Expense."Expense User No.");
    end;

    [Test]
    procedure CardSelectionRejectsBlockedCards()
    var
        CorpCard: Record "EA Corp Card";
        Expense: Record Expense;
    begin
        // [SCENARIO] Blocking a card prevents new expense selections.
        Initialize();

        // [GIVEN] An expense user's card is blocked.
        CorpCard.Get('CORPCARD-0001');
        CorpCardTestLib.InitializeExpense(Expense, CorpCard);
        CorpCard.Blocked := true;
        CorpCard.Modify();

        // [WHEN] The blocked card is selected.
        asserterror Expense.Validate("Corporate Card Id", CorpCard."Card Id");

        // [THEN] Card selection fails with the blocked-card error.
        Assert.ExpectedError(CorpCard.FieldCaption(Blocked));
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure CardValidityDatesRejectReversedRangeInEitherEntryOrder()
    var
        CorpCard: Record "EA Corp Card";
    begin
        // [SCENARIO] Either validity date rejects an end date before the start date.
        Initialize();
        CorpCard.Get('CORPCARD-0001');
        CorpCard.Validate("Valid From", WorkDate());
        CorpCard.Validate("Valid To", WorkDate() + 1);
        CorpCard.Modify(true);
        Commit();

        asserterror CorpCard.Validate("Valid To", WorkDate() - 1);
        Assert.ExpectedError('Valid To must not be before Valid From.');

        CorpCard.Get('CORPCARD-0001');
        asserterror CorpCard.Validate("Valid From", WorkDate() + 2);
        Assert.ExpectedError('Valid To must not be before Valid From.');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure SavingCardRejectsDirectlyAssignedReversedValidityDates()
    var
        CorpCard: Record "EA Corp Card";
    begin
        // [SCENARIO] Insert and modify reject invalid date ranges even when field validation is bypassed.
        Initialize();
        Commit();
        CorpCard.Get('CORPCARD-0001');
        CorpCard."Valid From" := WorkDate();
        CorpCard."Valid To" := WorkDate() - 1;

        asserterror CorpCard.Modify(true);
        Assert.ExpectedError('Valid To must not be before Valid From.');

        CorpCard.Get('CORPCARD-0001');
        CorpCard."Card Id" := 'INVALID-VALIDITY-RANGE';
        CorpCard."Masked Card No." := '0001';
        CorpCard."Valid From" := WorkDate();
        CorpCard."Valid To" := WorkDate() - 1;
        asserterror CorpCard.Insert(true);
        Assert.ExpectedError('Valid To must not be before Valid From.');
    end;

    [Test]
    procedure CardValidityDatesAllowSameDayAndOpenEndedRanges()
    var
        CorpCard: Record "EA Corp Card";
    begin
        // [SCENARIO] Same-day validity and either unspecified validity boundary remain supported.
        Initialize();
        CorpCard.Get('CORPCARD-0001');

        CorpCard.Validate("Valid From", WorkDate());
        CorpCard.Validate("Valid To", WorkDate());
        CorpCard.Modify(true);
        CorpCard.Validate("Valid From", 0D);
        CorpCard.Modify(true);
        CorpCard.Validate("Valid From", WorkDate());
        CorpCard.Validate("Valid To", 0D);
        CorpCard.Modify(true);

        CorpCard.Get('CORPCARD-0001');
        CorpCard.TestField("Valid From", WorkDate());
        CorpCard.TestField("Valid To", 0D);
    end;

    [Test]
    procedure CardSelectionRejectsExpiredCards()
    var
        CorpCard: Record "EA Corp Card";
        Expense: Record Expense;
    begin
        // [SCENARIO] Card validity must cover the expense date.
        Initialize();

        // [GIVEN] The card expired before the expense date.
        CorpCard.Get('CORPCARD-0001');
        CorpCardTestLib.InitializeExpense(Expense, CorpCard);
        CorpCard."Valid To" := WorkDate() - 1;
        CorpCard.Modify();

        // [WHEN] The expired card is selected.
        asserterror Expense.Validate("Corporate Card Id", CorpCard."Card Id");

        // [THEN] The invalid card date is reported.
        Assert.ExpectedError('is not valid');
    end;

    [Test]
    procedure CardCanBeSelectedForAnExpenseOnItsLastValidDay()
    var
        CorpCard: Record "EA Corp Card";
        Expense: Record Expense;
    begin
        // [SCENARIO] The card's last valid day is included without creating feed provenance.
        Initialize();

        // [GIVEN] The expense date equals the card's last valid day.
        CorpCard.Get('CORPCARD-0001');
        CorpCard."Valid To" := WorkDate();
        CorpCard.Modify();
        CorpCardTestLib.InitializeExpense(Expense, CorpCard);

        // [WHEN] The card is selected.
        Expense.Validate("Corporate Card Id", CorpCard."Card Id");

        // [THEN] Selection succeeds without linking a feed transaction.
        Assert.AreEqual(CorpCard."Card Id", Expense."Corporate Card Id", 'Card validity includes the last valid day.');
        Assert.AreEqual(0, Expense."Credit Card Feed No.", 'Selecting a card must not create a transaction link.');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure DraftMayOmitCardButReleaseRequiresSelection()
    var
        CorpCard: Record "EA Corp Card";
        Expense: Record Expense;
        ExpenseAgentSetup: Record "Expense Agent Setup";
        ExpensePaymentMethod: Record "Expense Payment Method";
        CorpCardSelectionMgt: Codeunit "EA Corp Card Selection Mgt";
    begin
        // [SCENARIO] With mandatory selection enabled, a manual card expense can be drafted without a card, but release requires an owned card.
        Initialize();

        // [GIVEN] Mandatory card selection is enabled and a saved corporate card expense draft has no selected card.
        ExpenseAgentSetup.Get();
        ExpenseAgentSetup.Validate("Require Corporate Card", true);
        ExpenseAgentSetup.Modify(true);
        CorpCard.Get('CORPCARD-0001');
        LibraryExpense.SetupNumberSeriesInExpenseMgmt();
        LibraryExpense.CreateExpense(Expense, CorpCard."Expense User No.", 'AIRLINE', '', '', false, '', 20);
        LibraryExpense.FindExpensePaymentMethod(ExpensePaymentMethod, ExpensePaymentMethod."Reimbursement Type"::"Credit Card");
        Expense.Validate("Payment Method Code", ExpensePaymentMethod.Code);
        Expense.Validate("Corporate Card Id", '');
        Expense.Modify(true);
        CorpCardSelectionMgt.ValidateExpenseCard(Expense, false);
        Commit();

        // [WHEN] The draft is released without selecting a card.
        asserterror Expense.PerformManualRelease();

        // [THEN] The missing card is reported.
        Assert.ExpectedError(Expense.FieldCaption("Corporate Card Id"));

        // [WHEN] An owned card is selected and the draft is released again.
        Expense.Get(Expense."No.");
        Expense.Validate("Corporate Card Id", CorpCard."Card Id");
        Expense.Modify(true);
        Expense.PerformManualRelease();

        // [THEN] Release succeeds.
        Assert.AreEqual(Expense.Status::Released, Expense.Status, 'Selecting an owned card must allow release.');
    end;

    [Test]
    procedure OptionalCardSelectionStillValidatesSelectedCardOnRelease()
    var
        CorpCard: Record "EA Corp Card";
        Expense: Record Expense;
        ExpenseAgentSetup: Record "Expense Agent Setup";
    begin
        // [SCENARIO] Optional card selection does not allow an expense to be released with a blocked selected card.
        Initialize();

        // [GIVEN] Mandatory selection is disabled and the card selected on an expense is subsequently blocked.
        ExpenseAgentSetup.Get();
        ExpenseAgentSetup.Validate("Require Corporate Card", false);
        ExpenseAgentSetup.Modify(true);
        CorpCard.Get('CORPCARD-0001');
        LibraryExpense.SetupNumberSeriesInExpenseMgmt();
        LibraryExpense.CreateExpense(Expense, CorpCard."Expense User No.", 'AIRLINE', '', '', false, '', 20);
        Expense.Validate("Corporate Card Id", CorpCard."Card Id");
        Expense.Modify(true);
        CorpCard.Blocked := true;
        CorpCard.Modify(true);
        Commit();

        // [WHEN] The expense is released.
        asserterror Expense.PerformManualRelease();

        // [THEN] The selected card is still validated.
        Assert.ExpectedError(CorpCard.FieldCaption(Blocked));
    end;

    [Test]
    procedure LinkedManualExpenseCannotReleaseWithChangedAmount()
    var
        Expense: Record Expense;
    begin
        // [SCENARIO] A manual expense must still match its linked feed amount when released, even when card selection is optional.
        Initialize();

        // [GIVEN] A legacy linked manual expense has an amount mismatch predating the edit lock.
        CreateLinkedManualExpense(Expense);
        Expense.Amount += 10;
        Expense.Modify(false);
        Commit();

        // [WHEN] The expense is released.
        asserterror Expense.PerformManualRelease();

        // [THEN] Release reports the feed amount mismatch.
        Assert.ExpectedError(Expense.FieldCaption(Amount));
    end;

    [Test]
    procedure LinkedManualExpenseCannotReleaseWithChangedCurrency()
    var
        Expense: Record Expense;
    begin
        // [SCENARIO] A manual expense must still match its linked feed currency when released, even when card selection is optional.
        Initialize();

        // [GIVEN] A legacy linked manual expense has a currency mismatch predating the edit lock.
        CreateLinkedManualExpense(Expense);
        Expense."Currency Code" := 'EUR';
        Expense.Modify(false);
        Commit();

        // [WHEN] The expense is released.
        asserterror Expense.PerformManualRelease();

        // [THEN] Release reports the feed currency mismatch.
        Assert.ExpectedError(Expense.FieldCaption("Currency Code"));
    end;

    [Test]
    procedure CorporateCardDraftCannotBeDeletedBeforeJoiningReport()
    var
        CorpCardTrans: Record "EA Corp Card Trans";
        Expense: Record Expense;
    begin
        // [SCENARIO] A feed-created draft cannot be deleted even before it joins an expense report.
        // [GIVEN] A draft expense linked to a corporate-card transaction and not assigned to a report.
        CreateCorporateCardDraft(Expense);
        Expense.TestField("Expense Report No.", '');
        CorpCardTrans.Get(Expense."Credit Card Feed No.");
        CorpCardTrans.TestField(Status, CorpCardTrans.Status::DraftCreated);
        Commit();

        // [WHEN] The draft expense is deleted with triggers.
        asserterror Expense.Delete(true);

        // [THEN] Deletion is rejected, and both records retain their links and the transaction's draft-created status.
        Assert.ExpectedError(StrSubstNo(CannotDeleteFeedLinkedExpenseErr, Expense."No.", CorpCardTrans."Entry No."));
        Expense.Get(Expense."No.");
        Expense.TestField("Credit Card Feed No.", CorpCardTrans."Entry No.");
        CorpCardTrans.Get(CorpCardTrans."Entry No.");
        CorpCardTrans.TestField("Expense No.", Expense."No.");
        CorpCardTrans.TestField(Status, CorpCardTrans.Status::DraftCreated);
    end;

    [Test]
    procedure ClearingFeedLinkInDeleteBufferCannotDeleteCorporateCardDraft()
    var
        CorpCardTrans: Record "EA Corp Card Trans";
        Expense: Record Expense;
    begin
        // [SCENARIO] Clearing only the deletion buffer's feed link cannot bypass protection of a stored feed-created draft.
        // [GIVEN] A stored draft expense linked to a corporate-card transaction.
        CreateCorporateCardDraft(Expense);
        CorpCardTrans.Get(Expense."Credit Card Feed No.");
        Commit();

        // [WHEN] The feed link is cleared only in the record buffer and deletion is attempted with triggers.
        Expense."Credit Card Feed No." := 0;
        asserterror Expense.Delete(true);

        // [THEN] Deletion is rejected using the stored link, and both records retain their links and draft-created status.
        Assert.ExpectedError(StrSubstNo(CannotDeleteFeedLinkedExpenseErr, Expense."No.", CorpCardTrans."Entry No."));
        Expense.Get(Expense."No.");
        Expense.TestField("Credit Card Feed No.", CorpCardTrans."Entry No.");
        CorpCardTrans.Get(CorpCardTrans."Entry No.");
        CorpCardTrans.TestField("Expense No.", Expense."No.");
        CorpCardTrans.TestField(Status, CorpCardTrans.Status::DraftCreated);
    end;

    [Test]
    procedure MatchedManualExpenseCannotBeDeleted()
    var
        CorpCardTrans: Record "EA Corp Card Trans";
        Expense: Record Expense;
    begin
        // [SCENARIO] A manual expense matched to a corporate-card transaction cannot be deleted.
        Initialize();

        // [GIVEN] A manual expense linked to a transaction with matched status.
        CreateLinkedManualExpense(Expense);
        CorpCardTrans.Get(Expense."Credit Card Feed No.");
        CorpCardTrans.TestField(Status, CorpCardTrans.Status::Matched);
        Commit();

        // [WHEN] The matched expense is deleted with triggers.
        asserterror Expense.Delete(true);

        // [THEN] Deletion is rejected, and both records retain their links and the transaction's matched status.
        Assert.ExpectedError(StrSubstNo(CannotDeleteFeedLinkedExpenseErr, Expense."No.", CorpCardTrans."Entry No."));
        Expense.Get(Expense."No.");
        Expense.TestField("Credit Card Feed No.", CorpCardTrans."Entry No.");
        CorpCardTrans.Get(CorpCardTrans."Entry No.");
        CorpCardTrans.TestField("Expense No.", Expense."No.");
        CorpCardTrans.TestField(Status, CorpCardTrans.Status::Matched);
    end;

    [Test]
    procedure ClearingReportLinkInDeleteBufferCannotDeleteManualExpense()
    var
        CorpCard: Record "EA Corp Card";
        Expense: Record Expense;
        ExpenseReportHeader: Record "Expense Report Header";
    begin
        // [SCENARIO] Clearing only the deletion buffer's report link cannot bypass protection of a stored manual expense.
        Initialize();

        // [GIVEN] A manual expense assigned to a report without a linked corporate-card transaction.
        CorpCard.Get('CORPCARD-0001');
        CorpCardTestLib.InsertExpense(Expense, CorpCard);
        Expense.TestField("Credit Card Feed No.", 0);
        LibraryExpense.CreateExpenseReport(ExpenseReportHeader, Expense."Expense User No.", '', '');
        Expense."Expense Report No." := ExpenseReportHeader."No.";
        Expense.Modify();
        Commit();

        // [WHEN] The report link is cleared only in the record buffer and deletion is attempted with triggers.
        Expense."Expense Report No." := '';
        asserterror Expense.Delete(true);

        // [THEN] Deletion is rejected using the stored report link, and the expense retains that link.
        Assert.ExpectedError(StrSubstNo(CannotDeleteWithExpenseReportErr, Expense."No.", ExpenseReportHeader."No."));
        Expense.Get(Expense."No.");
        Expense.TestField("Expense Report No.", ExpenseReportHeader."No.");
    end;

    [Test]
    procedure UnlinkedManualCardExpenseCanStillBeDeleted()
    var
        CorpCard: Record "EA Corp Card";
        Expense: Record Expense;
    begin
        // [SCENARIO] A manual corporate-card expense without a feed link remains deletable.
        Initialize();

        // [GIVEN] A manual card expense with no linked corporate-card transaction.
        CorpCard.Get('CORPCARD-0001');
        CorpCardTestLib.InsertExpense(Expense, CorpCard);
        Expense.TestField("Credit Card Feed No.", 0);

        // [WHEN] The expense is deleted with triggers.
        Expense.Delete(true);

        // [THEN] The expense no longer exists.
        Assert.IsFalse(Expense.Get(Expense."No."), 'An unlinked manual card expense must remain deletable.');
    end;

    [Test]
    procedure FeedLinkedExpenseCannotSelectAnotherCard()
    var
        CorpCard: Record "EA Corp Card";
        OtherCard: Record "EA Corp Card";
        CorpCardTrans: Record "EA Corp Card Trans";
        Expense: Record Expense;
    begin
        // [SCENARIO] An expense linked to a feed must retain the feed's card identity.
        Initialize();

        // [GIVEN] An expense references a transaction from one of two owned cards.
        CorpCard.Get('CORPCARD-0001');
        CreateSecondCard(OtherCard, CorpCard);
        CorpCardTestLib.InitializeExpense(Expense, CorpCard);
        CorpCardTestLib.CreateTransaction(CorpCardTrans, CorpCard);
        Expense."Credit Card Feed No." := CorpCardTrans."Entry No.";
        Expense."Corporate Card Id" := CorpCard."Card Id";

        // [WHEN] The other card is selected for the linked expense.
        asserterror Expense.Validate("Corporate Card Id", OtherCard."Card Id");

        // [THEN] Changing the linked card identity is rejected.
        Assert.ExpectedError(Expense.FieldCaption("Corporate Card Id"));
    end;

    [Test]
    procedure FeedLinkedCardCannotBeClearedThroughDirectModification()
    var
        CorpCard: Record "EA Corp Card";
        CorpCardTrans: Record "EA Corp Card Trans";
        Expense: Record Expense;
    begin
        // [SCENARIO] Direct record modification cannot remove the card identity from a feed-linked expense.
        Initialize();

        // [GIVEN] A persisted expense has a selected card and a feed link.
        CorpCard.Get('CORPCARD-0001');
        CorpCardTestLib.InsertExpense(Expense, CorpCard);
        CorpCardTestLib.CreateTransaction(CorpCardTrans, CorpCard);
        Expense."Credit Card Feed No." := CorpCardTrans."Entry No.";
        Expense.Modify(true);

        // [WHEN] The card is cleared and the expense is modified with table triggers.
        Expense."Corporate Card Id" := '';

        asserterror Expense.Modify(true);

        // [THEN] Removing the linked card identity is rejected.
        Assert.ExpectedError(Expense.FieldCaption("Corporate Card Id"));
    end;

    [Test]
    procedure FeedLinkedReportLineCardCannotBeClearedThroughDirectModification()
    var
        CorpCard: Record "EA Corp Card";
        CorpCardTrans: Record "EA Corp Card Trans";
        ExpenseReportLine: Record "Expense Report Line";
    begin
        // [SCENARIO] Report lines retain their feed-linked card identity even when validation is bypassed.
        Initialize();

        // [GIVEN] A persisted report line references a card and its feed transaction.
        CorpCard.Get('CORPCARD-0001');
        CorpCardTestLib.CreateTransaction(CorpCardTrans, CorpCard);
        ExpenseReportLine."Document No." := CopyStr(Format(CreateGuid()), 1, MaxStrLen(ExpenseReportLine."Document No."));
        ExpenseReportLine."Line No." := 10000;
        ExpenseReportLine."Expense User No." := CorpCard."Expense User No.";
        ExpenseReportLine."Reimbursement Type" := ExpenseReportLine."Reimbursement Type"::"Credit Card";
        ExpenseReportLine."Expense Date" := WorkDate();
        ExpenseReportLine."Corporate Card Id" := CorpCard."Card Id";
        ExpenseReportLine."Credit Card Feed No." := CorpCardTrans."Entry No.";
        ExpenseReportLine.Insert();

        // [WHEN] The card is cleared and the report line is modified with table triggers.
        ExpenseReportLine."Corporate Card Id" := '';

        asserterror ExpenseReportLine.Modify(true);

        // [THEN] Removing the linked card identity is rejected.
        Assert.ExpectedError(ExpenseReportLine.FieldCaption("Corporate Card Id"));
    end;

    [Test]
    procedure BlockedCardDoesNotPreventExpenseDescriptionChanges()
    var
        CorpCard: Record "EA Corp Card";
        Expense: Record Expense;
    begin
        // [SCENARIO] Blocking a previously selected card does not prevent receipt-description corrections.
        Initialize();

        // [GIVEN] An expense already references a card that is subsequently blocked.
        CorpCard.Get('CORPCARD-0001');
        CorpCardTestLib.InsertExpense(Expense, CorpCard);
        CorpCard.Blocked := true;
        CorpCard.Modify();

        // [WHEN] The expense description is updated.
        Expense.Description := 'Updated receipt details';

        Expense.Modify(true);

        // [THEN] The description change is saved.
        Expense.Get(Expense."No.");
        Expense.TestField(Description, 'Updated receipt details');
    end;

    [Test]
    procedure MatchingUsesCardIdentityRatherThanLastFourDigits()
    var
        CorpCard: Record "EA Corp Card";
        OtherCard: Record "EA Corp Card";
        CorpCardTrans: Record "EA Corp Card Trans";
        Expense: Record Expense;
        OtherExpense: Record Expense;
        CorpCardExpenseMatch: Codeunit "EA Corp Card Expense Match";
        MatchedDocumentId: RecordId;
    begin
        // [SCENARIO] Identical card suffixes do not make expenses paid with different cards interchangeable.
        Initialize();

        // [GIVEN] Two expenses use distinct cards with identical suffixes, and a feed arrives for the first card.
        CorpCard.Get('CORPCARD-0001');
        CreateSecondCard(OtherCard, CorpCard);
        CorpCardTestLib.InsertExpense(Expense, CorpCard);
        CorpCardTestLib.InsertExpense(OtherExpense, OtherCard);
        CorpCardTestLib.CreateTransaction(CorpCardTrans, CorpCard);

        // [WHEN] The feed is matched to an existing expense.
        Assert.IsTrue(CorpCardExpenseMatch.MatchExistingExpense(CorpCardTrans, MatchedDocumentId), 'The selected card should identify the expense.');

        // [THEN] The expense using the exact card identity is selected.
        Assert.AreEqual(Expense.RecordId, MatchedDocumentId, 'An expense paid with another card must not match, even when both suffixes are identical.');
    end;

    [Test]
    procedure AmbiguousSelectedCardExpensesRequireReview()
    var
        CorpCard: Record "EA Corp Card";
        CorpCardTrans: Record "EA Corp Card Trans";
        Expense: Record Expense;
        OtherExpense: Record Expense;
        CorpCardExpenseMatch: Codeunit "EA Corp Card Expense Match";
        MatchedDocumentId: RecordId;
    begin
        // [SCENARIO] Multiple matching expenses require review rather than an arbitrary link.
        Initialize();

        // [GIVEN] Two expenses use the same card and match the incoming transaction.
        CorpCard.Get('CORPCARD-0001');
        CorpCardTestLib.InsertExpense(Expense, CorpCard);
        CorpCardTestLib.InsertExpense(OtherExpense, CorpCard);
        CorpCardTestLib.CreateTransaction(CorpCardTrans, CorpCard);

        // [WHEN] The feed is matched to an existing expense.
        asserterror CorpCardExpenseMatch.MatchExistingExpense(CorpCardTrans, MatchedDocumentId);

        // [THEN] The ambiguous match is reported.
        Assert.ExpectedError('More than one expense');
    end;

    [Test]
    procedure NearAmountMatchRequiresReviewInsteadOfAnotherExpense()
    var
        CorpCard: Record "EA Corp Card";
        CorpCardTrans: Record "EA Corp Card Trans";
        Expense: Record Expense;
        CorpCardExpenseMatch: Codeunit "EA Corp Card Expense Match";
        MatchedDocumentId: RecordId;
    begin
        // [SCENARIO] A near amount match requires review before linking the feed.
        Initialize();

        // [GIVEN] An expense uses the incoming transaction's card but has a slightly different amount.
        CorpCard.Get('CORPCARD-0001');
        CorpCardTestLib.InsertExpense(Expense, CorpCard);
        Expense.Amount := 19;
        Expense.Modify();
        CorpCardTestLib.CreateTransaction(CorpCardTrans, CorpCard);

        // [WHEN] The feed is matched to an existing expense.
        asserterror CorpCardExpenseMatch.MatchExistingExpense(CorpCardTrans, MatchedDocumentId);

        // [THEN] The amount difference requires review instead of being treated as no match.
        Assert.ExpectedError('Review the amount before linking');
    end;

    [Test]
    procedure CardTransactionDraftRetainsCorporateCardSource()
    var
        CorpCardTrans: Record "EA Corp Card Trans";
        Expense: Record Expense;
    begin
        // [SCENARIO] Non-financial edits and unchanged financial values preserve a feed-created draft's provenance.
        // [GIVEN] A corporate card draft references its originating transaction.
        CreateCorporateCardDraft(Expense);
        CorpCardTrans.Get(Expense."Credit Card Feed No.");

        // [WHEN] Existing financial values are revalidated and receipt details are edited.
        Expense.Validate(Amount, Expense.Amount);
        Expense.Validate("Expense Date", Expense."Expense Date");
        Expense.Validate("Currency Code", Expense."Currency Code");
        Expense.Description := 'Receipt details';
        Expense.Modify(true);

        // [THEN] The draft retains its corporate card source, feed link, and description change.
        Expense.Get(Expense."No.");
        Expense.TestField(Source, Expense.Source::CorporateCard);
        Expense.TestField("Credit Card Feed No.", CorpCardTrans."Entry No.");
        Expense.TestField(Description, 'Receipt details');
    end;

    [Test]
    procedure CorporateCardDraftRejectsAmountChange()
    var
        Expense: Record Expense;
    begin
        // [SCENARIO] A feed-created expense must retain the transaction's captured amount.
        // [GIVEN] A corporate card draft has been created from a transaction.
        CreateCorporateCardDraft(Expense);

        // [WHEN] The captured amount is changed through validation.
        asserterror Expense.Validate(Amount, Expense.Amount + 1);

        // [THEN] The amount change is rejected.
        Assert.ExpectedError(Expense.FieldCaption(Amount) + ' cannot be changed');
    end;

    [Test]
    procedure CorporateCardDraftRejectsExpenseDateChange()
    var
        Expense: Record Expense;
    begin
        // [SCENARIO] A feed-created expense must retain the transaction's captured date.
        // [GIVEN] A corporate card draft has been created from a transaction.
        CreateCorporateCardDraft(Expense);

        // [WHEN] The captured date is changed through validation.
        asserterror Expense.Validate("Expense Date", CalcDate('<1D>', Expense."Expense Date"));

        // [THEN] The date change is rejected.
        Assert.ExpectedError(Expense.FieldCaption("Expense Date") + ' cannot be changed');
    end;

    [Test]
    procedure CorporateCardDraftRejectsCurrencyValidation()
    var
        Expense: Record Expense;
    begin
        // [SCENARIO] A feed-created expense must retain the transaction's captured currency.
        // [GIVEN] A corporate card draft has been created from a transaction.
        CreateCorporateCardDraft(Expense);

        // [WHEN] A different currency is validated.
        asserterror Expense.Validate("Currency Code", 'EUR');

        // [THEN] The currency change is rejected.
        Assert.ExpectedError(Expense.FieldCaption("Currency Code") + ' cannot be changed');
    end;

    [Test]
    procedure CorporateCardDraftRejectsCurrencyAssignedWithoutValidation()
    var
        Expense: Record Expense;
    begin
        // [SCENARIO] Direct assignment cannot bypass a feed-created draft's currency protection.
        // [GIVEN] A corporate card draft has been created from a transaction.
        CreateCorporateCardDraft(Expense);

        // [WHEN] A different currency is assigned and the expense is modified with table triggers.
        Expense."Currency Code" := 'EUR';

        asserterror Expense.Modify(true);

        // [THEN] The currency change is rejected.
        Assert.ExpectedError(Expense.FieldCaption("Currency Code") + ' cannot be changed');
    end;

    [Test]
    procedure LinkingBlankCardExpenseRejectsChangedAmount()
    var
        CorpCard: Record "EA Corp Card";
        CorpCardTrans: Record "EA Corp Card Trans";
        Expense: Record Expense;
        CorpCardExpenseMatch: Codeunit "EA Corp Card Expense Match";
    begin
        // [SCENARIO] Linking cannot assign a card or feed to a manual expense whose amount differs from the transaction.
        Initialize();

        // [GIVEN] An unlinked expense has no selected card and its amount differs from the incoming transaction.
        CorpCard.Get('CORPCARD-0001');
        CorpCardTestLib.InitializeExpense(Expense, CorpCard);
        Expense.Insert(true);
        CorpCardTestLib.CreateTransaction(CorpCardTrans, CorpCard);
        Expense.Amount := CorpCardTrans.Amount + 1;
        Expense.Modify();
        // Preserve the fixture for the post-error checks when asserterror rolls back.
        Commit();

        // [WHEN] The transaction is linked to the expense.
        asserterror CorpCardExpenseMatch.LinkExpense(CorpCardTrans, Expense."No.");

        // [THEN] The amount mismatch is reported and neither card identity nor feed provenance is assigned.
        Assert.ExpectedError(Expense.FieldCaption(Amount));
        Expense.Get(Expense."No.");
        Expense.TestField("Corporate Card Id", '');
        Expense.TestField("Credit Card Feed No.", 0);
    end;

    [Test]
    procedure LinkingBlankCardExpenseRejectsChangedCurrency()
    var
        CorpCard: Record "EA Corp Card";
        CorpCardTrans: Record "EA Corp Card Trans";
        Expense: Record Expense;
        CorpCardExpenseMatch: Codeunit "EA Corp Card Expense Match";
    begin
        // [SCENARIO] Linking cannot assign a card or feed to a manual expense whose currency differs from the transaction.
        Initialize();

        // [GIVEN] An unlinked expense has no selected card and uses a different currency from the incoming transaction.
        CorpCard.Get('CORPCARD-0001');
        CorpCardTestLib.InitializeExpense(Expense, CorpCard);
        Expense.Insert(true);
        CorpCardTestLib.CreateTransaction(CorpCardTrans, CorpCard);
        Expense."Currency Code" := 'EUR';
        Expense.Modify();
        // Preserve the fixture for the post-error checks when asserterror rolls back.
        Commit();

        // [WHEN] The transaction is linked to the expense.
        asserterror CorpCardExpenseMatch.LinkExpense(CorpCardTrans, Expense."No.");

        // [THEN] The currency mismatch is reported and neither card identity nor feed provenance is assigned.
        Assert.ExpectedError(Expense.FieldCaption("Currency Code"));
        Expense.Get(Expense."No.");
        Expense.TestField("Corporate Card Id", '');
        Expense.TestField("Credit Card Feed No.", 0);
    end;

    [Test]
    procedure LinkingBlankCardExpenseRejectsDateOutsideWindow()
    begin
        // [SCENARIO] A manual expense without a selected card cannot link outside the date matching window.
        // [GIVEN] An unlinked manual expense has no selected card.
        // [WHEN] Linking is attempted just before and just after the allowed date range.
        // [THEN] Both attempts fail without linking the expense or transaction.
        VerifyLinkRejectsDateOutsideWindow(false);
    end;

    [Test]
    procedure LinkingSelectedCardExpenseRejectsDateOutsideWindow()
    begin
        // [SCENARIO] Selecting a card does not bypass the date matching window when linking an expense.
        // [GIVEN] An unlinked manual expense has the transaction's card selected.
        // [WHEN] Linking is attempted just before and just after the allowed date range.
        // [THEN] Both attempts fail without linking the expense or transaction.
        VerifyLinkRejectsDateOutsideWindow(true);
    end;

    [Test]
    procedure LinkingBlankCardExpenseAcceptsDateWindowBoundaries()
    var
        CorpCard: Record "EA Corp Card";
        CorpCardTrans: Record "EA Corp Card Trans";
        Expense: Record Expense;
        ExpenseAgentSetup: Record "Expense Agent Setup";
        CorpCardExpenseMatch: Codeunit "EA Corp Card Expense Match";
        Boundary: Integer;
    begin
        // [SCENARIO] The first and last dates in the matching window allow linking an expense without a selected card.
        Initialize();

        // [GIVEN] The corporate card date matching window is configured.
        CorpCard.Get('CORPCARD-0001');
        ExpenseAgentSetup.Get();
        for Boundary := 0 to 1 do begin
            // [GIVEN] An unlinked expense without a selected card falls exactly on one boundary of the window.
            CorpCardTestLib.CreateTransaction(CorpCardTrans, CorpCard);
            CorpCardTestLib.InitializeExpense(Expense, CorpCard);
            Expense."Expense Date" := CorpCardTrans."Trans Date" + (2 * Boundary - 1) * ExpenseAgentSetup."Corp Card Date Match Window";
            Expense.Insert(true);

            // [WHEN] The transaction is linked to the expense.
            CorpCardExpenseMatch.LinkExpense(CorpCardTrans, Expense."No.");

            // [THEN] Both boundary dates allow assigning the card identity and feed provenance.
            Expense.Get(Expense."No.");
            Expense.TestField("Corporate Card Id", CorpCard."Card Id");
            Expense.TestField("Credit Card Feed No.", CorpCardTrans."Entry No.");
        end;
    end;

    local procedure VerifyLinkRejectsDateOutsideWindow(SelectCard: Boolean)
    var
        CorpCard: Record "EA Corp Card";
        CorpCardTrans: Record "EA Corp Card Trans";
        Expense: Record Expense;
        ExpenseAgentSetup: Record "Expense Agent Setup";
        CorpCardExpenseMatch: Codeunit "EA Corp Card Expense Match";
        Boundary: Integer;
    begin
        Initialize();

        // [GIVEN] An unlinked manual expense has the requested card-selection state and an incoming transaction.
        CorpCard.Get('CORPCARD-0001');
        ExpenseAgentSetup.Get();
        CorpCardTestLib.InitializeExpense(Expense, CorpCard);
        if SelectCard then
            Expense."Corporate Card Id" := CorpCard."Card Id";
        Expense.Insert(true);
        CorpCardTestLib.CreateTransaction(CorpCardTrans, CorpCard);
        for Boundary := 0 to 1 do begin
            Expense."Expense Date" := CorpCardTrans."Trans Date" + (2 * Boundary - 1) * (ExpenseAgentSetup."Corp Card Date Match Window" + 1);
            Expense.Modify();
            // Preserve each boundary fixture for the post-error checks when asserterror rolls back.
            Commit();

            // [WHEN] The transaction is linked with an expense date just outside either boundary of the window.
            asserterror CorpCardExpenseMatch.LinkExpense(CorpCardTrans, Expense."No.");

            // [THEN] The date mismatch is reported and neither record receives a feed link.
            Assert.ExpectedError('outside the matching date window');
            Expense.Get(Expense."No.");
            Expense.TestField("Credit Card Feed No.", 0);
            CorpCardTrans.Get(CorpCardTrans."Entry No.");
            CorpCardTrans.TestField("Expense No.", '');
        end;
    end;

    [Test]
    procedure MatchedManualExpenseRejectsFinancialEditing()
    var
        CorpCard: Record "EA Corp Card";
        CorpCardTrans: Record "EA Corp Card Trans";
        Expense: Record Expense;
        CorpCardExpenseMatch: Codeunit "EA Corp Card Expense Match";
    begin
        // [SCENARIO] Linking a manual expense locks the transaction values.
        Initialize();

        // [GIVEN] A manual expense is linked to its matching card transaction.
        CorpCard.Get('CORPCARD-0001');
        CorpCardTestLib.InsertExpense(Expense, CorpCard);
        CorpCardTestLib.CreateTransaction(CorpCardTrans, CorpCard);
        CorpCardExpenseMatch.LinkExpense(CorpCardTrans, Expense."No.");
        Expense.Get(Expense."No.");
        Commit();

        // [WHEN] Each card value (amount, date and currency) is changed.
        // [THEN] Each change is rejected.
        asserterror Expense.Validate(Amount, CorpCardTrans.Amount + 1);
        Assert.ExpectedError(StrSubstNo(CardExpenseFieldCannotChangeErr, Expense.FieldCaption(Amount)));
        Expense.Get(Expense."No.");
        asserterror Expense.Validate("Expense Date", CalcDate('<1D>', Expense."Expense Date"));
        Assert.ExpectedError(StrSubstNo(CardExpenseFieldCannotChangeErr, Expense.FieldCaption("Expense Date")));
        Expense.Get(Expense."No.");
        Expense."Currency Code" := 'EUR';
        asserterror Expense.Modify(true);
        Assert.ExpectedError(StrSubstNo(CardExpenseFieldCannotChangeErr, Expense.FieldCaption("Currency Code")));
    end;

    [Test]
    procedure MatchedManualExpenseKeepsDescriptionEditable()
    var
        CorpCard: Record "EA Corp Card";
        CorpCardTrans: Record "EA Corp Card Trans";
        Expense: Record Expense;
        CorpCardExpenseMatch: Codeunit "EA Corp Card Expense Match";
    begin
        // [SCENARIO] Linking a manual expense does not lock the user's description.
        Initialize();

        // [GIVEN] A manual expense is linked to its matching card transaction.
        CorpCard.Get('CORPCARD-0001');
        CorpCardTestLib.InsertExpense(Expense, CorpCard);
        CorpCardTestLib.CreateTransaction(CorpCardTrans, CorpCard);
        CorpCardExpenseMatch.LinkExpense(CorpCardTrans, Expense."No.");
        Expense.Get(Expense."No.");

        // [WHEN] The description is changed.
        Expense.Validate(Description, 'Updated description');
        Expense.Modify(true);

        // [THEN] The description is saved without changing the card values, source or link.
        Expense.Get(Expense."No.");
        Expense.TestField(Source, Expense.Source::Manual);
        Expense.TestField(Description, 'Updated description');
        Expense.TestField(Amount, CorpCardTrans.Amount);
        Expense.TestField("Expense Date", CorpCardTrans."Trans Date");
        Expense.TestField("Currency Code", CorpCardTrans."Currency Code");
        Expense.TestField("Credit Card Feed No.", CorpCardTrans."Entry No.");
    end;

    [Test]
    procedure LinkedManualExpenseReportLineRejectsCardFieldValidation()
    var
        ExpenseReportLine: Record "Expense Report Line";
    begin
        // [SCENARIO] A linked manual expense's report line protects the same card fields as a card-created expense's line.
        Initialize();

        // [GIVEN] A report line for a manual expense linked to a card transaction.
        CreateLinkedManualExpenseReportLine(ExpenseReportLine);
        Commit();

        // [WHEN] Each card field (amount, currency, date, merchant, payment method and card) is validated with a new value.
        // [THEN] Each validation is rejected.
        asserterror ExpenseReportLine.Validate(Amount, ExpenseReportLine.Amount + 1);
        Assert.ExpectedError(StrSubstNo(CardLineSourceFieldCannotChangeErr, ExpenseReportLine.FieldCaption(Amount)));

        ExpenseReportLine.Get(ExpenseReportLine."Document No.", ExpenseReportLine."Line No.");
        asserterror ExpenseReportLine.Validate("Expense Currency Code", 'EUR');
        Assert.ExpectedError(StrSubstNo(CardLineSourceFieldCannotChangeErr, ExpenseReportLine.FieldCaption("Expense Currency Code")));

        ExpenseReportLine.Get(ExpenseReportLine."Document No.", ExpenseReportLine."Line No.");
        asserterror ExpenseReportLine.Validate("Expense Date", CalcDate('<1D>', ExpenseReportLine."Expense Date"));
        Assert.ExpectedError(StrSubstNo(CardLineSourceFieldCannotChangeErr, ExpenseReportLine.FieldCaption("Expense Date")));

        ExpenseReportLine.Get(ExpenseReportLine."Document No.", ExpenseReportLine."Line No.");
        asserterror ExpenseReportLine.Validate("Merchant Name", 'Changed merchant');
        Assert.ExpectedError(StrSubstNo(CardLineSourceFieldCannotChangeErr, ExpenseReportLine.FieldCaption("Merchant Name")));

        ExpenseReportLine.Get(ExpenseReportLine."Document No.", ExpenseReportLine."Line No.");
        asserterror ExpenseReportLine.Validate("Payment Method Code", 'CASH');
        Assert.ExpectedError(StrSubstNo(CardLineSourceFieldCannotChangeErr, ExpenseReportLine.FieldCaption("Payment Method Code")));

        ExpenseReportLine.Get(ExpenseReportLine."Document No.", ExpenseReportLine."Line No.");
        asserterror ExpenseReportLine.Validate("Corporate Card Id", 'CORPCARD-0002');
        Assert.ExpectedError(StrSubstNo(CardLineSourceFieldCannotChangeErr, ExpenseReportLine.FieldCaption("Corporate Card Id")));
    end;

    [Test]
    procedure LinkedManualExpenseReportLineRejectsDirectCardFieldChanges()
    var
        ExpenseReportLine: Record "Expense Report Line";
        OriginalAmount: Decimal;
    begin
        // [SCENARIO] Modifying a linked manual expense's report line cannot bypass card locks, but other details stay editable.
        Initialize();

        // [GIVEN] A report line for a manual expense linked to a card transaction.
        CreateLinkedManualExpenseReportLine(ExpenseReportLine);
        OriginalAmount := ExpenseReportLine.Amount;
        Commit();

        // [WHEN] The amount is changed directly and the line is modified.
        ExpenseReportLine.Amount += 1;
        asserterror ExpenseReportLine.Modify(true);

        // [THEN] The modification is rejected.
        Assert.ExpectedError(StrSubstNo(CardLineSourceFieldCannotChangeErr, ExpenseReportLine.FieldCaption(Amount)));

        // [WHEN] The description and justification are changed.
        ExpenseReportLine.Get(ExpenseReportLine."Document No.", ExpenseReportLine."Line No.");
        ExpenseReportLine.Validate(Description, 'User description');
        ExpenseReportLine.Validate(Justification, 'User justification');
        ExpenseReportLine.Modify(true);

        // [THEN] They are saved and the amount is unchanged.
        ExpenseReportLine.Get(ExpenseReportLine."Document No.", ExpenseReportLine."Line No.");
        ExpenseReportLine.TestField(Amount, OriginalAmount);
        ExpenseReportLine.TestField(Description, 'User description');
        ExpenseReportLine.TestField(Justification, 'User justification');
    end;

    [Test]
    procedure ManualExpenseReportLineSwitchedToEmployeePaidUpdatesSourceExpense()
    var
        Expense: Record Expense;
        ExpensePaymentMethod: Record "Expense Payment Method";
        ExpenseReportLine: Record "Expense Report Line";
    begin
        // [SCENARIO] A report line from a manual card expense can switch to employee paid; the source expense follows.
        Initialize();

        // [GIVEN] A report line for a manual expense paid with a card and not linked to a card transaction.
        CreateManualCardExpenseReportLine(Expense, ExpenseReportLine);
        LibraryExpense.FindExpensePaymentMethod(ExpensePaymentMethod, ExpensePaymentMethod."Reimbursement Type"::"Employee Paid");

        // [WHEN] The line's payment method changes to employee paid and its card is cleared.
        ExpenseReportLine.Validate("Payment Method Code", ExpensePaymentMethod.Code);
        ExpenseReportLine.Validate("Corporate Card Id", '');
        ExpenseReportLine.Modify(true);

        // [THEN] The line and its source expense are employee paid without a card.
        ExpenseReportLine.Get(ExpenseReportLine."Document No.", ExpenseReportLine."Line No.");
        ExpenseReportLine.TestField("Reimbursement Type", ExpenseReportLine."Reimbursement Type"::"Employee Paid");
        ExpenseReportLine.TestField("Corporate Card Id", '');
        Expense.Get(Expense."No.");
        Expense.TestField("Payment Method Code", ExpensePaymentMethod.Code);
        Expense.TestField("Reimbursement Type", Expense."Reimbursement Type"::"Employee Paid");
        Expense.TestField("Corporate Card Id", '');
        Expense.TestField("Reimbursable Amount", ExpenseReportLine."Reimbursable Amount");
    end;

    [Test]
    procedure EmployeePaidSourceExpenseIsNotMatchedToCardTransaction()
    var
        CorpCard: Record "EA Corp Card";
        CorpCardTrans: Record "EA Corp Card Trans";
        Expense: Record Expense;
        ExpensePaymentMethod: Record "Expense Payment Method";
        ExpenseReportLine: Record "Expense Report Line";
        CorpCardExpenseMatch: Codeunit "EA Corp Card Expense Match";
        MatchedDocumentId: RecordId;
    begin
        // [SCENARIO] Once a manual card expense's report line switches to employee paid, card matching no longer finds the expense.
        Initialize();

        // [GIVEN] A report line for a manual card expense, switched to employee paid without a card, and a card transaction with the same amount and date.
        CreateManualCardExpenseReportLine(Expense, ExpenseReportLine);
        LibraryExpense.FindExpensePaymentMethod(ExpensePaymentMethod, ExpensePaymentMethod."Reimbursement Type"::"Employee Paid");
        ExpenseReportLine.Validate("Payment Method Code", ExpensePaymentMethod.Code);
        ExpenseReportLine.Validate("Corporate Card Id", '');
        ExpenseReportLine.Modify(true);
        CorpCard.Get('CORPCARD-0001');
        CorpCardTestLib.CreateTransaction(CorpCardTrans, CorpCard);

        // [WHEN] The card transaction is matched against existing expenses.
        // [THEN] The employee-paid expense is not matched.
        Assert.IsFalse(CorpCardExpenseMatch.MatchExistingExpense(CorpCardTrans, MatchedDocumentId), 'An employee-paid expense must not match a card transaction.');
    end;

    [Test]
    procedure ManualExpenseReportLineSwitchedToCardPaymentUpdatesSourceExpense()
    var
        Expense: Record Expense;
        ExpensePaymentMethod: Record "Expense Payment Method";
        ExpenseReportLine: Record "Expense Report Line";
    begin
        // [SCENARIO] Changing only the payment method of an employee-paid manual line to a card payment updates the source expense when the line is saved.
        Initialize();

        // [GIVEN] A report line for a manual expense that is employee paid without a card.
        CreateManualCardExpenseReportLine(Expense, ExpenseReportLine);
        LibraryExpense.FindExpensePaymentMethod(ExpensePaymentMethod, ExpensePaymentMethod."Reimbursement Type"::"Employee Paid");
        ExpenseReportLine.Validate("Payment Method Code", ExpensePaymentMethod.Code);
        ExpenseReportLine.Validate("Corporate Card Id", '');
        ExpenseReportLine.Modify(true);
        LibraryExpense.FindExpensePaymentMethod(ExpensePaymentMethod, ExpensePaymentMethod."Reimbursement Type"::"Credit Card");

        // [WHEN] Only the line's payment method changes to a card payment.
        ExpenseReportLine.Get(ExpenseReportLine."Document No.", ExpenseReportLine."Line No.");
        ExpenseReportLine.Validate("Payment Method Code", ExpensePaymentMethod.Code);
        ExpenseReportLine.Modify(true);

        // [THEN] The line is a card payment and its source expense has the same payment values and reimbursable amount.
        ExpenseReportLine.Get(ExpenseReportLine."Document No.", ExpenseReportLine."Line No.");
        ExpenseReportLine.TestField("Reimbursement Type", ExpenseReportLine."Reimbursement Type"::"Credit Card");
        Expense.Get(Expense."No.");
        Expense.TestField("Payment Method Code", ExpensePaymentMethod.Code);
        Expense.TestField("Reimbursement Type", Expense."Reimbursement Type"::"Credit Card");
        Expense.TestField("Corporate Card Id", ExpenseReportLine."Corporate Card Id");
        Expense.TestField("Reimbursable Amount", ExpenseReportLine."Reimbursable Amount");
    end;

    [Test]
    procedure ManualExpenseReportLineSwitchedBackToCardIsMatchedToCardTransaction()
    var
        CorpCard: Record "EA Corp Card";
        CorpCardTrans: Record "EA Corp Card Trans";
        Expense: Record Expense;
        ExpensePaymentMethod: Record "Expense Payment Method";
        ExpenseReportLine: Record "Expense Report Line";
        CorpCardExpenseMatch: Codeunit "EA Corp Card Expense Match";
        MatchedDocumentId: RecordId;
    begin
        // [SCENARIO] Once an employee-paid manual line is corrected to a card, card matching finds its source expense instead of needing a new draft.
        Initialize();

        // [GIVEN] A report line for a manual expense switched to employee paid and then corrected back to the card, and a card transaction with the same amount and date.
        CreateManualCardExpenseReportLine(Expense, ExpenseReportLine);
        CorpCard.Get('CORPCARD-0001');
        LibraryExpense.FindExpensePaymentMethod(ExpensePaymentMethod, ExpensePaymentMethod."Reimbursement Type"::"Employee Paid");
        ExpenseReportLine.Validate("Payment Method Code", ExpensePaymentMethod.Code);
        ExpenseReportLine.Validate("Corporate Card Id", '');
        ExpenseReportLine.Modify(true);
        LibraryExpense.FindExpensePaymentMethod(ExpensePaymentMethod, ExpensePaymentMethod."Reimbursement Type"::"Credit Card");
        ExpenseReportLine.Get(ExpenseReportLine."Document No.", ExpenseReportLine."Line No.");
        ExpenseReportLine.Validate("Payment Method Code", ExpensePaymentMethod.Code);
        ExpenseReportLine.Validate("Corporate Card Id", CorpCard."Card Id");
        ExpenseReportLine.Modify(true);
        CorpCardTestLib.CreateTransaction(CorpCardTrans, CorpCard);

        // [WHEN] The card transaction is matched against existing expenses.
        // [THEN] The source expense is matched.
        Assert.IsTrue(CorpCardExpenseMatch.MatchExistingExpense(CorpCardTrans, MatchedDocumentId), 'The corrected source expense must match the card transaction.');
        Assert.AreEqual(Expense.RecordId(), MatchedDocumentId, 'The card transaction must match the source expense of the corrected line.');
    end;

    [Test]
    procedure ManualExpenseReportLineSwitchedToAnotherCardUpdatesSourceExpense()
    var
        CorpCard: Record "EA Corp Card";
        Expense: Record Expense;
        ExpenseReportLine: Record "Expense Report Line";
        OtherCardId: Code[50];
    begin
        // [SCENARIO] A report line from a manual card expense can switch to another card of the same user; the source expense follows.
        Initialize();

        // [GIVEN] A report line for a manual expense paid with a card, and a second card for the same user.
        CreateManualCardExpenseReportLine(Expense, ExpenseReportLine);
        CorpCard.Get('CORPCARD-0001');
        OtherCardId := CorpCardTestLib.CreateAdditionalCard(CorpCard, '9876');

        // [WHEN] The line's card changes to the second card.
        ExpenseReportLine.Validate("Corporate Card Id", OtherCardId);
        ExpenseReportLine.Modify(true);

        // [THEN] The line and its source expense use the second card.
        ExpenseReportLine.Get(ExpenseReportLine."Document No.", ExpenseReportLine."Line No.");
        ExpenseReportLine.TestField("Corporate Card Id", OtherCardId);
        Expense.Get(Expense."No.");
        Expense.TestField("Corporate Card Id", OtherCardId);
        Expense.TestField("Reimbursement Type", Expense."Reimbursement Type"::"Credit Card");
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure AutoDraftLinksExistingManualExpenseAndRetryDoesNotDuplicateIt()
    var
        CorpCard: Record "EA Corp Card";
        CorpCardStatement: Record "EA Corp Card Statement";
        CorpCardTrans: Record "EA Corp Card Trans";
        Expense: Record Expense;
        PostImportOrch: Codeunit "EA Corp Card Post Import Orch";
        ExpenseWriter: Codeunit "EA Corp Card Expense Writer";
        ExpenseCount: Integer;
    begin
        // [SCENARIO] Automatic draft processing links an existing manual expense and remains idempotent on retry.
        Initialize();

        // [GIVEN] An imported statement transaction matches an existing manual card expense.
        CorpCard.Get('CORPCARD-0001');
        CorpCardTestLib.InsertExpense(Expense, CorpCard);
        CorpCardTestLib.CreateStatement(CorpCardStatement, CorpCard."Provider Code", 'MANUAL-MATCH', 20, CorpCardStatement.Status::Imported);
        CorpCardStatement."Currency Code" := '';
        CorpCardStatement.Modify();
        CorpCardTestLib.CreateTransaction(CorpCardTrans, CorpCard);
        CorpCardTrans."Statement Entry No." := CorpCardStatement."Statement Entry No.";
        CorpCardTrans.Modify();
        ExpenseCount := Expense.Count();

        // [WHEN] Post-import processing runs twice for the statement.
        PostImportOrch.ProcessStatementPostImport(CorpCardStatement."Statement Entry No.", ExpenseWriter);
        PostImportOrch.ProcessStatementPostImport(CorpCardStatement."Statement Entry No.", ExpenseWriter);

        // [THEN] The transaction links the manual expense without creating a duplicate or changing its source.
        CorpCardTrans.Get(CorpCardTrans."Entry No.");
        Assert.AreEqual(CorpCardTrans.Status::Matched, CorpCardTrans.Status, 'AutoDraft must match the existing selected-card expense first.');
        Assert.AreEqual(Expense."No.", CorpCardTrans."Expense No.", 'The transaction must link the manually created expense.');
        Expense.Get(CorpCardTrans."Expense No.");
        Expense.TestField(Source, Expense.Source::Manual);
        Assert.AreEqual(ExpenseCount, Expense.Count(), 'Initial processing and retries must not create another expense.');
    end;

    [Test]
    procedure LateFeedUpdatesExistingReportLineWithoutChangingAmounts()
    var
        CorpCard: Record "EA Corp Card";
        CorpCardTrans: Record "EA Corp Card Trans";
        Expense: Record Expense;
        ExpenseReportLine: Record "Expense Report Line";
        CorpCardExpenseMatch: Codeunit "EA Corp Card Expense Match";
    begin
        // [SCENARIO] A late feed adds provenance to a submitted expense without changing report amounts.
        Initialize();

        // [GIVEN] A manual card expense is already submitted on an existing report line.
        CorpCard.Get('CORPCARD-0001');
        CorpCardTestLib.InsertExpense(Expense, CorpCard);
        Expense.Status := Expense.Status::Submitted;
        Expense."Expense Report No." := 'MANUAL-REPORT';
        Expense.Modify();
        ExpenseReportLine."Document No." := Expense."Expense Report No.";
        ExpenseReportLine."Line No." := 10000;
        ExpenseReportLine."Expense No." := Expense."No.";
        ExpenseReportLine."Corporate Card Id" := CorpCard."Card Id";
        ExpenseReportLine."Expense User No." := Expense."Expense User No.";
        ExpenseReportLine."Reimbursement Type" := Expense."Reimbursement Type";
        ExpenseReportLine."Expense Date" := Expense."Expense Date";
        ExpenseReportLine."Expense Currency Code" := Expense."Currency Code";
        ExpenseReportLine.Amount := Expense.Amount;
        ExpenseReportLine.Insert();
        CorpCardTestLib.CreateTransaction(CorpCardTrans, CorpCard);

        // [WHEN] The late feed is linked to the submitted expense.
        CorpCardExpenseMatch.LinkExpense(CorpCardTrans, Expense."No.");

        // [THEN] The existing report line retains its amount and receives the link without another draft.
        ExpenseReportLine.Get(ExpenseReportLine."Document No.", ExpenseReportLine."Line No.");
        Assert.AreEqual(CorpCardTrans."Entry No.", ExpenseReportLine."Credit Card Feed No.", 'The existing report line must retain the late feed link.');
        Assert.AreEqual(20, ExpenseReportLine.Amount, 'Linking provenance must not change the report amount.');
        Assert.AreEqual(CorpCardTrans.Status::Submitted, CorpCardTrans.Status, 'An expense already in a report must not create another draft.');
    end;

    [Test]
    procedure LateFeedLinksPostedExpenseWithoutPostingAgain()
    var
        CorpCard: Record "EA Corp Card";
        CorpCardTrans: Record "EA Corp Card Trans";
        Expense: Record Expense;
        PostedExpenseReportHeader: Record "Posted Expense Report Header";
        PostedExpenseReportLine: Record "Posted Expense Report Line";
        GLEntry: Record "G/L Entry";
        VATEntry: Record "VAT Entry";
        CorpCardExpenseMatch: Codeunit "EA Corp Card Expense Match";
        MatchedDocumentId: RecordId;
        GLEntryCount: Integer;
        VATEntryCount: Integer;
        ExpenseCount: Integer;
    begin
        // [SCENARIO] A late feed links a genuinely posted manual expense without posting it again.
        Initialize();

        // [GIVEN] A manual card expense submitted and posted through the normal report lifecycle before its feed arrives.
        CorpCard.Get('CORPCARD-0001');
        CorpCardTestLib.PostManualExpense(Expense, PostedExpenseReportLine, CorpCard);
        PostedExpenseReportHeader.Get(PostedExpenseReportLine."Document No.");
        Expense.TestField(Status, Expense.Status::Submitted);
        Expense.TestField("Credit Card Feed No.", 0);
        PostedExpenseReportLine.TestField("Credit Card Feed No.", 0);
        GLEntry.SetRange("Document No.", PostedExpenseReportHeader."No.");
        Assert.IsFalse(GLEntry.IsEmpty(), 'The fixture must create real G/L entries for the original expense report.');
        GLEntry.SetRange("Document No.");
        CorpCardTestLib.CreateTransaction(CorpCardTrans, CorpCard);
        ExpenseCount := Expense.Count();
        GLEntryCount := GLEntry.Count();
        VATEntryCount := VATEntry.Count();

        // [WHEN] The late feed is matched and linked to the posted expense.
        Assert.IsTrue(CorpCardExpenseMatch.MatchExistingExpense(CorpCardTrans, MatchedDocumentId), 'Matching must include posted expenses.');
        CorpCardExpenseMatch.LinkExpense(CorpCardTrans, MatchedDocumentId);

        // [THEN] The existing posted report is linked without reopening the expense or creating expense, G/L, or VAT entries.
        PostedExpenseReportLine.Get(PostedExpenseReportLine."Document No.", PostedExpenseReportLine."Line No.");
        Expense.Get(Expense."No.");
        Expense.TestField("Credit Card Feed No.", CorpCardTrans."Entry No.");
        Expense.TestField(Source, Expense.Source::Manual);
        Assert.AreEqual(CorpCardTrans."Entry No.", PostedExpenseReportLine."Credit Card Feed No.", 'The posted line must retain the late feed link.');
        Assert.AreEqual(CorpCardTrans.Status::Posted, CorpCardTrans.Status, 'A late link must not submit the expense for posting again.');
        Assert.AreEqual(PostedExpenseReportHeader."No.", CorpCardTrans."Posted Expense Report No.", 'The existing posted report must be linked.');
        Assert.AreEqual(Expense.Status::Submitted, Expense.Status, 'Matching must not reopen an expense.');
        Assert.AreEqual(ExpenseCount, Expense.Count(), 'Matching must not create another expense.');
        Assert.AreEqual(GLEntryCount, GLEntry.Count(), 'Matching must not post G/L entries.');
        Assert.AreEqual(VATEntryCount, VATEntry.Count(), 'Matching must not post VAT entries.');
    end;

    [Test]
    procedure FeedLinksReleasedExpenseWithoutReopeningIt()
    var
        CorpCard: Record "EA Corp Card";
        CorpCardTrans: Record "EA Corp Card Trans";
        Expense: Record Expense;
        CorpCardExpenseMatch: Codeunit "EA Corp Card Expense Match";
        MatchedDocumentId: RecordId;
    begin
        // [SCENARIO] Late feed matching preserves an expense's released status.
        Initialize();

        // [GIVEN] A manually created card expense is released before its feed arrives.
        CorpCard.Get('CORPCARD-0001');
        CorpCardTestLib.InsertExpense(Expense, CorpCard);
        Expense.Status := Expense.Status::Released;
        Expense.Modify();
        CorpCardTestLib.CreateTransaction(CorpCardTrans, CorpCard);

        // [WHEN] The feed is matched and linked to the released expense.
        Assert.IsTrue(CorpCardExpenseMatch.MatchExistingExpense(CorpCardTrans, MatchedDocumentId), 'Matching must include released expenses.');
        CorpCardExpenseMatch.LinkExpense(CorpCardTrans, MatchedDocumentId);

        // [THEN] The expense remains released and receives the transaction link.
        Expense.Get(CorpCardTrans."Expense No.");
        Assert.AreEqual(Expense.Status::Released, Expense.Status, 'Linking provenance must not change document status.');
        Assert.AreEqual(CorpCardTrans."Entry No.", Expense."Credit Card Feed No.", 'The released expense must reference the transaction.');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure LateFeedLinksStandaloneReleasedReportLineWithoutAnotherDraft()
    var
        CorpCard: Record "EA Corp Card";
        CorpCardStatement: Record "EA Corp Card Statement";
        CorpCardTrans: Record "EA Corp Card Trans";
        Expense: Record Expense;
        ExpenseReportHeader: Record "Expense Report Header";
        ExpenseReportLine: Record "Expense Report Line";
        PostImportOrch: Codeunit "EA Corp Card Post Import Orch";
        ExpenseWriter: Codeunit "EA Corp Card Expense Writer";
        StatementMgt: Codeunit "EA Corp Card Statement Mgt";
        ExpenseCount: Integer;
    begin
        // [SCENARIO] A late feed links a standalone released report line without creating a source expense.
        Initialize();

        // [GIVEN] A released manual report line has no source expense and matches an imported transaction.
        CorpCard.Get('CORPCARD-0001');
        CreateStandaloneReportLine(ExpenseReportLine, CorpCard);
        CreateLateFeedStatement(CorpCardStatement, CorpCardTrans, CorpCard);
        ExpenseCount := Expense.Count();

        // [WHEN] Post-import processing runs twice and the statement is validated.
        PostImportOrch.ProcessStatementPostImport(CorpCardStatement."Statement Entry No.", ExpenseWriter);
        PostImportOrch.ProcessStatementPostImport(CorpCardStatement."Statement Entry No.", ExpenseWriter);
        StatementMgt.ValidateStatement(CorpCardStatement);

        // [THEN] The same line is linked without reopening the report, changing its amount, or creating a draft.
        CorpCardTrans.Get(CorpCardTrans."Entry No.");
        CorpCardTrans.TestField(Status, CorpCardTrans.Status::Submitted);
        CorpCardTrans.TestField("Expense No.", '');
        ExpenseReportLine.Get(ExpenseReportLine."Document No.", ExpenseReportLine."Line No.");
        ExpenseReportLine.TestField("Expense No.", '');
        ExpenseReportLine.TestField("Credit Card Feed No.", CorpCardTrans."Entry No.");
        ExpenseReportLine.TestField(Amount, 20);
        ExpenseReportHeader.Get(ExpenseReportLine."Document No.");
        ExpenseReportHeader.TestField(Status, ExpenseReportHeader.Status::Released);
        CorpCardStatement.TestField(Status, CorpCardStatement.Status::Validated);
        Assert.AreEqual(ExpenseCount, Expense.Count(), 'Processing and retries must not create another expense.');
    end;

    [Test]
    procedure MatchedStandaloneReportLineCannotBeDeleted()
    var
        CorpCard: Record "EA Corp Card";
        CorpCardTrans: Record "EA Corp Card Trans";
        ExpenseReportLine: Record "Expense Report Line";
    begin
        // [SCENARIO] Deleting a matched standalone report line cannot strand its corporate card transaction.
        Initialize();

        // [GIVEN] A standalone report line is linked to a submitted corporate card transaction.
        CorpCard.Get('CORPCARD-0001');
        CreateMatchedStandaloneReportLine(ExpenseReportLine, CorpCardTrans, CorpCard);
        // Preserve the fixture for the post-error checks when asserterror rolls back.
        Commit();

        // [WHEN] The matched line is deleted.
        asserterror ExpenseReportLine.Delete(true);

        // [THEN] Deletion is rejected and the line and transaction retain their link.
        Assert.ExpectedError(StrSubstNo(LinkedReportLineCannotDeleteErr, ExpenseReportLine."Document No.", ExpenseReportLine."Line No.", CorpCardTrans."Entry No."));
        ExpenseReportLine.Get(ExpenseReportLine."Document No.", ExpenseReportLine."Line No.");
        ExpenseReportLine.TestField("Credit Card Feed No.", CorpCardTrans."Entry No.");
        CorpCardTrans.Get(CorpCardTrans."Entry No.");
        CorpCardTrans.TestField(Status, CorpCardTrans.Status::Submitted);
    end;

    [Test]
    procedure ReportWithMatchedStandaloneLineCannotBeDeleted()
    var
        CorpCard: Record "EA Corp Card";
        CorpCardTrans: Record "EA Corp Card Trans";
        ExpenseReportHeader: Record "Expense Report Header";
        ExpenseReportLine: Record "Expense Report Line";
    begin
        // [SCENARIO] Deleting a report cannot bypass the protection of its matched standalone lines.
        Initialize();

        // [GIVEN] A report contains a standalone line linked to a submitted corporate card transaction.
        CorpCard.Get('CORPCARD-0001');
        CreateMatchedStandaloneReportLine(ExpenseReportLine, CorpCardTrans, CorpCard);
        ExpenseReportHeader.Get(ExpenseReportLine."Document No.");
        // Preserve the fixture for the post-error checks when asserterror rolls back.
        Commit();

        // [WHEN] The report is deleted.
        asserterror ExpenseReportHeader.Delete(true);

        // [THEN] Deletion is rejected and both the report and its linked line remain.
        Assert.ExpectedError(StrSubstNo(LinkedReportLineCannotDeleteErr, ExpenseReportLine."Document No.", ExpenseReportLine."Line No.", CorpCardTrans."Entry No."));
        ExpenseReportHeader.Get(ExpenseReportHeader."No.");
        ExpenseReportLine.Get(ExpenseReportLine."Document No.", ExpenseReportLine."Line No.");
        ExpenseReportLine.TestField("Credit Card Feed No.", CorpCardTrans."Entry No.");
        CorpCardTrans.Get(CorpCardTrans."Entry No.");
        CorpCardTrans.TestField(Status, CorpCardTrans.Status::Submitted);
    end;

    [Test]
    procedure MatchedStandaloneReportLineCanMoveToAnotherReport()
    var
        CorpCard: Record "EA Corp Card";
        CorpCardTrans: Record "EA Corp Card Trans";
        SourceExpenseReportHeader: Record "Expense Report Header";
        TargetExpenseReportHeader: Record "Expense Report Header";
        ExpenseReportLine: Record "Expense Report Line";
        ReleaseExpenseReportDocument: Codeunit "Release Exp. Report Document";
    begin
        // [SCENARIO] Moving a matched standalone line preserves its corporate card link in the target report.
        Initialize();

        // [GIVEN] A matched standalone line belongs to an open report and another open report has the same expense user.
        CorpCard.Get('CORPCARD-0001');
        CreateMatchedStandaloneReportLine(ExpenseReportLine, CorpCardTrans, CorpCard);
        SourceExpenseReportHeader.Get(ExpenseReportLine."Document No.");
        ReleaseExpenseReportDocument.PerformManualReopen(SourceExpenseReportHeader);
        LibraryExpense.CreateExpenseReport(TargetExpenseReportHeader, CorpCard."Expense User No.", '', '');

        // [WHEN] The matched line is moved to the target report.
        ExpenseReportLine.MoveToExpenseReport(TargetExpenseReportHeader."No.");

        // [THEN] Only the target line retains the feed and the transaction remains submitted.
        ExpenseReportLine.Get(ExpenseReportLine."Document No.", ExpenseReportLine."Line No.");
        ExpenseReportLine.TestField("Document No.", TargetExpenseReportHeader."No.");
        ExpenseReportLine.TestField("Credit Card Feed No.", CorpCardTrans."Entry No.");
        ExpenseReportLine.SetRange("Credit Card Feed No.", CorpCardTrans."Entry No.");
        Assert.RecordCount(ExpenseReportLine, 1);
        CorpCardTrans.Get(CorpCardTrans."Entry No.");
        CorpCardTrans.TestField(Status, CorpCardTrans.Status::Submitted);
    end;

    [Test]
    procedure DeletingPostedReportSourcePreservesCardLink()
    var
        CorpCard: Record "EA Corp Card";
        CorpCardTrans: Record "EA Corp Card Trans";
        ExpenseReportHeader: Record "Expense Report Header";
        ExpenseReportLine: Record "Expense Report Line";
        PostedExpenseReportHeader: Record "Posted Expense Report Header";
        PostedExpenseReportLine: Record "Posted Expense Report Line";
        CorpCardPostMgt: Codeunit "EA Corp Card Post Mgt";
    begin
        // [SCENARIO] Posting cleanup can delete a matched standalone source line once its posted line retains the feed.
        Initialize();

        // [GIVEN] Posting has copied the matched standalone line and linked the transaction to the posted report.
        CorpCard.Get('CORPCARD-0001');
        CreateMatchedStandaloneReportLine(ExpenseReportLine, CorpCardTrans, CorpCard);
        ExpenseReportHeader.Get(ExpenseReportLine."Document No.");
        PostedExpenseReportHeader."No." := ExpenseReportHeader."No.";
        PostedExpenseReportHeader."Expense User No." := CorpCard."Expense User No.";
        PostedExpenseReportHeader.Insert(false);
        PostedExpenseReportLine."Document No." := PostedExpenseReportHeader."No.";
        PostedExpenseReportLine."Line No." := ExpenseReportLine."Line No.";
        PostedExpenseReportLine."Corporate Card Id" := CorpCard."Card Id";
        PostedExpenseReportLine."Credit Card Feed No." := CorpCardTrans."Entry No.";
        PostedExpenseReportLine.Insert(false);
        CorpCardPostMgt.LinkPostedExpense(PostedExpenseReportLine, PostedExpenseReportHeader);

        // [WHEN] Posting cleanup deletes the unposted report and its source line.
        ExpenseReportHeader.Delete(true);

        // [THEN] The source line is removed without releasing the posted transaction or its feed link.
        ExpenseReportLine.SetRange("Document No.", ExpenseReportHeader."No.");
        Assert.RecordIsEmpty(ExpenseReportLine);
        PostedExpenseReportLine.Get(PostedExpenseReportLine."Document No.", PostedExpenseReportLine."Line No.");
        PostedExpenseReportLine.TestField("Credit Card Feed No.", CorpCardTrans."Entry No.");
        CorpCardTrans.Get(CorpCardTrans."Entry No.");
        CorpCardTrans.TestField(Status, CorpCardTrans.Status::Posted);
        CorpCardTrans.TestField("Posted Expense Report No.", PostedExpenseReportHeader."No.");
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure LateFeedLinksStandalonePostedLineAndTransfersOnlyLiability()
    var
        BankAccount: Record "Bank Account";
        BankAccountLedgerEntry: Record "Bank Account Ledger Entry";
        CorpCard: Record "EA Corp Card";
        CorpCardProvider: Record "EA Corp Card Provider";
        CorpCardStatement: Record "EA Corp Card Statement";
        CorpCardTrans: Record "EA Corp Card Trans";
        Expense: Record Expense;
        GLEntry: Record "G/L Entry";
        PostedExpenseReportLine: Record "Posted Expense Report Line";
        VATEntry: Record "VAT Entry";
        ExpenseWriter: Codeunit "EA Corp Card Expense Writer";
        LiabilityMgt: Codeunit "EA Corp Card Liability Mgt";
        LibraryERM: Codeunit "Library - ERM";
        PostImportOrch: Codeunit "EA Corp Card Post Import Orch";
        StatementMgt: Codeunit "EA Corp Card Statement Mgt";
        ExpenseCount: Integer;
        GLEntryCount: Integer;
        VATEntryCount: Integer;
    begin
        // [SCENARIO] A late feed for a standalone posted line can be validated and transferred without reposting expense or VAT.
        Initialize();

        // [GIVEN] A standalone manual card line was genuinely posted before its statement arrived.
        CorpCard.Get('CORPCARD-0001');
        CorpCardTestLib.PostManualReportLine(PostedExpenseReportLine, CorpCard);
        PostedExpenseReportLine.TestField("Expense No.", '');
        PostedExpenseReportLine.TestField("Credit Card Feed No.", 0);
        PostedExpenseReportLine.TestField("Card Payable Account No.");
        LibraryERM.CreateBankAccount(BankAccount);
        BankAccount.Validate("Currency Code", '');
        BankAccount.Modify(true);
        CorpCardTestLib.EnsureBankAccountPostingGroupAccount(BankAccount);
        CorpCardProvider.Get(CorpCard."Provider Code");
        CorpCardProvider.Validate("Corp Card Bank Account No.", BankAccount."No.");
        CorpCardProvider.Modify(true);
        CreateLateFeedStatement(CorpCardStatement, CorpCardTrans, CorpCard);
        ExpenseCount := Expense.Count();
        GLEntryCount := GLEntry.Count();
        VATEntryCount := VATEntry.Count();

        // [WHEN] The statement is processed twice, validated, and its original card liability is transferred.
        PostImportOrch.ProcessStatementPostImport(CorpCardStatement."Statement Entry No.", ExpenseWriter);
        PostImportOrch.ProcessStatementPostImport(CorpCardStatement."Statement Entry No.", ExpenseWriter);
        StatementMgt.ValidateStatement(CorpCardStatement);
        CorpCardTrans.Get(CorpCardTrans."Entry No.");
        LiabilityMgt.TransferLiability(CorpCardTrans, WorkDate());

        // [THEN] The existing posted line is linked and only the two liability accounts receive new entries.
        CorpCardTrans.TestField(Status, CorpCardTrans.Status::Posted);
        CorpCardTrans.TestField("Expense No.", '');
        CorpCardTrans.TestField("Posted Expense Report No.", PostedExpenseReportLine."Document No.");
        PostedExpenseReportLine.Get(PostedExpenseReportLine."Document No.", PostedExpenseReportLine."Line No.");
        PostedExpenseReportLine.TestField("Expense No.", '');
        PostedExpenseReportLine.TestField("Credit Card Feed No.", CorpCardTrans."Entry No.");
        PostedExpenseReportLine.TestField(Amount, 20);
        CorpCardStatement.TestField(Status, CorpCardStatement.Status::Validated);
        BankAccountLedgerEntry.Get(CorpCardTrans."Liability Bank Entry No.");
        BankAccountLedgerEntry.TestField("Bank Account No.", BankAccount."No.");
        BankAccountLedgerEntry.TestField(Amount, -20);
        Assert.AreEqual(ExpenseCount, Expense.Count(), 'Matching must not create a synthetic or duplicate expense.');
        Assert.AreEqual(GLEntryCount + 2, GLEntry.Count(), 'Only the liability transfer may create G/L entries.');
        Assert.AreEqual(VATEntryCount, VATEntry.Count(), 'Late matching and liability transfer must not post VAT again.');
    end;

    [Test]
    procedure StandaloneReportFeedCannotBeLinkedToAnotherDocument()
    var
        CorpCard: Record "EA Corp Card";
        CorpCardTrans: Record "EA Corp Card Trans";
        Expense: Record Expense;
        ExpenseReportLine: Record "Expense Report Line";
        OtherExpenseReportLine: Record "Expense Report Line";
        CorpCardExpenseMatch: Codeunit "EA Corp Card Expense Match";
    begin
        // [SCENARIO] A feed linked to a standalone open report cannot be reused even though its expense number is blank.
        Initialize();

        // [GIVEN] A transaction already links one standalone report line, and other matching documents exist.
        CorpCard.Get('CORPCARD-0001');
        CreateStandaloneReportLine(ExpenseReportLine, CorpCard);
        CorpCardTestLib.CreateTransaction(CorpCardTrans, CorpCard);
        CorpCardExpenseMatch.LinkExpense(CorpCardTrans, ExpenseReportLine.RecordId);
        CorpCardTrans.Modify(true);
        CreateStandaloneReportLine(OtherExpenseReportLine, CorpCard);
        CorpCardTestLib.InsertExpense(Expense, CorpCard);
        // Preserve the fixtures for both expected errors and the persisted-link checks.
        Commit();

        // [WHEN] The same transaction is linked to another report line or to a source expense.
        asserterror CorpCardExpenseMatch.LinkExpense(CorpCardTrans, OtherExpenseReportLine.RecordId);
        Assert.ExpectedError('already linked');
        asserterror CorpCardExpenseMatch.LinkExpense(CorpCardTrans, Expense."No.");

        // [THEN] Both link entry points reject reuse and leave the other documents unlinked.
        Assert.ExpectedError('already linked');
        ExpenseReportLine.Get(ExpenseReportLine."Document No.", ExpenseReportLine."Line No.");
        ExpenseReportLine.TestField("Credit Card Feed No.", CorpCardTrans."Entry No.");
        OtherExpenseReportLine.Get(OtherExpenseReportLine."Document No.", OtherExpenseReportLine."Line No.");
        OtherExpenseReportLine.TestField("Credit Card Feed No.", 0);
        Expense.Get(Expense."No.");
        Expense.TestField("Credit Card Feed No.", 0);
    end;

    [Test]
    procedure ExpenseAndStandaloneReportLineMatchRequireReview()
    var
        CorpCard: Record "EA Corp Card";
        CorpCardTrans: Record "EA Corp Card Trans";
        Expense: Record Expense;
        ExpenseReportLine: Record "Expense Report Line";
        CorpCardExpenseMatch: Codeunit "EA Corp Card Expense Match";
        MatchedDocumentId: RecordId;
    begin
        // [SCENARIO] Matching detects ambiguity across source expenses and standalone report lines.
        Initialize();

        // [GIVEN] An expense and a separate standalone report line both match the same transaction.
        CorpCard.Get('CORPCARD-0001');
        CorpCardTestLib.InsertExpense(Expense, CorpCard);
        CreateStandaloneReportLine(ExpenseReportLine, CorpCard);
        CorpCardTestLib.CreateTransaction(CorpCardTrans, CorpCard);

        // [WHEN] The transaction is matched.
        asserterror CorpCardExpenseMatch.MatchExistingExpense(CorpCardTrans, MatchedDocumentId);

        // [THEN] Neither candidate is chosen arbitrarily.
        Assert.ExpectedError('More than one expense');
    end;

    [Test]
    procedure StandaloneReportLineNearAmountMatchRequiresReview()
    var
        CorpCard: Record "EA Corp Card";
        CorpCardTrans: Record "EA Corp Card Trans";
        ExpenseReportLine: Record "Expense Report Line";
        CorpCardExpenseMatch: Codeunit "EA Corp Card Expense Match";
        MatchedDocumentId: RecordId;
    begin
        // [SCENARIO] A near amount on a standalone line prevents automatic creation of another expense.
        Initialize();

        // [GIVEN] A standalone line matches the card and date but differs in amount within the tolerance.
        CorpCard.Get('CORPCARD-0001');
        CreateStandaloneReportLine(ExpenseReportLine, CorpCard);
        ExpenseReportLine.Amount := 19;
        ExpenseReportLine.Modify(false);
        CorpCardTestLib.CreateTransaction(CorpCardTrans, CorpCard);

        // [WHEN] The transaction is matched.
        asserterror CorpCardExpenseMatch.MatchExistingExpense(CorpCardTrans, MatchedDocumentId);

        // [THEN] The amount difference is reported rather than falling through to draft creation.
        Assert.ExpectedError('Review the amount before linking');
    end;

    [Test]
    procedure LinkingExpenseRejectsChangedOpenReportFinancialValues()
    begin
        // [SCENARIO] A matching source expense cannot conceal independently edited financial values on its open report line.
        // [GIVEN] A source expense matches the feed, but its report line has a different amount, currency, or date.
        // [WHEN] Linking is attempted for each financial mismatch.
        // [THEN] Each mismatch is rejected without adding provenance to either record.
        VerifyOpenReportFinancialMismatchesAreRejected();
    end;

    [Test]
    procedure LinkingExpenseRejectsChangedPostedReportAmount()
    var
        CorpCard: Record "EA Corp Card";
        CorpCardTrans: Record "EA Corp Card Trans";
        Expense: Record Expense;
        PostedExpenseReportLine: Record "Posted Expense Report Line";
        CorpCardExpenseMatch: Codeunit "EA Corp Card Expense Match";
    begin
        // [SCENARIO] A matching source expense cannot conceal a different amount that was genuinely posted from its report line.
        Initialize();

        // [GIVEN] A source expense of 20 was added to a report, edited to 30 on the report line, and posted before its feed arrived.
        CorpCard.Get('CORPCARD-0001');
        CorpCardTestLib.PostManualExpense(Expense, PostedExpenseReportLine, CorpCard, 30);
        Expense.TestField(Amount, 20);
        PostedExpenseReportLine.TestField(Amount, 30);
        PostedExpenseReportLine.TestField("Card Liability Amount", -30);
        CorpCardTestLib.CreateTransaction(CorpCardTrans, CorpCard);
        // Preserve the fixture for the post-error checks when asserterror rolls back.
        Commit();

        // [WHEN] The feed of 20 is linked through its unchanged source expense.
        asserterror CorpCardExpenseMatch.LinkExpense(CorpCardTrans, Expense."No.");

        // [THEN] The posted amount mismatch is reported and neither document receives a feed link.
        Assert.ExpectedError(PostedExpenseReportLine.FieldCaption(Amount));
        Expense.Get(Expense."No.");
        Expense.TestField("Credit Card Feed No.", 0);
        PostedExpenseReportLine.Get(PostedExpenseReportLine."Document No.", PostedExpenseReportLine."Line No.");
        PostedExpenseReportLine.TestField("Credit Card Feed No.", 0);
        CorpCardTrans.Get(CorpCardTrans."Entry No.");
        CorpCardTrans.TestField("Expense No.", '');
        CorpCardTrans.TestField("Posted Expense Report No.", '');
    end;

    local procedure VerifyOpenReportFinancialMismatchesAreRejected()
    var
        CorpCard: Record "EA Corp Card";
        CorpCardTrans: Record "EA Corp Card Trans";
        Expense: Record Expense;
        ExpenseAgentSetup: Record "Expense Agent Setup";
        ExpenseReportLine: Record "Expense Report Line";
        CorpCardExpenseMatch: Codeunit "EA Corp Card Expense Match";
        ExpectedError: Text;
        MismatchNo: Integer;
    begin
        Initialize();

        // [GIVEN] An existing expense is represented by a report line and has a matching late feed.
        CorpCard.Get('CORPCARD-0001');
        ExpenseAgentSetup.Get();
        CorpCardTestLib.InsertExpense(Expense, CorpCard);
        CreateStandaloneReportLine(ExpenseReportLine, CorpCard);
        Expense."Expense Report No." := ExpenseReportLine."Document No.";
        Expense.Status := Expense.Status::Submitted;
        Expense.Modify(false);
        ExpenseReportLine."Expense No." := Expense."No.";
        CorpCardTestLib.CreateTransaction(CorpCardTrans, CorpCard);
        for MismatchNo := 1 to 3 do begin
            // [GIVEN] Only the report line differs in one financial value.
            ExpenseReportLine.Amount := Expense.Amount;
            ExpenseReportLine."Expense Currency Code" := Expense."Currency Code";
            ExpenseReportLine."Expense Date" := Expense."Expense Date";
            case MismatchNo of
                1:
                    ExpenseReportLine.Amount += 1;
                2:
                    ExpenseReportLine."Expense Currency Code" := 'EUR';
                3:
                    ExpenseReportLine."Expense Date" := CorpCardTrans."Trans Date" + ExpenseAgentSetup."Corp Card Date Match Window" + 1;
            end;
            ExpenseReportLine.Modify(false);
            case MismatchNo of
                1:
                    ExpectedError := ExpenseReportLine.FieldCaption(Amount);
                2:
                    ExpectedError := ExpenseReportLine.FieldCaption("Expense Currency Code");
                3:
                    ExpectedError := 'outside the matching date window';
            end;
            // Preserve each mismatch fixture for the post-error checks.
            Commit();

            // [WHEN] The transaction is linked through its unchanged source expense.
            asserterror CorpCardExpenseMatch.LinkExpense(CorpCardTrans, Expense."No.");

            // [THEN] The actual report mismatch is reported and neither document receives a feed link.
            Assert.ExpectedError(ExpectedError);
            Expense.Get(Expense."No.");
            Expense.TestField("Credit Card Feed No.", 0);
            CorpCardTrans.Get(CorpCardTrans."Entry No.");
            CorpCardTrans.TestField("Expense No.", '');
            CorpCardTrans.TestField("Posted Expense Report No.", '');
            ExpenseReportLine.Get(ExpenseReportLine."Document No.", ExpenseReportLine."Line No.");
            ExpenseReportLine.TestField("Credit Card Feed No.", 0);
        end;
    end;

    local procedure CreateMatchedStandaloneReportLine(var ExpenseReportLine: Record "Expense Report Line"; var CorpCardTrans: Record "EA Corp Card Trans"; CorpCard: Record "EA Corp Card")
    var
        CorpCardExpenseMatch: Codeunit "EA Corp Card Expense Match";
    begin
        CreateStandaloneReportLine(ExpenseReportLine, CorpCard);
        CorpCardTestLib.CreateTransaction(CorpCardTrans, CorpCard);
        CorpCardExpenseMatch.LinkExpense(CorpCardTrans, ExpenseReportLine.RecordId());
        CorpCardTrans.Modify(true);
        ExpenseReportLine.Get(ExpenseReportLine."Document No.", ExpenseReportLine."Line No.");
    end;

    local procedure CreateStandaloneReportLine(var ExpenseReportLine: Record "Expense Report Line"; CorpCard: Record "EA Corp Card")
    var
        ExpenseCategory: Record "Expense Category";
        ExpensePaymentMethod: Record "Expense Payment Method";
        ExpenseReportHeader: Record "Expense Report Header";
        ReleaseExpenseReportDocument: Codeunit "Release Exp. Report Document";
    begin
        LibraryExpense.SetupNumberSeriesInExpenseMgmt();
        LibraryExpense.FindExpensePaymentMethod(ExpensePaymentMethod, ExpensePaymentMethod."Reimbursement Type"::"Credit Card");
        LibraryExpense.CreateExpenseCategory(
            ExpenseCategory, ExpenseCategory."Reimbursement Type"::"Credit Card", ExpenseCategory."Expense Detail Required"::" ", ExpensePaymentMethod.Code);
        LibraryExpense.CreateExpenseReport(ExpenseReportHeader, CorpCard."Expense User No.", '', '');
        LibraryExpense.CreateExpenseReportLine(
            ExpenseReportLine, ExpenseReportHeader, CorpCard."Expense User No.", ExpenseCategory.Code, ExpensePaymentMethod.Code, false, '', 20);
        ExpenseReportLine.Validate("Corporate Card Id", CorpCard."Card Id");
        ExpenseReportLine.Validate("Expense Date", WorkDate());
        ExpenseReportLine.Modify(true);
        ReleaseExpenseReportDocument.PerformManualRelease(ExpenseReportHeader);
    end;

    local procedure CreateLateFeedStatement(var CorpCardStatement: Record "EA Corp Card Statement"; var CorpCardTrans: Record "EA Corp Card Trans"; CorpCard: Record "EA Corp Card")
    begin
        CorpCardTestLib.CreateStatement(
            CorpCardStatement, CorpCard."Provider Code",
            CopyStr(Format(CreateGuid()), 1, MaxStrLen(CorpCardStatement."Statement No.")), 20, CorpCardStatement.Status::Imported);
        CorpCardStatement."Currency Code" := '';
        CorpCardStatement."Period Start Date" := WorkDate();
        CorpCardStatement."Period End Date" := WorkDate();
        CorpCardStatement.Imported := 1;
        CorpCardStatement.Modify(true);
        CorpCardTestLib.CreateTransaction(CorpCardTrans, CorpCard);
        CorpCardTrans."Statement Entry No." := CorpCardStatement."Statement Entry No.";
        CorpCardTrans.Modify(true);
    end;

    [Test]
    procedure LegacyBlankCardCanBeDeletedWithUnlinkedExpenses()
    var
        CorpCard: Record "EA Corp Card";
        Expense: Record Expense;
    begin
        // [SCENARIO] Expenses without a corporate card do not prevent deleting a legacy blank-ID card.
        Initialize();

        // [GIVEN] An unlinked expense exists alongside a legacy card with a blank identifier.
        CorpCard.Get('CORPCARD-0001');
        CorpCardTestLib.InsertExpense(Expense, CorpCard);
        Expense."Corporate Card Id" := '';
        Expense.Modify();

        Clear(CorpCard);
        CorpCard.Init();
        // Reproduce a legacy record that predates mandatory identification and automatic numbering.
        CorpCard.Insert(false);

        // [WHEN] The legacy card is deleted with table triggers.
        CorpCard.Delete(true);

        // [THEN] The card is deleted and the expense remains unlinked.
        Assert.IsFalse(CorpCard.Get(''), 'A legacy blank-ID card must be deletable despite expenses without a corporate card.');
        Expense.Get(Expense."No.");
        Expense.TestField("Corporate Card Id", '');
    end;

    [Test]
    procedure ReferencedManualCardCannotBeDeletedBeforeFeedArrives()
    var
        CorpCard: Record "EA Corp Card";
        Expense: Record Expense;
    begin
        // [SCENARIO] A selected card remains protected from deletion even before a feed references it.
        Initialize();

        // [GIVEN] A manual expense references a card without an incoming feed.
        CorpCard.Get('CORPCARD-0001');
        CorpCardTestLib.InsertExpense(Expense, CorpCard);

        // [WHEN] The referenced card is deleted with table triggers.
        asserterror CorpCard.Delete(true);

        // [THEN] The existing expense reference prevents deletion.
        Assert.ExpectedError('referenced by an expense');
    end;

    local procedure CreateAutoNumberedCorpCard(var CorpCard: Record "EA Corp Card"; ProviderCode: Code[20])
    begin
        Clear(CorpCard);
        CorpCard.Init();
        CorpCard.Validate("Provider Code", ProviderCode);
        CorpCard.Validate("Masked Card No.", '0001');
        CorpCard.Insert(true);
    end;

    local procedure AssertProviderSamplesRemainIndependent(FirstProviderCode: Code[20]; SecondProviderCode: Code[20])
    var
        CorpCard: Record "EA Corp Card";
        FirstCorpCard: Record "EA Corp Card";
        CorpCardProvider: Record "EA Corp Card Provider";
        FirstProvider: Record "EA Corp Card Provider";
        CorpCardStatement: Record "EA Corp Card Statement";
        FirstCorpCardStatement: Record "EA Corp Card Statement";
        SecondCorpCardStatement: Record "EA Corp Card Statement";
        CorpCardTrans: Record "EA Corp Card Trans";
        ExpenseAgentSetup: Record "Expense Agent Setup";
        CreateCorpCardSetup: Codeunit "EA Create Corp Card Setup";
        OtherProviderLastStatementEntryNo: Integer;
        FirstStatementNo: Code[50];
    begin
        Initialize();
        InitializeDefaultBankAccount();
        CorpCard.DeleteAll();
        CorpCardTestLib.SetProviderCardNoSeries('CORPCARDCSV', 'CSV-AUTO-0001', 'CSV-AUTO-9999');
        CorpCardTestLib.SetProviderCardNoSeries('CORPCARDXML', 'XML-AUTO-0001', 'XML-AUTO-9999');
        ExpenseAgentSetup.Get();
        ExpenseAgentSetup."Corp Card Create Mode" := ExpenseAgentSetup."Corp Card Create Mode"::ManualLink;
        ExpenseAgentSetup."Corp Card Auto Create Draft" := false;
        ExpenseAgentSetup.Modify(true);
        CorpCardProvider.Get('CORPCARDCSV');
        CorpCardProvider.Validate("No. of Identification Digits", CorpCardProvider."No. of Identification Digits"::"5");
        CorpCardProvider.Modify(true);
        CorpCardProvider.Get('CORPCARDXML');
        CorpCardProvider.Validate("No. of Identification Digits", CorpCardProvider."No. of Identification Digits"::"6");
        CorpCardProvider.Modify(true);
        CorpCardProvider.Get(SecondProviderCode);
        OtherProviderLastStatementEntryNo := CorpCardProvider."Last Statement Entry No.";

        CreateCorpCardSetup.ImportSampleStatements(FirstProviderCode, FirstCorpCardStatement, SecondCorpCardStatement);
        AssertSampleStatements(FirstProviderCode, FirstCorpCardStatement, SecondCorpCardStatement);
        FirstStatementNo := FirstCorpCardStatement."Statement No.";
        FirstProvider.Get(FirstProviderCode);
        CorpCardTrans.SetRange("Provider Code", FirstProviderCode);
        CorpCardTrans.FindFirst();
        FirstCorpCard.Get(CorpCardTrans."Card Id");
        CorpCardProvider.Get(SecondProviderCode);
        Assert.AreEqual(
            OtherProviderLastStatementEntryNo, CorpCardProvider."Last Statement Entry No.",
            'Creating one provider sample must not change another provider import state.');
        CorpCardTrans.SetRange("Provider Code", SecondProviderCode);
        Assert.IsTrue(CorpCardTrans.IsEmpty(), 'The other provider must not receive sample transactions.');

        CreateCorpCardSetup.ImportSampleStatements(SecondProviderCode, FirstCorpCardStatement, SecondCorpCardStatement);
        AssertSampleStatements(SecondProviderCode, FirstCorpCardStatement, SecondCorpCardStatement);
        Assert.AreNotEqual(FirstStatementNo, FirstCorpCardStatement."Statement No.", 'Sample statements must identify their own provider.');
        CorpCardProvider.Get(FirstProviderCode);
        Assert.AreEqual(
            FirstProvider."Last Statement Entry No.", CorpCardProvider."Last Statement Entry No.",
            'Creating the second provider sample must preserve the first provider import state.');
        CorpCard.Get(FirstCorpCard."Card Id");
        Assert.AreEqual(FirstCorpCard.SystemId, CorpCard.SystemId, 'The first provider card must not be replaced.');
        Assert.AreEqual(FirstProviderCode, CorpCard."Provider Code", 'The first provider card must not move to the second provider.');
        Assert.AreEqual(FirstCorpCard."Expense User No.", CorpCard."Expense User No.", 'The first provider card must retain its expense user.');
        Assert.AreEqual(FirstCorpCard."Masked Card No.", CorpCard."Masked Card No.", 'The first provider card must retain its suffix.');
        CorpCardTrans.SetRange("Provider Code", FirstProviderCode);
        Assert.AreEqual(60, CorpCardTrans.Count(), 'The second sample must preserve the first provider transactions.');

        Commit();
        asserterror CreateCorpCardSetup.ImportSampleStatements(FirstProviderCode, FirstCorpCardStatement, SecondCorpCardStatement);
        Assert.ExpectedError('has already been imported');
        CorpCardStatement.SetRange("Provider Code", FirstProviderCode);
        Assert.AreEqual(2, CorpCardStatement.Count(), 'Repeating a sample must not create another statement.');
        CorpCardStatement.SetRange("Provider Code", SecondProviderCode);
        Assert.AreEqual(2, CorpCardStatement.Count(), 'Repeating a sample must not change another provider statements.');
    end;

    local procedure AssertSampleStatements(ProviderCode: Code[20]; FirstCorpCardStatement: Record "EA Corp Card Statement"; SecondCorpCardStatement: Record "EA Corp Card Statement")
    var
        CorpCard: Record "EA Corp Card";
        CorpCardProvider: Record "EA Corp Card Provider";
        CorpCardTrans: Record "EA Corp Card Trans";
    begin
        FirstCorpCardStatement.TestField("Provider Code", ProviderCode);
        SecondCorpCardStatement.TestField("Provider Code", ProviderCode);
        FirstCorpCardStatement.TestField(Imported, 30);
        SecondCorpCardStatement.TestField(Imported, 30);
        FirstCorpCardStatement.TestField(Exceptions, 0);
        SecondCorpCardStatement.TestField(Exceptions, 0);
        CorpCardProvider.Get(ProviderCode);
        if CorpCardProvider."Feed Type" = CorpCardProvider."Feed Type"::XML then
            FirstCorpCardStatement.TestField("Source File Name", 'CorpCard-Sample-60.xml')
        else
            FirstCorpCardStatement.TestField("Source File Name", 'CorpCard-Sample-60.csv');
        SecondCorpCardStatement.TestField("Source File Name", FirstCorpCardStatement."Source File Name");
        CorpCardTrans.SetRange("Provider Code", ProviderCode);
        Assert.AreEqual(60, CorpCardTrans.Count(), 'Each provider must import its own 60 sample transactions.');
        CorpCardTrans.FindSet();
        repeat
            CorpCard.Get(CorpCardTrans."Card Id");
            CorpCard.TestField("Provider Code", ProviderCode);
            if CorpCardProvider."Feed Type" = CorpCardProvider."Feed Type"::XML then
                Assert.AreEqual('XML-AUTO-', CopyStr(CorpCard."Card Id", 1, 9), 'XML samples must use their configured card number series.')
            else
                Assert.AreEqual('CSV-AUTO-', CopyStr(CorpCard."Card Id", 1, 9), 'CSV samples must use their configured card number series.');
            Assert.AreEqual(CorpCard.GetIdentificationDigits(), CorpCardTrans."Card Identification Digits", 'Every sample transaction must resolve its own provider card.');
            Assert.AreEqual(CorpCard.GetLastFourDigits(), CorpCardTrans."Card Last 4", 'Sample transactions must preserve the legacy last-four value.');
            Assert.AreEqual(CorpCardProvider.GetIdentificationLength(), StrLen(CorpCard."Masked Card No."), 'Sample cards must contain the configured number of digits without masking symbols.');
        until CorpCardTrans.Next() = 0;
        CorpCardTrans.SetRange("Provider Trans Id", 'TXN00001');
        CorpCardTrans.FindFirst();
        Assert.AreEqual(19.63, CorpCardTrans.Amount, 'Both sample formats must preserve transaction amounts.');
        if CorpCardProvider."Feed Type" = CorpCardProvider."Feed Type"::XML then
            Assert.AreEqual('004827', CorpCardTrans."Card Identification Digits", 'XML samples must use their provider identification length.')
        else
            Assert.AreEqual('04827', CorpCardTrans."Card Identification Digits", 'CSV samples must use their provider identification length.');
    end;

    local procedure InitializeDefaultBankAccount()
    var
        BankAccount: Record "Bank Account";
    begin
        if not BankAccount.Get('CORPCARD') then begin
            BankAccount.Init();
            BankAccount."No." := 'CORPCARD';
            BankAccount.Validate(IBAN, 'GB82WEST12345698765432');
            BankAccount.Insert(true);
        end else begin
            BankAccount.Validate(IBAN, 'GB82WEST12345698765432');
            BankAccount.Modify(true);
        end;
    end;

    local procedure CreateReportCardDisplayFixtures(var CorpCard: Record "EA Corp Card"; var SecondCorpCard: Record "EA Corp Card"; var OtherCorpCard: Record "EA Corp Card"; var ReportNo: Code[20])
    var
        CorpCardProvider: Record "EA Corp Card Provider";
        ExpenseReportLine: Record "Expense Report Line";
        PostedExpenseReportLine: Record "Posted Expense Report Line";
        LineNo: Integer;
    begin
        CorpCard.Get('CORPCARD-0001');
        CorpCardProvider.Get(CorpCard."Provider Code");
        CorpCardProvider."Short Name" := 'VISA';
        CorpCardProvider.Modify();
        SecondCorpCard := CorpCard;
        SecondCorpCard."Card Id" := CopyStr(Format(CreateGuid()), 1, MaxStrLen(SecondCorpCard."Card Id"));
        SecondCorpCard."Provider Code" := 'CORPCARDXML';
        SecondCorpCard."Masked Card No." := '**** 0042';
        SecondCorpCard.Insert();
        CorpCardProvider.Get(SecondCorpCard."Provider Code");
        CorpCardProvider."Short Name" := '';
        CorpCardProvider.Modify();

        ReportNo := CopyStr(Format(CreateGuid()), 1, MaxStrLen(ReportNo));
        for LineNo := 1 to 3 do begin
            ExpenseReportLine.Init();
            ExpenseReportLine."Document No." := ReportNo;
            ExpenseReportLine."Line No." := LineNo * 10000;
            ExpenseReportLine."Corporate Card Id" := CorpCard."Card Id";
            if LineNo = 2 then
                ExpenseReportLine."Corporate Card Id" := SecondCorpCard."Card Id";
            ExpenseReportLine.Insert();
            PostedExpenseReportLine.Init();
            PostedExpenseReportLine."Document No." := ReportNo;
            PostedExpenseReportLine."Line No." := ExpenseReportLine."Line No.";
            PostedExpenseReportLine."Corporate Card Id" := ExpenseReportLine."Corporate Card Id";
            PostedExpenseReportLine.Insert();
        end;

        OtherCorpCard := CorpCard;
        OtherCorpCard."Card Id" := CopyStr(Format(CreateGuid()), 1, MaxStrLen(OtherCorpCard."Card Id"));
        OtherCorpCard.Insert();
        ExpenseReportLine."Document No." := CopyStr(Format(CreateGuid()), 1, MaxStrLen(ExpenseReportLine."Document No."));
        ExpenseReportLine."Corporate Card Id" := OtherCorpCard."Card Id";
        ExpenseReportLine.Insert();
        PostedExpenseReportLine."Document No." := CopyStr(Format(CreateGuid()), 1, MaxStrLen(PostedExpenseReportLine."Document No."));
        PostedExpenseReportLine."Corporate Card Id" := ExpenseReportLine."Corporate Card Id";
        PostedExpenseReportLine.Insert();
    end;

    local procedure Initialize()
    begin
        CorpCardTestLib.SetEvaluationCompany(true);
        CorpCardTestLib.InitializeCorpCardData();
    end;

    local procedure CreateLinkedManualExpense(var Expense: Record Expense)
    var
        CorpCard: Record "EA Corp Card";
        CorpCardTrans: Record "EA Corp Card Trans";
        ExpenseAgentSetup: Record "Expense Agent Setup";
        CorpCardExpenseMatch: Codeunit "EA Corp Card Expense Match";
    begin
        ExpenseAgentSetup.Get();
        ExpenseAgentSetup.Validate("Require Corporate Card", false);
        ExpenseAgentSetup.Modify(true);
        LibraryExpense.SetupNumberSeriesInExpenseMgmt();
        CorpCard.Get('CORPCARD-0001');
        LibraryExpense.CreateExpense(Expense, CorpCard."Expense User No.", 'AIRLINE', '', '', false, '', 20);
        Expense.Validate("Corporate Card Id", CorpCard."Card Id");
        Expense.Modify(true);
        CorpCardTestLib.CreateTransaction(CorpCardTrans, CorpCard);
        CorpCardExpenseMatch.LinkExpense(CorpCardTrans, Expense."No.");
        CorpCardTrans.Modify(true);
        Expense.Get(Expense."No.");
        Expense.TestField(Source, Expense.Source::Manual);
        Expense.TestField("Credit Card Feed No.", CorpCardTrans."Entry No.");
    end;

    local procedure CreateLinkedManualExpenseReportLine(var ExpenseReportLine: Record "Expense Report Line")
    var
        Expense: Record Expense;
        ExpenseReportHeader: Record "Expense Report Header";
        CreateExpenseReport: Codeunit "Create Expense Report";
    begin
        CreateLinkedManualExpense(Expense);
        Expense.PerformManualRelease();
        LibraryExpense.CreateExpenseReport(ExpenseReportHeader, Expense."Expense User No.", '', Expense."VAT Bus. Posting Group");
        ExpenseReportLine := CreateExpenseReport.AddSingleExpenseToExpenseReport(Expense, ExpenseReportHeader);
        ExpenseReportLine.TestField("Expense No.", Expense."No.");
        ExpenseReportLine.TestField("Credit Card Feed No.", Expense."Credit Card Feed No.");
    end;

    local procedure CreateManualCardExpenseReportLine(var Expense: Record Expense; var ExpenseReportLine: Record "Expense Report Line")
    var
        CorpCard: Record "EA Corp Card";
        ExpenseAgentSetup: Record "Expense Agent Setup";
        ExpenseReportHeader: Record "Expense Report Header";
        CreateExpenseReport: Codeunit "Create Expense Report";
    begin
        ExpenseAgentSetup.Get();
        ExpenseAgentSetup.Validate("Require Corporate Card", false);
        ExpenseAgentSetup.Modify(true);
        CorpCard.Get('CORPCARD-0001');
        CorpCardTestLib.InsertExpense(Expense, CorpCard);
        Expense.PerformManualRelease();
        LibraryExpense.CreateExpenseReport(ExpenseReportHeader, Expense."Expense User No.", '', Expense."VAT Bus. Posting Group");
        ExpenseReportLine := CreateExpenseReport.AddSingleExpenseToExpenseReport(Expense, ExpenseReportHeader);
        ExpenseReportLine.TestField("Expense No.", Expense."No.");
        ExpenseReportLine.TestField("Credit Card Feed No.", 0);
        ExpenseReportLine.TestField("Corporate Card Id", CorpCard."Card Id");
    end;

    local procedure CreateCorporateCardDraft(var Expense: Record Expense)
    var
        CorpCard: Record "EA Corp Card";
        CorpCardTrans: Record "EA Corp Card Trans";
        ExpenseWriter: Codeunit "EA Corp Card Expense Writer";
        ExpenseNo: Code[20];
    begin
        Initialize();
        LibraryExpense.SetupNumberSeriesInExpenseMgmt();
        CorpCard.Get('CORPCARD-0001');
        CorpCardTestLib.CreateTransaction(CorpCardTrans, CorpCard);
        ExpenseWriter.CreateDraftFromTrans(CorpCardTrans, ExpenseNo);
        CorpCardTrans.Modify(true);
        Expense.Get(ExpenseNo);
    end;

    local procedure CreateSecondCard(var OtherCard: Record "EA Corp Card"; CorpCard: Record "EA Corp Card")
    begin
        OtherCard := CorpCard;
        OtherCard."Card Id" := CopyStr(Format(CreateGuid()), 1, MaxStrLen(OtherCard."Card Id"));
        OtherCard."Masked Card No." := CorpCard.GetIdentificationDigits();
        OtherCard.Insert(true);
    end;
}
