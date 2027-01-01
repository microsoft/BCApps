codeunit 134887 "ERM G/L Currency Revaluation"
{
    // // [FEATURE] [G/L Currency Revaluation]

    Subtype = Test;
    TestPermissions = Disabled;

    trigger OnRun()
    begin
    end;

    var
        GeneralLedgerSetup: Record "General Ledger Setup";
        Assert: Codeunit Assert;
        LibraryRandom: Codeunit "Library - Random";
        LibraryVariableStorage: Codeunit "Library - Variable Storage";
        LibraryERM: Codeunit "Library - ERM";
        LibrarySales: Codeunit "Library - Sales";
        LibraryPurchase: Codeunit "Library - Purchase";
        LibraryUtility: Codeunit "Library - Utility";
        PostingDateErr: Label 'Please enter posting date.';
        isInitialised: Boolean;
        LinesExistErr: Label 'There are already entries in the G/L journal %1. Please post or delete them before you proceed.', Comment = '%1 - batch name';
        CorrectionInsertedMsg: Label 'currency revaluation lines have been created in the general journal';
        CurrUpdateBalAccErr: Label 'In order to change the currency code, the balance of the account must be zero.';
        JournalErr: label '%1 does not set correctly.';
        AccUsedAsReceivablesErr: Label 'G/L Account %1 is used as a Receivables Account in Customer Posting Group %2 and cannot be used for source currency revaluation.', Comment = '%1 = G/L Account No., %2 = Customer Posting Group Code';
        AccUsedAsPayablesVendorErr: Label 'G/L Account %1 is used as a Payables Account in Vendor Posting Group %2 and cannot be used for source currency revaluation.', Comment = '%1 = G/L Account No., %2 = Vendor Posting Group Code';
        SourceCurrRevalNotAllowedCustErr: Label 'G/L Account %1 has Source Currency Revaluation enabled or has a Source Currency Code and cannot be used as a Receivables Account.', Comment = '%1 = G/L Account No.';
        SourceCurrRevalNotAllowedVendErr: Label 'G/L Account %1 has Source Currency Revaluation enabled or has a Source Currency Code and cannot be used as a Payables Account.', Comment = '%1 = G/L Account No.';
        SourceCurrRevalConflictErr: Label 'G/L Account %1 is configured for Source Currency Revaluation and is also used as a Receivables/Payables Account. Please correct the setup before running the adjustment.', Comment = '%1 = G/L Account No.';

    local procedure Initialize()
    var
        GenJournalLine: Record "Gen. Journal Line";
        LibraryERMCountryData: Codeunit "Library - ERM Country Data";
    begin
        LibraryVariableStorage.Clear();
        GenJournalLine.DeleteAll();

        if isInitialised then
            exit;

        GeneralLedgerSetup.Get();
        LibraryERMCountryData.UpdateJournalTemplMandatory(false);

        isInitialised := true;
    end;

    [Test]
    [HandlerFunctions('MessageHandler,AdjExchRatesReqPageHandler,GenJnlBatchModalPageHandler')]
    [Scope('OnPrem')]
    procedure AdjustExchRatesLossCorrectionInserted()
    var
        GLAccount: Record "G/L Account";
        CurrencyExchangeRate: Record "Currency Exchange Rate";
        GenJournalBatch: Record "Gen. Journal Batch";
    begin
        Initialize();

        // Setup.
        CreateAccountWithSameSourceCurrencySetup(GLAccount);
        AddDifferentExchangeRate(CurrencyExchangeRate, GLAccount, 1);
        CreateFCYBalance(GLAccount);
        GetCorrectionBatch(GenJournalBatch);

        // Exercise.
        Commit();
        LibraryVariableStorage.Enqueue(CurrencyExchangeRate."Starting Date");
        LibraryVariableStorage.Enqueue(GenJournalBatch."Journal Template Name");
        RunRevaluation(GLAccount, true);

        // Verify.
        VerifyCorrectionlLinesData(GLAccount, GenJournalBatch, CurrencyExchangeRate);
    end;

    [Test]
    [HandlerFunctions('MessageHandler,AdjExchRatesReqPageHandler,GenJnlBatchModalPageHandler,GeneralJournalPageHandler')]
    [Scope('OnPrem')]
    procedure AdjustExchRatesOpenGeneralJournalPage()
    var
        GLAccount: Record "G/L Account";
        CurrencyExchangeRate: Record "Currency Exchange Rate";
        GenJournalBatch: Record "Gen. Journal Batch";
    begin
        Initialize();

        // Setup.
        CreateAccountWithSameSourceCurrencySetup(GLAccount);
        AddDifferentExchangeRate(CurrencyExchangeRate, GLAccount, 1);
        CreateFCYBalance(GLAccount);
        GetCorrectionBatch(GenJournalBatch);

        // Exercise.
        Commit();
        LibraryVariableStorage.Enqueue(CurrencyExchangeRate."Starting Date");
        LibraryVariableStorage.Enqueue(GenJournalBatch."Journal Template Name");
        RunRevaluation(GLAccount, false);

        // Verify.
        VerifyCorrectionlLinesData(GLAccount, GenJournalBatch, CurrencyExchangeRate);
    end;


    [Test]
    [HandlerFunctions('MessageHandler,AdjExchRatesReqPageHandler,GenJnlBatchModalPageHandler')]
    [Scope('OnPrem')]
    procedure AdjustExchRatesUnrealizedLossCorrectionInserted()
    var
        GLAccount: Record "G/L Account";
        CurrencyExchangeRate: Record "Currency Exchange Rate";
        GenJournalBatch: Record "Gen. Journal Batch";
    begin
        Initialize();

        // Setup.
        CreateAccountWithSameSourceCurrencySetup(GLAccount);
        GLAccount."Unrealized Revaluation" := true;
        GLAccount.Modify();
        AddDifferentExchangeRate(CurrencyExchangeRate, GLAccount, 1);
        CreateFCYBalance(GLAccount);
        GetCorrectionBatch(GenJournalBatch);

        // Exercise.
        Commit();
        LibraryVariableStorage.Enqueue(CurrencyExchangeRate."Starting Date");
        LibraryVariableStorage.Enqueue(GenJournalBatch."Journal Template Name");
        RunRevaluation(GLAccount, true);

        // Verify.
        VerifyCorrectionlLinesData(GLAccount, GenJournalBatch, CurrencyExchangeRate);
    end;

    [Test]
    [HandlerFunctions('MessageHandler,AdjExchRatesReqPageHandler,GenJnlBatchModalPageHandler')]
    [Scope('OnPrem')]
    procedure AdjustExchRatesGainCorrectionInserted()
    var
        GLAccount: Record "G/L Account";
        CurrencyExchangeRate: Record "Currency Exchange Rate";
        GenJournalBatch: Record "Gen. Journal Batch";
    begin
        Initialize();

        // Setup.
        CreateAccountWithSameSourceCurrencySetup(GLAccount);
        AddDifferentExchangeRate(CurrencyExchangeRate, GLAccount, -1);
        CreateFCYBalance(GLAccount);
        GetCorrectionBatch(GenJournalBatch);

        // Exercise.
        Commit();
        LibraryVariableStorage.Enqueue(CurrencyExchangeRate."Starting Date");
        LibraryVariableStorage.Enqueue(GenJournalBatch."Journal Template Name");
        RunRevaluation(GLAccount, true);

        // Verify.
        VerifyCorrectionlLinesData(GLAccount, GenJournalBatch, CurrencyExchangeRate);
    end;

    [Test]
    [HandlerFunctions('MessageHandler,AdjExchRatesReqPageHandler,GenJnlBatchModalPageHandler')]
    [Scope('OnPrem')]
    procedure AdjustExchRatesUnrealizedGainCorrectionInserted()
    var
        GLAccount: Record "G/L Account";
        CurrencyExchangeRate: Record "Currency Exchange Rate";
        GenJournalBatch: Record "Gen. Journal Batch";
    begin
        Initialize();

        // Setup.
        CreateAccountWithSameSourceCurrencySetup(GLAccount);
        GLAccount."Unrealized Revaluation" := true;
        GLAccount.Modify();
        AddDifferentExchangeRate(CurrencyExchangeRate, GLAccount, -1);
        CreateFCYBalance(GLAccount);
        GetCorrectionBatch(GenJournalBatch);

        // Exercise.
        Commit();
        LibraryVariableStorage.Enqueue(CurrencyExchangeRate."Starting Date");
        LibraryVariableStorage.Enqueue(GenJournalBatch."Journal Template Name");
        RunRevaluation(GLAccount, true);

        // Verify.
        VerifyCorrectionlLinesData(GLAccount, GenJournalBatch, CurrencyExchangeRate);
    end;

    [Test]
    [HandlerFunctions('MessageHandler,AdjExchRatesReqPageHandler,GenJnlBatchModalPageHandler')]
    [Scope('OnPrem')]
    procedure AdjustExchRatesTwice()
    var
        GLAccount: Record "G/L Account";
        CurrencyExchangeRate: Record "Currency Exchange Rate";
        GenJournalBatch: Record "Gen. Journal Batch";
        GenJournalLine: Record "Gen. Journal Line";
    begin
        Initialize();

        // Setup.
        CreateAccountWithSameSourceCurrencySetup(GLAccount);
        AddDifferentExchangeRate(CurrencyExchangeRate, GLAccount, 1);
        CreateFCYBalance(GLAccount);
        GetCorrectionBatch(GenJournalBatch);
        Commit();
        LibraryVariableStorage.Enqueue(CurrencyExchangeRate."Starting Date");
        LibraryVariableStorage.Enqueue(GenJournalBatch."Journal Template Name");
        RunRevaluation(GLAccount, true);
        VerifyCorrectionlLinesData(GLAccount, GenJournalBatch, CurrencyExchangeRate);

        GenJournalLine.SetRange("Journal Template Name", GenJournalBatch."Journal Template Name");
        GenJournalLine.SetRange("Journal Batch Name", GenJournalBatch.Name);
        GenJournalLine.FindFirst();
        LibraryERM.PostGeneralJnlLine(GenJournalLine);

        // Exercise.
        LibraryVariableStorage.Enqueue(CurrencyExchangeRate."Starting Date");
        LibraryVariableStorage.Enqueue(GenJournalBatch."Journal Template Name");
        RunRevaluation(GLAccount, true);

        // Verify.
        VerifyCorrectionLineCount(GenJournalLine, GenJournalBatch, GLAccount, 0);
    end;

    [Test]
    [HandlerFunctions('AdjExchRatesReqPageHandler,GenJnlBatchModalPageHandler')]
    [Scope('OnPrem')]
    procedure AdjustExchRatesNoKeyDate()
    var
        GenJournalBatch: Record "Gen. Journal Batch";
        GLAccount: Record "G/L Account";
        CurrencyExchangeRate: Record "Currency Exchange Rate";
    begin
        Initialize();

        // Setup.
        CreateAccountWithSameSourceCurrencySetup(GLAccount);
        AddDifferentExchangeRate(CurrencyExchangeRate, GLAccount, 1);
        CreateFCYBalance(GLAccount);
        GetCorrectionBatch(GenJournalBatch);

        // Exercise.
        Commit();
        LibraryVariableStorage.Enqueue(0D);
        LibraryVariableStorage.Enqueue(GenJournalBatch."Journal Template Name");
        asserterror REPORT.Run(REPORT::"G/L Currency Revaluation", true, false, GLAccount);

        // Verify.
        Assert.ExpectedError(PostingDateErr);
    end;

    [Test]
    [HandlerFunctions('AdjExchRatesReqPageHandler,GenJnlBatchModalPageHandler')]
    [Scope('OnPrem')]
    procedure AdjustExchRatesJnlLinesAlreadyExist()
    var
        GLAccount: Record "G/L Account";
        CurrencyExchangeRate: Record "Currency Exchange Rate";
        GenJournalBatch: Record "Gen. Journal Batch";
        GenJournalLine: Record "Gen. Journal Line";
    begin
        Initialize();

        // Setup.
        CreateAccountWithSameSourceCurrencySetup(GLAccount);
        AddDifferentExchangeRate(CurrencyExchangeRate, GLAccount, 1);
        CreateFCYBalance(GLAccount);
        GetCorrectionBatch(GenJournalBatch);
        LibraryERM.CreateGeneralJnlLine(GenJournalLine, GenJournalBatch."Journal Template Name", GenJournalBatch.Name,
          GenJournalLine."Document Type"::" ", GenJournalLine."Account Type"::"G/L Account", GLAccount."No.", 0);

        // Exercise.
        Commit();
        LibraryVariableStorage.Enqueue(CurrencyExchangeRate."Starting Date");
        LibraryVariableStorage.Enqueue(GenJournalBatch."Journal Template Name");
        asserterror REPORT.Run(REPORT::"G/L Currency Revaluation", true, false, GLAccount);

        // Verify.
        Assert.ExpectedError(StrSubstNo(LinesExistErr, GenJournalBatch.Name));
    end;

    [Test]
    [Scope('OnPrem')]
    procedure UpdateCurrencyOnGLAccountWithSameCurrencySetup()
    var
        GLAccount: Record "G/L Account";
        Currency: Record Currency;
    begin
        Initialize();

        // Setup.
        CreateAccountWithSameSourceCurrencySetup(GLAccount);
        GLAccount.Validate("Account Type", GLAccount."Account Type"::Posting);
        GLAccount.Validate("Income/Balance", GLAccount."Income/Balance"::"Balance Sheet");
        GLAccount.Modify(true);
        LibraryERM.CreateCurrency(Currency);

        // Exercise.
        GLAccount.Validate("Source Currency Code", Currency.Code);

        // Verify: no error
    end;

    [Test]
    [Scope('OnPrem')]
    procedure UpdateCurrencyOnGLAccountWithMultipleCurrencySetup()
    var
        GLAccount: Record "G/L Account";
        Currency: Record Currency;
    begin
        Initialize();

        // Setup.
        CreateAccountWithMultipleSourceCurrenciesSetup(GLAccount);
        GLAccount.Validate("Account Type", GLAccount."Account Type"::Posting);
        GLAccount.Validate("Income/Balance", GLAccount."Income/Balance"::"Balance Sheet");
        GLAccount.Modify(true);
        LibraryERM.CreateCurrency(Currency);

        // Exercise.
        asserterror GLAccount.Validate("Source Currency Code", Currency.Code);

        // Verify: error - cannot enter Source Currency Code for multiple currencies posting
    end;

    [Test]
    [Scope('OnPrem')]
    procedure UpdateCurrencyOnNonBalanceGLAccount()
    var
        GLAccount: Record "G/L Account";
        Currency: Record Currency;
    begin
        Initialize();

        // Setup.
        LibraryERM.CreateGLAccount(GLAccount);
        GLAccount.Validate("Account Type", GLAccount."Account Type"::Posting);
        GLAccount.Validate("Income/Balance", GLAccount."Income/Balance"::"Balance Sheet");
        GLAccount.Validate("Source Currency Posting", GLAccount."Source Currency Posting"::"Same Currency");
        GLAccount.Modify(true);
        LibraryERM.CreateCurrency(Currency);

        // Exercise.
        GLAccount.Validate("Source Currency Code", Currency.Code);

        // Verify - no error
    end;

    [Test]
    [Scope('OnPrem')]
    procedure UpdateCurrencyOnGLAccountWithBalance()
    var
        BalGLAccount: Record "G/L Account";
        GLAccount: Record "G/L Account";
        Currency: Record Currency;
        GenJournalLine: Record "Gen. Journal Line";
    begin
        Initialize();

        // Setup.
        LibraryERM.FindDirectPostingGLAccount(BalGLAccount);
        CreateAccountWithSameSourceCurrencySetup(GLAccount);
        GLAccount.Validate("Account Type", GLAccount."Account Type"::Posting);
        GLAccount.Validate("Income/Balance", GLAccount."Income/Balance"::"Balance Sheet");
        GLAccount.Modify(true);
        PostFCYJournal(GLAccount, WorkDate(), GenJournalLine."Bal. Account Type"::"G/L Account", BalGLAccount."No.");

        // Exercise.
        LibraryERM.CreateCurrency(Currency);
        asserterror GLAccount.Validate("Source Currency Code", Currency.Code);

        // Verify.
        Assert.ExpectedError(CurrUpdateBalAccErr);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure CheckSourceCurrencyOnGainsLossesCustomerEntries()
    var
        GLAccount: Record "G/L Account";
        GLEntry: Record "G/L Entry";
        BalGLAccount: Record "G/L Account";
        Customer: Record Customer;
        CustomerPostingGroup: Record "Customer Posting Group";
        CurrencyExchangeRate: Record "Currency Exchange Rate";
        GenJournalLine: Record "Gen. Journal Line";
        DocumentNo: Code[20];
        Amount: Decimal;
    begin
        Initialize();

        // Setup.
        LibraryERM.CreateGLAccount(BalGLAccount);
        BalGLAccount."Direct Posting" := true;
        BalGLAccount.Modify();

        CreateAccountWithSameSourceCurrencySetup(GLAccount);
        GLAccount.Validate("Account Type", GLAccount."Account Type"::Posting);
        GLAccount.Validate("Income/Balance", GLAccount."Income/Balance"::"Balance Sheet");
        GLAccount.Modify(true);

        AddDifferentExchangeRate(CurrencyExchangeRate, GLAccount, 1);

        LibrarySales.CreateCustomer(Customer);
        Customer.Validate("Currency Code", GLAccount."Source Currency Code");
        LibrarySales.CreateCustomerPostingGroup(CustomerPostingGroup);
        CustomerPostingGroup.Validate("Receivables Account", BalGLAccount."No.");
        CustomerPostingGroup.Modify();
        Customer.Validate("Customer Posting Group", CustomerPostingGroup.Code);
        Customer.Modify();

        Amount := LibraryRandom.RandDec(100, 2);
        CreateCustomerJournal(
            GenJournalLine, Customer, "Gen. Journal Document Type"::Invoice, WorkDate(),
            GenJournalLine."Bal. Account Type"::"G/L Account", BalGLAccount."No.", Amount);
        DocumentNo := GenJournalLine."Document No.";
        LibraryERM.PostGeneralJnlLine(GenJournalLine);

        // Verify payables posting amount in Source Currency
        GLEntry.SetRange("Posting Date", GenJournalLine."Posting Date");
        GLEntry.SetRange("Document No.", GenJournalLine."Document No.");
        GLEntry.FindLast();
        GLEntry.TestField("Source Currency Code", Customer."Currency Code");
        // GLEntry.TestField("Source Currency Amount", GenJournalLine.Amount);

        // Post payment with another exchange rate
        CreateCustomerJournal(
            GenJournalLine, Customer, "Gen. Journal Document Type"::Payment, WorkDate() + 30,
            GenJournalLine."Bal. Account Type"::"G/L Account", BalGLAccount."No.", -Amount);
        GenJournalLine."Applies-to Doc. Type" := GenJournalLine."Applies-to Doc. Type"::Invoice;
        GenJournalLine."Applies-to Doc. No." := DocumentNo;
        GenJournalLine.Modify();
        LibraryERM.PostGeneralJnlLine(GenJournalLine);

        // Verify gain/losses
        GLEntry.SetRange("Posting Date", GenJournalLine."Posting Date");
        GLEntry.SetRange("Document No.", GenJournalLine."Document No.");
        GLEntry.FindLast();
        GLEntry.TestField("Source Currency Amount", 0);
        GLEntry.TestField("Source Currency Code", Customer."Currency Code");
    end;

    [Test]
    [Scope('OnPrem')]
    procedure CheckSourceCurrencyOnGainsLossesVendorEntries()
    var
        GLAccount: Record "G/L Account";
        GLEntry: Record "G/L Entry";
        BalGLAccount: Record "G/L Account";
        Vendor: Record Vendor;
        VendorPostingGroup: Record "Vendor Posting Group";
        CurrencyExchangeRate: Record "Currency Exchange Rate";
        GenJournalLine: Record "Gen. Journal Line";
        DocumentNo: Code[20];
        Amount: Decimal;
    begin
        Initialize();

        // Setup.
        LibraryERM.CreateGLAccount(BalGLAccount);
        BalGLAccount."Direct Posting" := true;
        BalGLAccount.Modify();

        CreateAccountWithSameSourceCurrencySetup(GLAccount);
        GLAccount.Validate("Account Type", GLAccount."Account Type"::Posting);
        GLAccount.Validate("Income/Balance", GLAccount."Income/Balance"::"Balance Sheet");
        GLAccount.Modify(true);

        AddDifferentExchangeRate(CurrencyExchangeRate, GLAccount, 1);

        LibraryPurchase.CreateVendor(Vendor);
        Vendor.Validate("Currency Code", GLAccount."Source Currency Code");
        LibraryPurchase.CreateVendorPostingGroup(VendorPostingGroup);
        VendorPostingGroup.Validate("Payables Account", BalGLAccount."No.");
        VendorPostingGroup.Modify();
        Vendor.Validate("Vendor Posting Group", VendorPostingGroup.Code);
        Vendor.Modify();

        Amount := LibraryRandom.RandDec(100, 2);
        CreateVendorJournal(
            GenJournalLine, Vendor, "Gen. Journal Document Type"::Invoice, WorkDate(),
            GenJournalLine."Bal. Account Type"::"G/L Account", BalGLAccount."No.", -Amount);
        DocumentNo := GenJournalLine."Document No.";
        LibraryERM.PostGeneralJnlLine(GenJournalLine);

        // Verify payables posting amount in Source Currency
        GLEntry.SetRange("Posting Date", GenJournalLine."Posting Date");
        GLEntry.SetRange("Document No.", GenJournalLine."Document No.");
        GLEntry.FindLast();
        GLEntry.TestField("Source Currency Code", Vendor."Currency Code");
        // GLEntry.TestField("Source Currency Amount", GenJournalLine.Amount);

        // Post payment with another exchange rate
        CreateVendorJournal(
            GenJournalLine, Vendor, "Gen. Journal Document Type"::Payment, WorkDate() + 30,
            GenJournalLine."Bal. Account Type"::"G/L Account", BalGLAccount."No.", Amount);
        GenJournalLine."Applies-to Doc. Type" := GenJournalLine."Applies-to Doc. Type"::Invoice;
        GenJournalLine."Applies-to Doc. No." := DocumentNo;
        GenJournalLine.Modify();
        LibraryERM.PostGeneralJnlLine(GenJournalLine);

        // Verify gain/losses
        GLEntry.SetRange("Posting Date", GenJournalLine."Posting Date");
        GLEntry.SetRange("Document No.", GenJournalLine."Document No.");
        GLEntry.FindLast();
        GLEntry.TestField("Source Currency Amount", 0);
        GLEntry.TestField("Source Currency Code", Vendor."Currency Code");
    end;

    [Test]
    [Scope('OnPrem')]
    procedure CheckPostingLCYAmountOnGLAccountWithSameCurrencySetup()
    var
        GLAccount: Record "G/L Account";
        BalGLAccount: Record "G/L Account";
        GenJournalLine: Record "Gen. Journal Line";
    begin
        Initialize();

        // Setup.
        LibraryERM.CreateGLAccount(BalGLAccount);
        BalGLAccount."Direct Posting" := true;
        BalGLAccount.Modify();

        CreateAccountWithSameSourceCurrencySetup(GLAccount);
        GLAccount.Validate("Account Type", GLAccount."Account Type"::Posting);
        GLAccount.Validate("Income/Balance", GLAccount."Income/Balance"::"Balance Sheet");
        GLAccount.Modify(true);

        CreateFCYJournal(
            GenJournalLine, GLAccount."No.", WorkDate(), GenJournalLine."Bal. Account Type"::"G/L Account", BalGLAccount."No.", '');

        // Exercise.
        asserterror LibraryERM.PostGeneralJnlLine(GenJournalLine);
    end;

    [Test]
    [HandlerFunctions('SelectJournalTemplateReqPageHandler')]
    procedure SelectJournalTemplateOnGLCurrencyRevaluation()
    var
        GLAccount: Record "G/L Account";
        GenJournalTemplate1: Record "Gen. Journal Template";
        GenJournalTemplate2: Record "Gen. Journal Template";
        GenJournalBatch1: Record "Gen. Journal Batch";
        GenJournalBatch2: Record "Gen. Journal Batch";
    begin
        // [SCENARIO 612272] User can select a specific journal template for G/L Currency Revaluation.
        Initialize();

        // [GIVEN] Two General Journal Templates with batches: "AA" and "ZZ"
        CreateGeneralJournalTemplateWithBatch(GenJournalTemplate1, GenJournalBatch1, 'AA');
        CreateGeneralJournalTemplateWithBatch(GenJournalTemplate2, GenJournalBatch2, 'ZZ');

        // [GIVEN] Create G/L Account with source currency setup and FCY balance
        CreateAccountWithSameSourceCurrencySetup(GLAccount);

        // [WHEN] Run G/L Currency Revaluation selecting template "ZZ" (not the first alphabetically)
        Commit();
        LibraryVariableStorage.Enqueue(GenJournalTemplate2.Name);
        LibraryVariableStorage.Enqueue(GenJournalBatch2.Name);
        RunRevaluation(GLAccount, true);

        // [THEN] Verify selection of Journal Template Name and Journal Batch Name.
    end;

    [Test]
    [Scope('OnPrem')]
    procedure SourceCurrRevalErrorWhenAccUsedAsReceivables()
    var
        GLAccount: Record "G/L Account";
        CustomerPostingGroup: Record "Customer Posting Group";
    begin
        // [FEATURE] [AI test 0.4]
        // [SCENARIO 624635] Enabling Source Currency Revaluation on G/L Account used as Receivables Account errors
        Initialize();

        // [GIVEN] G/L Account "A" used as Receivables Account in Customer Posting Group "CPG"
        LibraryERM.CreateGLAccount(GLAccount);
        GLAccount.Validate("Income/Balance", GLAccount."Income/Balance"::"Balance Sheet");
        GLAccount.Modify(true);
        LibrarySales.CreateCustomerPostingGroup(CustomerPostingGroup);
        CustomerPostingGroup.Validate("Receivables Account", GLAccount."No.");
        CustomerPostingGroup.Modify(true);

        // [WHEN] Enable Source Currency Revaluation on G/L Account "A"
        asserterror GLAccount.Validate("Source Currency Revaluation", true);

        // [THEN] Error that G/L Account "A" is used as Receivables Account in "CPG"
        Assert.ExpectedError(StrSubstNo(AccUsedAsReceivablesErr, GLAccount."No.", CustomerPostingGroup.Code));
    end;

    [Test]
    [Scope('OnPrem')]
    procedure SourceCurrRevalErrorWhenAccUsedAsPayables()
    var
        GLAccount: Record "G/L Account";
        VendorPostingGroup: Record "Vendor Posting Group";
    begin
        // [FEATURE] [AI test 0.4]
        // [SCENARIO 624635] Enabling Source Currency Revaluation on G/L Account used as Payables Account errors
        Initialize();

        // [GIVEN] G/L Account "A" used as Payables Account in Vendor Posting Group "VPG"
        LibraryERM.CreateGLAccount(GLAccount);
        GLAccount.Validate("Income/Balance", GLAccount."Income/Balance"::"Balance Sheet");
        GLAccount.Modify(true);
        LibraryPurchase.CreateVendorPostingGroup(VendorPostingGroup);
        VendorPostingGroup.Validate("Payables Account", GLAccount."No.");
        VendorPostingGroup.Modify(true);

        // [WHEN] Enable Source Currency Revaluation on G/L Account "A"
        asserterror GLAccount.Validate("Source Currency Revaluation", true);

        // [THEN] Error that G/L Account "A" is used as Payables Account in "VPG"
        Assert.ExpectedError(StrSubstNo(AccUsedAsPayablesVendorErr, GLAccount."No.", VendorPostingGroup.Code));
    end;

    [Test]
    [Scope('OnPrem')]
    procedure CustPostingGroupErrorWhenRecvAccHasSourceCurrReval()
    var
        GLAccount: Record "G/L Account";
        CustomerPostingGroup: Record "Customer Posting Group";
    begin
        // [FEATURE] [AI test 0.4]
        // [SCENARIO 624635] Setting Receivables Account to G/L Account with Source Currency Revaluation errors
        Initialize();

        // [GIVEN] G/L Account "A" with Source Currency Revaluation enabled
        LibraryERM.CreateGLAccount(GLAccount);
        GLAccount.Validate("Income/Balance", GLAccount."Income/Balance"::"Balance Sheet");
        GLAccount.Validate("Source Currency Revaluation", true);
        GLAccount.Modify(true);

        // [GIVEN] Customer Posting Group "CPG"
        LibrarySales.CreateCustomerPostingGroup(CustomerPostingGroup);

        // [WHEN] Set Receivables Account of "CPG" to G/L Account "A"
        asserterror CustomerPostingGroup.Validate("Receivables Account", GLAccount."No.");

        // [THEN] Error that G/L Account "A" has Source Currency Revaluation
        Assert.ExpectedError(StrSubstNo(SourceCurrRevalNotAllowedCustErr, GLAccount."No."));
    end;

    [Test]
    [Scope('OnPrem')]
    procedure VendPostingGroupErrorWhenPayablesAccHasSourceCurrReval()
    var
        GLAccount: Record "G/L Account";
        VendorPostingGroup: Record "Vendor Posting Group";
    begin
        // [FEATURE] [AI test 0.4]
        // [SCENARIO 624635] Setting Payables Account to G/L Account with Source Currency Revaluation errors
        Initialize();

        // [GIVEN] G/L Account "A" with Source Currency Revaluation enabled
        LibraryERM.CreateGLAccount(GLAccount);
        GLAccount.Validate("Income/Balance", GLAccount."Income/Balance"::"Balance Sheet");
        GLAccount.Validate("Source Currency Revaluation", true);
        GLAccount.Modify(true);

        // [GIVEN] Vendor Posting Group "VPG"
        LibraryPurchase.CreateVendorPostingGroup(VendorPostingGroup);

        // [WHEN] Set Payables Account of "VPG" to G/L Account "A"
        asserterror VendorPostingGroup.Validate("Payables Account", GLAccount."No.");

        // [THEN] Error that G/L Account "A" has Source Currency Revaluation
        Assert.ExpectedError(StrSubstNo(SourceCurrRevalNotAllowedVendErr, GLAccount."No."));
    end;

    [Test]
    [Scope('OnPrem')]
    procedure ExchRateAdjmtErrorWhenRecvAccHasSourceCurrReval()
    var
        GLAccount: Record "G/L Account";
        BalGLAccount: Record "G/L Account";
        Customer: Record Customer;
        CustomerPostingGroup: Record "Customer Posting Group";
        Currency: Record Currency;
        GenJournalLine: Record "Gen. Journal Line";
    begin
        // [FEATURE] [AI test 0.4]
        // [SCENARIO 624635] Exchange Rate Adjustment errors when Receivables Account has Source Currency Revaluation
        Initialize();

        // [GIVEN] Currency "C" with exchange rate on WorkDate
        LibraryERM.CreateCurrency(Currency);
        Currency.Validate("Realized Gains Acc.", LibraryERM.CreateGLAccountNo());
        Currency.Validate("Realized Losses Acc.", LibraryERM.CreateGLAccountNo());
        Currency.Validate("Unrealized Gains Acc.", LibraryERM.CreateGLAccountNo());
        Currency.Validate("Unrealized Losses Acc.", LibraryERM.CreateGLAccountNo());
        Currency.Modify(true);
        LibraryERM.CreateExchangeRate(Currency.Code, WorkDate(), 100, 100);

        // [GIVEN] G/L Account "A" set as Receivables Account in Customer Posting Group "CPG"
        LibraryERM.CreateGLAccount(GLAccount);
        LibrarySales.CreateCustomerPostingGroup(CustomerPostingGroup);
        CustomerPostingGroup.Validate("Receivables Account", GLAccount."No.");
        CustomerPostingGroup.Modify(true);

        // [GIVEN] Source Currency Revaluation is enabled on "A" bypassing validation (legacy data)
        GLAccount."Source Currency Revaluation" := true;
        GLAccount.Modify();

        // [GIVEN] Customer "C" with posting group "CPG" and currency "C"
        LibrarySales.CreateCustomer(Customer);
        Customer.Validate("Customer Posting Group", CustomerPostingGroup.Code);
        Customer.Validate("Currency Code", Currency.Code);
        Customer.Modify(true);

        // [GIVEN] Posted invoice for Customer "C" on WorkDate
        LibraryERM.CreateGLAccount(BalGLAccount);
        BalGLAccount."Direct Posting" := true;
        BalGLAccount.Modify();
        CreateCustomerJournal(
            GenJournalLine, Customer, "Gen. Journal Document Type"::Invoice, WorkDate(),
            GenJournalLine."Bal. Account Type"::"G/L Account", BalGLAccount."No.", LibraryRandom.RandDec(100, 2));
        LibraryERM.PostGeneralJnlLine(GenJournalLine);

        // [GIVEN] Different exchange rate on WorkDate + 10
        LibraryERM.CreateExchangeRate(Currency.Code, WorkDate() + 10, 110, 110);

        // [WHEN] Run Exchange Rate Adjustment for currency "C"
        asserterror LibraryERM.RunExchRateAdjustmentSimple(Currency.Code, WorkDate() + 10, WorkDate() + 10);

        // [THEN] Error that G/L Account "A" is configured for Source Currency Revaluation
        Assert.ExpectedError(StrSubstNo(SourceCurrRevalConflictErr, GLAccount."No."));
    end;

    [Test]
    procedure SourceCurrenciesFactBoxBalanceAtDateWithUnionDateFilter()
    var
        GLAccount: Record "G/L Account";
        OtherGLAccount: Record "G/L Account";
        ChartOfAccounts: TestPage "Chart of Accounts";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 663235] Source Currencies FactBox on Chart of Accounts shows the balance through the last date of a Date Filter with several ranges
        Initialize();

        // [GIVEN] G/L Account "A" with source currency "C" and entries in "C" of 100 on D1, 30 on D2, 7 on D3 and 1000 on D4
        CreateAccountWithSourceCurrencyEntries(GLAccount);

        // [GIVEN] G/L Account "B" with another source currency and the same entries
        CreateAccountWithSourceCurrencyEntries(OtherGLAccount);

        // [WHEN] Open Chart of Accounts with Date Filter "D1|D3", select "B" and then "A"
        ChartOfAccounts.OpenView();
        ChartOfAccounts.Filter.SetFilter("Date Filter", StrSubstNo('%1|%2', WorkDate(), WorkDate() + 20));
        ChartOfAccounts.GoToRecord(OtherGLAccount);
        ChartOfAccounts.GoToRecord(GLAccount);

        // [THEN] Source Currencies FactBox shows only currency "C" of "A", with "Source Curr. Balance at Date" = 137 and "Balance at Date" = LCY balance through D3, including the entry on D2 between the filtered dates
        VerifySourceCurrenciesFactBoxBalances(ChartOfAccounts, GLAccount, WorkDate() + 20, 137);
    end;

    [Test]
    procedure SourceCurrenciesFactBoxBalanceAtDateWithDateRangeFilter()
    var
        GLAccount: Record "G/L Account";
        ChartOfAccounts: TestPage "Chart of Accounts";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 663235] Source Currencies FactBox on Chart of Accounts shows the balance through the end of a single-range Date Filter
        Initialize();

        // [GIVEN] G/L Account "A" with source currency "C" and entries in "C" of 100 on D1, 30 on D2, 7 on D3 and 1000 on D4
        CreateAccountWithSourceCurrencyEntries(GLAccount);

        // [WHEN] Open Chart of Accounts on "A" with Date Filter "D2..D3"
        ChartOfAccounts.OpenView();
        ChartOfAccounts.Filter.SetFilter("Date Filter", StrSubstNo('%1..%2', WorkDate() + 10, WorkDate() + 20));
        ChartOfAccounts.GoToRecord(GLAccount);

        // [THEN] Source Currencies FactBox shows "Source Curr. Balance at Date" = 137 and "Balance at Date" = LCY balance through D3
        VerifySourceCurrenciesFactBoxBalances(ChartOfAccounts, GLAccount, WorkDate() + 20, 137);
    end;

    [Test]
    procedure SourceCurrenciesFactBoxBalanceAtDateWithUnionDateFilterEndingOnClosingDate()
    var
        GLAccount: Record "G/L Account";
        ChartOfAccounts: TestPage "Chart of Accounts";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 663235] Source Currencies FactBox on Chart of Accounts includes the closing date entry when a Date Filter with several ranges ends on a closing date
        Initialize();

        // [GIVEN] G/L Account "A" with source currency "C" and entries in "C" of 100 on D1, 30 on D2, 7 on D3, 5 on closing date CD3 and 1000 on D4
        CreateAccountWithSourceCurrencyEntries(GLAccount);
        MockSourceCurrencyGLEntry(GLAccount, ClosingDate(WorkDate() + 20), 50, 5);

        // [WHEN] Open Chart of Accounts on "A" with Date Filter "D1|CD3"
        ChartOfAccounts.OpenView();
        ChartOfAccounts.Filter.SetFilter("Date Filter", StrSubstNo('%1|%2', WorkDate(), ClosingDate(WorkDate() + 20)));
        ChartOfAccounts.GoToRecord(GLAccount);

        // [THEN] Source Currencies FactBox shows "Source Curr. Balance at Date" = 142 and "Balance at Date" = LCY balance through CD3, including the closing date entry
        VerifySourceCurrenciesFactBoxBalances(ChartOfAccounts, GLAccount, ClosingDate(WorkDate() + 20), 142);
    end;

    [Test]
    procedure SourceCurrenciesFactBoxBalanceAtDateWithClosingDateFilter()
    var
        GLAccount: Record "G/L Account";
        ChartOfAccounts: TestPage "Chart of Accounts";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 663235] Source Currencies FactBox on Chart of Accounts shows the balance through a closing date used as the Date Filter
        Initialize();

        // [GIVEN] G/L Account "A" with source currency "C" and entries in "C" of 100 on D1, 30 on D2, 7 on D3, 5 on closing date CD3 and 1000 on D4
        CreateAccountWithSourceCurrencyEntries(GLAccount);
        MockSourceCurrencyGLEntry(GLAccount, ClosingDate(WorkDate() + 20), 50, 5);

        // [WHEN] Open Chart of Accounts on "A" with Date Filter "CD3"
        ChartOfAccounts.OpenView();
        ChartOfAccounts.Filter.SetFilter("Date Filter", Format(ClosingDate(WorkDate() + 20)));
        ChartOfAccounts.GoToRecord(GLAccount);

        // [THEN] Source Currencies FactBox shows "Source Curr. Balance at Date" = 142 and "Balance at Date" = LCY balance through CD3
        VerifySourceCurrenciesFactBoxBalances(ChartOfAccounts, GLAccount, ClosingDate(WorkDate() + 20), 142);
    end;

    [Test]
    procedure SourceCurrenciesFactBoxBalanceAtDateWithOpenEndedDateFilter()
    var
        GLAccount: Record "G/L Account";
        ChartOfAccounts: TestPage "Chart of Accounts";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 663235] Source Currencies FactBox on Chart of Accounts shows the full balance for a Date Filter without an end date
        Initialize();

        // [GIVEN] G/L Account "A" with source currency "C" and entries in "C" of 100 on D1, 30 on D2, 7 on D3 and 1000 on D4
        CreateAccountWithSourceCurrencyEntries(GLAccount);

        // [WHEN] Open Chart of Accounts on "A" with Date Filter "D2.."
        ChartOfAccounts.OpenView();
        ChartOfAccounts.Filter.SetFilter("Date Filter", StrSubstNo('%1..', WorkDate() + 10));
        ChartOfAccounts.GoToRecord(GLAccount);

        // [THEN] Source Currencies FactBox shows "Source Curr. Balance at Date" = 1137 and "Balance at Date" = LCY balance of all entries
        VerifySourceCurrenciesFactBoxBalances(ChartOfAccounts, GLAccount, ClosingDate(DMY2Date(31, 12, 9999)), 1137);
    end;

    [Test]
    procedure SourceCurrenciesFactBoxOnGLAccountCardBalanceAtDateWithUnionDateFilter()
    var
        GLAccount: Record "G/L Account";
        GLAccountCard: TestPage "G/L Account Card";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 663235] Source Currencies FactBox on G/L Account Card shows the balance through the last date of a Date Filter with several ranges
        Initialize();

        // [GIVEN] G/L Account "A" with source currency "C" and entries in "C" of 100 on D1, 30 on D2, 7 on D3 and 1000 on D4
        CreateAccountWithSourceCurrencyEntries(GLAccount);

        // [WHEN] Open G/L Account Card on "A" with Date Filter "D1|D3"
        GLAccountCard.OpenView();
        GLAccountCard.Filter.SetFilter("Date Filter", StrSubstNo('%1|%2', WorkDate(), WorkDate() + 20));
        GLAccountCard.GoToRecord(GLAccount);

        // [THEN] Source Currencies FactBox shows "Source Curr. Balance at Date" = 137 and "Balance at Date" = LCY balance through D3, including the entry on D2 between the filtered dates
        VerifySourceCurrenciesFactBoxBalances(GLAccountCard, GLAccount, WorkDate() + 20, 137);
    end;

    local procedure AddDifferentExchangeRate(var CurrencyExchangeRate: Record "Currency Exchange Rate"; GLAccount: Record "G/L Account"; GainsLossesFactor: Integer)
    begin
        CurrencyExchangeRate.SetRange("Currency Code", GLAccount."Source Currency Code");
        CurrencyExchangeRate.FindLast();
        LibraryERM.CreateExchangeRate(GLAccount."Source Currency Code", WorkDate() + LibraryRandom.RandInt(10),
          CurrencyExchangeRate."Exchange Rate Amount" + GainsLossesFactor * LibraryRandom.RandDec(10, 2),
          CurrencyExchangeRate."Adjustment Exch. Rate Amount" + GainsLossesFactor * LibraryRandom.RandDec(10, 2));
    end;

    local procedure GetCorrectionBatch(var GenJournalBatch: Record "Gen. Journal Batch")
    var
        GenJournalTemplate: Record "Gen. Journal Template";
    begin
        GenJournalTemplate.SetRange(Type, GenJournalTemplate.Type::General);
        GenJournalTemplate.SetRange(Recurring, false);
        GenJournalTemplate.FindFirst();

        GenJournalBatch.SetRange("Journal Template Name", GenJournalTemplate.Name);
        GenJournalBatch.DeleteAll();

        LibraryERM.CreateGenJournalBatch(GenJournalBatch, GenJournalTemplate.Name);
    end;

    local procedure GetCorrectionAmountAndAccount(var BalGLAccountNo: Code[20]; CurrencyExchangeRate: Record "Currency Exchange Rate"; GLAccount: Record "G/L Account"): Decimal
    var
        Currency: Record Currency;
        GLAccountSourceCurrency: Record "G/L Account Source Currency";
        Correction: Decimal;
        CurrencyFactor: Decimal;
    begin
        Currency.Get(CurrencyExchangeRate."Currency Code");
        GLAccountSourceCurrency."G/L Account No." := GLAccount."No.";
        GLAccountSourceCurrency."Currency Code" := Currency.Code;
        GLAccountSourceCurrency.SetRange("Date Filter", 0D, CurrencyExchangeRate."Starting Date");
        GLAccountSourceCurrency.CalcFields("Balance at Date", "Source Curr. Balance at Date");
        CurrencyFactor := CurrencyExchangeRate.ExchangeRateAdjmt(CurrencyExchangeRate."Starting Date", GLAccountSourceCurrency."Currency Code");
        if CurrencyFactor <> 0 then
            Correction :=
                Round(
                    CurrencyExchangeRate.ExchangeAmtFCYToLCYAdjmt(
                        CurrencyExchangeRate."Starting Date", GLAccountSourceCurrency."Currency Code", GLAccountSourceCurrency."Source Curr. Balance at Date", CurrencyFactor)) -
                GLAccountSourceCurrency."Balance at Date";
        if Correction > 0 then
            BalGLAccountNo := GetGainsAccount(Currency, GLAccount."Unrealized Revaluation")
        else
            BalGLAccountNo := GetLossesAccount(Currency, GLAccount."Unrealized Revaluation");

        exit(Correction);
    end;

    local procedure GetGainsAccount(Currency: Record Currency; Unrealized: Boolean): Code[20]
    begin
        if Unrealized then
            exit(Currency.GetUnrealizedGainsAccount());

        exit(Currency.GetRealizedGainsAccount());
    end;

    local procedure GetLossesAccount(Currency: Record Currency; Unrealized: Boolean): Code[20]
    begin
        if Unrealized then
            exit(Currency.GetUnrealizedLossesAccount());

        exit(Currency.GetRealizedLossesAccount());
    end;

    local procedure CreateAccountWithSameSourceCurrencySetup(var GLAccount: Record "G/L Account")
    begin
        CreateAccountWithSourceCurrencySetup(GLAccount, "G/L Source Currency Posting"::"Same Currency");
    end;

    local procedure CreateAccountWithMultipleSourceCurrenciesSetup(var GLAccount: Record "G/L Account")
    begin
        CreateAccountWithSourceCurrencySetup(GLAccount, "G/L Source Currency Posting"::"Multiple Currencies");
    end;

    local procedure CreateAccountWithSourceCurrencySetup(var GLAccount: Record "G/L Account"; SourceCurrencuPosting: Enum "G/L Source Currency Posting")
    var
        Currency: Record Currency;
        Currency2: Record Currency;
        GLAccountSourceCurrency: Record "G/L Account Source Currency";
    begin
        LibraryERM.CreateGLAccount(GLAccount);
        LibraryERM.CreateCurrency(Currency);
        Currency.Validate("Realized Gains Acc.", LibraryERM.CreateGLAccountNo());
        Currency.Validate("Realized Losses Acc.", LibraryERM.CreateGLAccountNo());
        Currency.Validate("Unrealized Gains Acc.", LibraryERM.CreateGLAccountNo());
        Currency.Validate("Unrealized Losses Acc.", LibraryERM.CreateGLAccountNo());
        Currency.Modify(true);
        LibraryERM.CreateExchangeRate(
            Currency.Code, WorkDate(), LibraryRandom.RandDecInRange(10, 20, 2), LibraryRandom.RandDecInRange(10, 20, 2));

        GLAccount.Validate("Income/Balance", GLAccount."Income/Balance"::"Balance Sheet");
        GLAccount.Validate("Source Currency Revaluation", true);
        GLAccount.Validate("Source Currency Posting", SourceCurrencuPosting);
        case SourceCurrencuPosting of
            SourceCurrencuPosting::"Same Currency":
                GLAccount.Validate("Source Currency Code", Currency.Code);
            SourceCurrencuPosting::"Multiple Currencies":
                begin
                    GLAccount."Source Currency Code" := '';
                    GLAccountSourceCurrency.InsertRecord(GLAccount."No.", Currency.Code);
                    LibraryERM.CreateCurrency(Currency2);
                    GLAccountSourceCurrency.InsertRecord(GLAccount."No.", Currency2.Code);
                end;
        end;
        GLAccount.Modify(true);

        GLAccount.SetRange("No.", GLAccount."No.");
    end;

    local procedure PostFCYJournal(GLAccount: Record "G/L Account"; PostingDate: Date; BalAccType: Enum "Gen. Journal Account Type"; BalAccNo: Code[20])
    var
        GenJournalLine: Record "Gen. Journal Line";
    begin
        CreateFCYJournal(GenJournalLine, GLAccount."No.", PostingDate, BalAccType, BalAccNo, GLAccount."Source Currency Code");
        LibraryERM.PostGeneralJnlLine(GenJournalLine);
    end;

    local procedure CreateAccountWithSourceCurrencyEntries(var GLAccount: Record "G/L Account")
    var
        BalGLAccount: Record "G/L Account";
    begin
        CreateAccountWithSameSourceCurrencySetup(GLAccount);
        LibraryERM.CreateGLAccount(BalGLAccount);
        BalGLAccount."Direct Posting" := true;
        BalGLAccount.Modify();
        PostFCYJournalWithAmount(GLAccount, WorkDate(), BalGLAccount."No.", 100);
        PostFCYJournalWithAmount(GLAccount, WorkDate() + 10, BalGLAccount."No.", 30);
        PostFCYJournalWithAmount(GLAccount, WorkDate() + 20, BalGLAccount."No.", 7);
        PostFCYJournalWithAmount(GLAccount, WorkDate() + 30, BalGLAccount."No.", 1000);
    end;

    local procedure PostFCYJournalWithAmount(GLAccount: Record "G/L Account"; PostingDate: Date; BalGLAccountNo: Code[20]; FCYAmount: Decimal)
    var
        GenJournalLine: Record "Gen. Journal Line";
    begin
        CreateFCYJournal(
            GenJournalLine, GLAccount."No.", PostingDate, GenJournalLine."Bal. Account Type"::"G/L Account", BalGLAccountNo, GLAccount."Source Currency Code");
        GenJournalLine.Validate(Amount, FCYAmount);
        GenJournalLine.Modify(true);
        LibraryERM.PostGeneralJnlLine(GenJournalLine);
    end;

    local procedure MockSourceCurrencyGLEntry(GLAccount: Record "G/L Account"; PostingDate: Date; LCYAmount: Decimal; SourceCurrencyAmount: Decimal)
    var
        GLEntry: Record "G/L Entry";
    begin
        GLEntry.Init();
        GLEntry."Entry No." := LibraryUtility.GetNewRecNo(GLEntry, GLEntry.FieldNo("Entry No."));
        GLEntry."G/L Account No." := GLAccount."No.";
        GLEntry."Posting Date" := PostingDate;
        GLEntry.Amount := LCYAmount;
        GLEntry."Source Currency Code" := GLAccount."Source Currency Code";
        GLEntry."Source Currency Amount" := SourceCurrencyAmount;
        GLEntry.Insert();
    end;

    local procedure CreateFCYJournal(var GenJournalLine: Record "Gen. Journal Line"; GLAccountNo: Code[20]; PostingDate: Date; BalAccType: Enum "Gen. Journal Account Type"; BalAccNo: Code[20]; CurrCode: Code[10])
    var
        GenJournalTemplate: Record "Gen. Journal Template";
        GenJournalBatch: Record "Gen. Journal Batch";
    begin
        LibraryERM.CreateGenJournalTemplate(GenJournalTemplate);
        LibraryERM.CreateGenJournalBatch(GenJournalBatch, GenJournalTemplate.Name);
        LibraryERM.CreateGeneralJnlLineWithBalAcc(GenJournalLine, GenJournalTemplate.Name, GenJournalBatch.Name,
          GenJournalLine."Document Type"::" ", GenJournalLine."Account Type"::"G/L Account", GLAccountNo,
          BalAccType, BalAccNo, LibraryRandom.RandDec(100, 2));
        GenJournalLine.Validate("Posting Date", PostingDate);
        GenJournalLine.Validate("Currency Code", CurrCode);
        GenJournalLine.Modify(true);
    end;

    local procedure CreateCustomerJournal(var GenJournalLine: Record "Gen. Journal Line"; var Customer: Record Customer; DocumentType: Enum "Gen. Journal Document Type"; PostingDate: Date; BalAccType: Enum "Gen. Journal Account Type"; BalAccNo: Code[20]; Amount: Decimal)
    var
        GenJournalTemplate: Record "Gen. Journal Template";
        GenJournalBatch: Record "Gen. Journal Batch";
    begin
        LibraryERM.CreateGenJournalTemplate(GenJournalTemplate);
        LibraryERM.CreateGenJournalBatch(GenJournalBatch, GenJournalTemplate.Name);

        LibraryERM.CreateGeneralJnlLineWithBalAcc(
            GenJournalLine, GenJournalTemplate.Name, GenJournalBatch.Name, DocumentType,
            GenJournalLine."Account Type"::Customer, Customer."No.", BalAccType, BalAccNo, Amount);
        GenJournalLine.Validate("Currency Code", Customer."Currency Code");
        GenJournalLine.Validate("Posting Date", PostingDate);
        GenJournalLine.Modify(true);
    end;

    local procedure CreateVendorJournal(var GenJournalLine: Record "Gen. Journal Line"; var Vendor: Record Vendor; DocumentType: Enum "Gen. Journal Document Type"; PostingDate: Date; BalAccType: Enum "Gen. Journal Account Type"; BalAccNo: Code[20]; Amount: Decimal)
    var
        GenJournalTemplate: Record "Gen. Journal Template";
        GenJournalBatch: Record "Gen. Journal Batch";
    begin
        LibraryERM.CreateGenJournalTemplate(GenJournalTemplate);
        LibraryERM.CreateGenJournalBatch(GenJournalBatch, GenJournalTemplate.Name);

        LibraryERM.CreateGeneralJnlLineWithBalAcc(
            GenJournalLine, GenJournalTemplate.Name, GenJournalBatch.Name, DocumentType,
            GenJournalLine."Account Type"::Vendor, Vendor."No.", BalAccType, BalAccNo, Amount);
        GenJournalLine.Validate("Currency Code", Vendor."Currency Code");
        GenJournalLine.Validate("Posting Date", PostingDate);
        GenJournalLine.Modify(true);
    end;

    local procedure CreateFCYBalance(GLAccount: Record "G/L Account")
    var
        CurrencyExchangeRate: Record "Currency Exchange Rate";
        BankAccount: Record "Bank Account";
        BankAccountPostingGroup: Record "Bank Account Posting Group";
        Customer: Record Customer;
        Vendor: Record Vendor;
        GenJournalLine: Record "Gen. Journal Line";
    begin
        LibraryERM.CreateBankAccount(BankAccount);
        // Replace existing account by new one
        BankAccountPostingGroup.Get(BankAccount."Bank Acc. Posting Group");
        BankAccountPostingGroup."G/L Account No." := LibraryERM.CreateGLAccountNo();
        BankAccountPostingGroup.Modify();

        LibrarySales.CreateCustomer(Customer);
        LibraryPurchase.CreateVendor(Vendor);

        CurrencyExchangeRate.SetRange("Currency Code", GLAccount."Source Currency Code");
        CurrencyExchangeRate.FindSet();
        repeat
            PostFCYJournal(GLAccount, CurrencyExchangeRate."Starting Date", GenJournalLine."Bal. Account Type"::"Bank Account", BankAccount."No.");
            PostFCYJournal(GLAccount, CurrencyExchangeRate."Starting Date", GenJournalLine."Bal. Account Type"::Customer, Customer."No.");
            PostFCYJournal(GLAccount, CurrencyExchangeRate."Starting Date", GenJournalLine."Bal. Account Type"::Vendor, Vendor."No.");
        until CurrencyExchangeRate.Next() = 0;
    end;

    local procedure RunRevaluation(var GLAccount: Record "G/L Account"; SkipShowBatch: Boolean)
    var
        GLCurrencyRevaluation: Report "G/L Currency Revaluation";
    begin
        Clear(GLCurrencyRevaluation);
        GLCurrencyRevaluation.SetSkipShowBatch(SkipShowBatch);
        GLCurrencyRevaluation.SetTableView(GLAccount);
        GLCurrencyRevaluation.Run();
    end;

    local procedure VerifyCorrectionLineCount(var GenJournalLine: Record "Gen. Journal Line"; GenJournalBatch: Record "Gen. Journal Batch"; GLAccount: Record "G/L Account"; ExpCount: Integer)
    begin
        GenJournalLine.SetRange("Journal Template Name", GenJournalBatch."Journal Template Name");
        GenJournalLine.SetRange("Journal Batch Name", GenJournalBatch.Name);
        GenJournalLine.SetRange("Account Type", GenJournalLine."Account Type"::"G/L Account");
        GenJournalLine.SetRange("Account No.", GLAccount."No.");
        GenJournalLine.SetFilter("Amount (LCY)", '<>%1', 0);
        Assert.AreEqual(ExpCount, GenJournalLine.Count, 'Unexpected correction entries.');
    end;

    local procedure VerifyCorrectionlLinesData(GLAccount: Record "G/L Account"; GenJournalBatch: Record "Gen. Journal Batch"; CurrencyExchangeRate: Record "Currency Exchange Rate")
    var
        GenJournalLine: Record "Gen. Journal Line";
        SourceCodeSetup: Record "Source Code Setup";
        BalAccountNo: Code[20];
    begin
        SourceCodeSetup.Get();

        VerifyCorrectionLineCount(GenJournalLine, GenJournalBatch, GLAccount, 1);
        GenJournalLine.FindFirst();
        GenJournalLine.TestField("Posting Date", CurrencyExchangeRate."Starting Date");
        GenJournalLine.TestField("Source Code", SourceCodeSetup."G/L Currency Revaluation");
        GenJournalLine.TestField("Currency Code", '');
        Assert.AreNearlyEqual(GetCorrectionAmountAndAccount(BalAccountNo, CurrencyExchangeRate, GLAccount), GenJournalLine.Amount,
          GeneralLedgerSetup."Amount Rounding Precision", 'Wrong correction amount.');
        GenJournalLine.TestField("Bal. Account Type", GenJournalLine."Bal. Account Type"::"G/L Account");
        GenJournalLine.TestField("Bal. Account No.", BalAccountNo);
    end;

    local procedure VerifySourceCurrenciesFactBoxBalances(var ChartOfAccounts: TestPage "Chart of Accounts"; GLAccount: Record "G/L Account"; BalanceDate: Date; ExpectedSourceCurrBalance: Decimal)
    begin
        ChartOfAccounts.Control1905532108.First();
        Assert.AreEqual(
            GLAccount."Source Currency Code", ChartOfAccounts.Control1905532108."Currency Code".Value(),
            'Wrong currency in the Source Currencies FactBox.');
        Assert.AreEqual(
            ExpectedSourceCurrBalance, ChartOfAccounts.Control1905532108."Source Curr. Balance at Date".AsDecimal(),
            'Wrong Source Curr. Balance at Date in the Source Currencies FactBox.');
        Assert.AreEqual(
            GetLCYBalanceAtDate(GLAccount."No.", BalanceDate), ChartOfAccounts.Control1905532108."Balance at Date".AsDecimal(),
            'Wrong Balance at Date in the Source Currencies FactBox.');
        Assert.IsFalse(ChartOfAccounts.Control1905532108.Next(), 'Source Currencies FactBox shows currencies of other G/L accounts.');
    end;

    local procedure VerifySourceCurrenciesFactBoxBalances(var GLAccountCard: TestPage "G/L Account Card"; GLAccount: Record "G/L Account"; BalanceDate: Date; ExpectedSourceCurrBalance: Decimal)
    begin
        GLAccountCard.Control1905532108.First();
        Assert.AreEqual(
            GLAccount."Source Currency Code", GLAccountCard.Control1905532108."Currency Code".Value(),
            'Wrong currency in the Source Currencies FactBox.');
        Assert.AreEqual(
            ExpectedSourceCurrBalance, GLAccountCard.Control1905532108."Source Curr. Balance at Date".AsDecimal(),
            'Wrong Source Curr. Balance at Date in the Source Currencies FactBox.');
        Assert.AreEqual(
            GetLCYBalanceAtDate(GLAccount."No.", BalanceDate), GLAccountCard.Control1905532108."Balance at Date".AsDecimal(),
            'Wrong Balance at Date in the Source Currencies FactBox.');
        Assert.IsFalse(GLAccountCard.Control1905532108.Next(), 'Source Currencies FactBox shows currencies of other G/L accounts.');
    end;

    local procedure GetLCYBalanceAtDate(GLAccountNo: Code[20]; BalanceDate: Date): Decimal
    var
        GLEntry: Record "G/L Entry";
    begin
        GLEntry.SetRange("G/L Account No.", GLAccountNo);
        GLEntry.SetRange("Posting Date", 0D, BalanceDate);
        GLEntry.CalcSums(Amount);
        exit(GLEntry.Amount);
    end;

    local procedure CreateGeneralJournalTemplateWithBatch(var GenJournalTemplate: Record "Gen. Journal Template"; var GenJournalBatch: Record "Gen. Journal Batch"; TemplateName: Code[10])
    begin
        LibraryERM.CreateGenJournalTemplate(GenJournalTemplate);
        GenJournalTemplate.Rename(TemplateName);
        GenJournalTemplate.Validate(Type, GenJournalTemplate.Type::General);
        GenJournalTemplate.Validate(Recurring, false);
        GenJournalTemplate.Modify(true);

        LibraryERM.CreateGenJournalBatch(GenJournalBatch, GenJournalTemplate.Name);
    end;

    [RequestPageHandler]
    [Scope('OnPrem')]
    procedure AdjExchRatesReqPageHandler(var GLCurrencyRevaluation: TestRequestPage "G/L Currency Revaluation")
    var
        TemplateName: Text;
        PostingDate: Variant;
    begin
        LibraryVariableStorage.Dequeue(PostingDate);
        TemplateName := LibraryVariableStorage.DequeueText();
        GLCurrencyRevaluation.JournalTemplateName.SetValue(TemplateName);
        GLCurrencyRevaluation.JournalBatchName.Lookup();
        GLCurrencyRevaluation.PostingDate.SetValue(PostingDate); // Posting Date.
        GLCurrencyRevaluation.OK().Invoke();
    end;

    [RequestPageHandler]
    [Scope('OnPrem')]
    procedure ManualBatchAdjExchRatesReqPageHandler(var GLCurrencyRevaluation: TestRequestPage "G/L Currency Revaluation")
    begin
        GLCurrencyRevaluation.JournalBatchName.SetValue(LibraryVariableStorage.DequeueText());
        GLCurrencyRevaluation.OK().Invoke();
    end;

    [RequestPageHandler]
    [Scope('OnPrem')]
    procedure SelectJournalTemplateReqPageHandler(var GLCurrencyRevaluation: TestRequestPage "G/L Currency Revaluation")
    var
        TemplateName: Text;
        BatchName: Text;
    begin
        TemplateName := LibraryVariableStorage.DequeueText();
        BatchName := LibraryVariableStorage.DequeueText();
        GLCurrencyRevaluation.JournalTemplateName.SetValue(TemplateName);
        GLCurrencyRevaluation.JournalBatchName.SetValue(BatchName);

        // Verify selection of Journal Template Name and Journal Batch Name.
        Assert.AreEqual(TemplateName, GLCurrencyRevaluation.JournalTemplateName.Value, StrSubstNo(JournalErr, GLCurrencyRevaluation.JournalTemplateName.Caption));
        Assert.AreEqual(BatchName, GLCurrencyRevaluation.JournalBatchName.Value, StrSubstNo(JournalErr, GLCurrencyRevaluation.JournalBatchName.Caption));

        GLCurrencyRevaluation.Cancel().Invoke();
    end;

    [MessageHandler]
    [Scope('OnPrem')]
    procedure MessageHandler(Message: Text[1024])
    begin
        Assert.IsTrue(StrPos(Message, CorrectionInsertedMsg) > 0, 'Unexpected message.');
    end;

    [ModalPageHandler]
    [Scope('OnPrem')]
    procedure GenJnlBatchModalPageHandler(var GeneralJournalBatches: Page "General Journal Batches"; var Response: Action)
    begin
        Response := ACTION::LookupOK;
    end;

    [PageHandler]
    [Scope('OnPrem')]
    procedure GeneralJournalPageHandler(var GeneralJournal: Page "General Journal")
    begin
        GeneralJournal.Close();
    end;
}

