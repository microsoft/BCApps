// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved. 
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Finance.ExcelReports.Test;

using Microsoft.Finance.Consolidation;
using Microsoft.Finance.Dimension;
using Microsoft.Finance.ExcelReports;
using Microsoft.Finance.GeneralLedger.Account;
using Microsoft.Finance.GeneralLedger.Budget;
using Microsoft.Finance.GeneralLedger.Ledger;
using System.TestLibraries.Utilities;

codeunit 139544 "Trial Balance Excel Reports"
{
    Subtype = Test;
    RequiredTestIsolation = Disabled;
    TestPermissions = Disabled;
    EventSubscriberInstance = Manual;

    var
        LibraryERM: Codeunit "Library - ERM";
        LibraryReportDataset: Codeunit "Library - Report Dataset";
        LibraryRandom: Codeunit "Library - Random";
        LibraryVariableStorage: Codeunit "Library - Variable Storage";
        Assert: Codeunit Assert;
        CombinationNotExportedErr: Label 'Combination %1 should be exported.', Comment = '%1 = account and dimension combination', Locked = true;
        AccountNotExportedErr: Label 'G/L account %1 should be exported.', Comment = '%1 = G/L account number', Locked = true;
        CombinationExportedErr: Label 'Combination %1 should not be exported.', Comment = '%1 = account and dimension combination', Locked = true;
        NetChangeNotExportedErr: Label 'A line with net change %1 should be exported.', Comment = '%1 = net change', Locked = true;
        PeriodLengthNotMovingDateErr: Label 'The period length %1 does not move the date forward from %2.', Comment = '%1 = period length, %2 = date', Locked = true;
        UnexpectedNetChangeErr: Label 'Unexpected net change for combination %1.', Comment = '%1 = account and dimension combination', Locked = true;

    [Test]
    [HandlerFunctions('EXRTrialBalanceExcelHandler')]
    procedure TrialBalanceExportsAsManyItemsAsGLAccounts()
    var
        Variant: Variant;
        RequestPageXml: Text;
    begin
        // [SCENARIO] An empty report should export all GL Accounts regardless
        // [GIVEN] An empty trial balance
        Initialize();
        // [GIVEN] 5 G/L Accounts
        CreateSampleGLAccounts(5);
        Commit();
        // [WHEN] Running the report
        RequestPageXml := Report.RunRequestPage(Report::"EXR Trial Balance Excel", RequestPageXml);
        LibraryReportDataset.RunReportAndLoad(Report::"EXR Trial Balance Excel", Variant, RequestPageXml);
        // [THEN] 5 rows of type GLAccount should be exported
        Assert.AreEqual(5, LibraryReportDataset.RowCount(), 'Only the GLAccounts should be exported');
        LibraryReportDataset.SetXmlNodeList('DataItem[@name="GLAccounts"]');
        Assert.AreEqual(5, LibraryReportDataset.RowCount(), 'The exported items should be GLAccounts');
    end;

    [Test]
    [HandlerFunctions('EXRTrialBalanceHideNoActivityHandler')]
    procedure TrialBalanceHidesZeroActivityAccounts()
    var
        GLAccount: Record "G/L Account";
        Variant: Variant;
        RequestPageXml: Text;
        ActiveAccountNo: Code[20];
    begin
        // [SCENARIO] With Hide Accounts with No Activity enabled, only accounts with activity are exported
        // [GIVEN] 5 G/L Accounts, only 1 with activity
        Initialize();
        CreateSampleGLAccounts(5, GLAccount);
        ActiveAccountNo := GLAccount."No.";
        CreateGLEntryWithAmount(ActiveAccountNo, '', '', '', WorkDate(), 100);
        Commit();
        // [WHEN] Running the report with Hide Accounts with No Activity enabled
        RequestPageXml := Report.RunRequestPage(Report::"EXR Trial Balance Excel", RequestPageXml);
        LibraryReportDataset.RunReportAndLoad(Report::"EXR Trial Balance Excel", Variant, RequestPageXml);
        // [THEN] Only the active account should be exported
        LibraryReportDataset.SetXmlNodeList('DataItem[@name="GLAccounts"]');
        Assert.AreEqual(1, LibraryReportDataset.RowCount(), 'Only the account with activity should be exported');
        LibraryReportDataset.GetNextRow();
        LibraryReportDataset.FindCurrentRowValue('AccountNumber', Variant);
        Assert.AreEqual(ActiveAccountNo, Format(Variant), 'The exported account should be the one with activity');
    end;

    [Test]
    [HandlerFunctions('EXRTrialBalanceHideNoActivityHandler')]
    procedure TrialBalanceHidesTotalBlocksWithoutActivity()
    var
        ExpectedAccounts: List of [Code[20]];
        ExportedAccounts: List of [Text];
        Variant: Variant;
        RequestPageXml: Text;
    begin
        // [FEATURE] [Trial Balance]
        // [SCENARIO 662556] With Hide Accounts with No Activity, a Begin-Total is exported together with the End-Total closing its block.
        Initialize();
        // [GIVEN] A Begin-Total/End-Total block with an account with activity and one without
        // [GIVEN] A second block with an account without activity
        CreateChartOfAccountsWithTotalBlocks(false, ExpectedAccounts);
        Commit();

        // [WHEN] Running the report with Hide Accounts with No Activity enabled
        RequestPageXml := Report.RunRequestPage(Report::"EXR Trial Balance Excel", RequestPageXml);
        LibraryReportDataset.RunReportAndLoad(Report::"EXR Trial Balance Excel", Variant, RequestPageXml);

        // [THEN] Only the block with activity is exported: its Begin-Total, the account with activity and its End-Total
        LibraryReportDataset.SetXmlNodeList('DataItem[@name="GLAccounts"]');
        while LibraryReportDataset.GetNextRow() do begin
            LibraryReportDataset.FindCurrentRowValue('AccountNumber', Variant);
            ExportedAccounts.Add(Format(Variant));
        end;
        VerifyExportedAccounts(ExportedAccounts, ExpectedAccounts);

        // [THEN] The trial balance data of the account with activity is exported
        LibraryReportDataset.SetXmlNodeList('DataItem[@name="TrialBalanceData"]');
        Assert.AreNotEqual(0, LibraryReportDataset.RowCount(), 'The trial balance data should be exported');
    end;

    [Test]
    [HandlerFunctions('EXRTrialBalanceBudgetExcelHandler')]
    procedure TrialBalanceBudgetExportsAsManyItemsAsGLAccounts()
    var
        Variant: Variant;
        RequestPageXml: Text;
    begin
        // [SCENARIO] An empty report should export all GL Accounts regardless
        // [GIVEN] An empty trial balance
        Initialize();
        // [GIVEN] 7 G/L Accounts
        CreateSampleGLAccounts(7);
        Commit();
        // [WHEN] Running the report
        RequestPageXml := Report.RunRequestPage(Report::"EXR Trial BalanceBudgetExcel", RequestPageXml);
        LibraryReportDataset.RunReportAndLoad(Report::"EXR Trial BalanceBudgetExcel", Variant, RequestPageXml);
        // [THEN] 7 rows of type GLAccount should be exported
        Assert.AreEqual(7, LibraryReportDataset.RowCount(), 'Only the GLAccounts should be exported');
        LibraryReportDataset.SetXmlNodeList('DataItem[@name="GLAccounts"]');
        Assert.AreEqual(7, LibraryReportDataset.RowCount(), 'The exported items should be GLAccounts');
    end;


    [Test]
    [HandlerFunctions('EXRConsolidatedTrialBalanceHandler')]
    procedure ConsolidatedTrialBalanceExportsAsManyItemsAsGLAccountsAndBusinessUnits()
    var
        Variant: Variant;
        RequestPageXml: Text;
    begin
        // [SCENARIO] An empty Consolidation report should export all GL Accounts regardless and all Business Units
        // [GIVEN] An empty trial balance
        Initialize();
        // [GIVEN] 9 G/L Accounts
        CreateSampleGLAccounts(9);
        // [GIVEN] 3 Business units
        CreateSampleBusinessUnits(3);
        Commit();
        // [WHEN] Running the report
        RequestPageXml := Report.RunRequestPage(Report::"EXR Consolidated Trial Balance", RequestPageXml);
        LibraryReportDataset.RunReportAndLoad(Report::"EXR Consolidated Trial Balance", Variant, RequestPageXml);
        // [THEN] The 9 GLAccount rows and 3 Business Unit rows should be exported
        Assert.AreEqual(9 + 3, LibraryReportDataset.RowCount(), 'Only GL Accounts and Business Units should be exported');
        LibraryReportDataset.SetXmlNodeList('DataItem[@name="GLAccounts"]');
        Assert.AreEqual(9, LibraryReportDataset.RowCount(), 'Created GL Accounts should be exported');
        LibraryReportDataset.SetXmlNodeList('DataItem[@name="BusinessUnits"]');
        Assert.AreEqual(3, LibraryReportDataset.RowCount(), 'Created BusinessUnits should be exported');
    end;

    [Test]
    [HandlerFunctions('EXRTrialBalanceExcelHandler')]
    procedure TrialBalanceDoesntExportDimensionValuesIfUnused()
    var
        Variant: Variant;
        RequestPageXml: Text;
    begin
        // [SCENARIO] An empty report should only export GL Accounts, even if there are dimensions
        // [GIVEN] An empty trial balance
        Initialize();
        // [GIVEN] 3 GL Accounts
        CreateSampleGLAccounts(3);
        // [GIVEN] 2 Global Dimensions, with Dimension Values
        CreateSampleGlobalDimensionAndDimensionValues();
        Commit();
        // [WHEN] Running the report
        RequestPageXml := Report.RunRequestPage(Report::"EXR Trial Balance Excel", RequestPageXml);
        LibraryReportDataset.RunReportAndLoad(Report::"EXR Trial Balance Excel", Variant, RequestPageXml);
        // [THEN] Only the GL Accounts should be exported
        Assert.AreEqual(3, LibraryReportDataset.RowCount(), 'Only the GLAccounts should be exported');
        LibraryReportDataset.SetXmlNodeList('DataItem[@name="GLAccounts"]');
        Assert.AreEqual(3, LibraryReportDataset.RowCount(), 'The exported items should be GLAccounts');
    end;

    [Test]
    [HandlerFunctions('EXRTrialBalanceBudgetExcelHandler')]
    procedure TrialBalanceBudgetDoesntExportDimensionValuesIfUnused()
    var
        Variant: Variant;
        RequestPageXml: Text;
    begin
        // [SCENARIO] An empty report should only export GL Accounts, even if there are dimensions
        // [GIVEN] An empty trial balance
        Initialize();
        // [GIVEN] 6 GL Accounts
        CreateSampleGLAccounts(6);
        // [GIVEN] 2 Global Dimensions, with Dimension Values
        CreateSampleGlobalDimensionAndDimensionValues();
        Commit();
        // [WHEN] Running the report
        RequestPageXml := Report.RunRequestPage(Report::"EXR Trial BalanceBudgetExcel", RequestPageXml);
        LibraryReportDataset.RunReportAndLoad(Report::"EXR Trial BalanceBudgetExcel", Variant, RequestPageXml);
        // [THEN] Only the GL Accounts should be exported
        Assert.AreEqual(6, LibraryReportDataset.RowCount(), 'Only the GLAccounts should be exported');
        LibraryReportDataset.SetXmlNodeList('DataItem[@name="GLAccounts"]');
        Assert.AreEqual(6, LibraryReportDataset.RowCount(), 'The exported items should be GLAccounts');
    end;

    [Test]
    [HandlerFunctions('EXRConsolidatedTrialBalanceHandler')]
    procedure ConsolidatedTrialBalanceDoesntExportDimensionValuesIfUnused()
    var
        Variant: Variant;
        RequestPageXml: Text;
    begin
        // [SCENARIO] An empty report should only export GL Accounts, even if there are dimensions
        // [GIVEN] An empty trial balance
        Initialize();
        // [GIVEN] 2 Business Units
        CreateSampleBusinessUnits(2);
        // [GIVEN] 6 GL Accounts
        CreateSampleGLAccounts(6);
        // [GIVEN] 2 Global Dimensions, with Dimension Values
        CreateSampleGlobalDimensionAndDimensionValues();
        Commit();
        // [WHEN] Running the report
        RequestPageXml := Report.RunRequestPage(Report::"EXR Consolidated Trial Balance", RequestPageXml);
        LibraryReportDataset.RunReportAndLoad(Report::"EXR Consolidated Trial Balance", Variant, RequestPageXml);
        // [THEN] Only the GL Accounts should be exported
        Assert.AreEqual(6 + 2, LibraryReportDataset.RowCount(), 'Only GL Accounts and Business Units should be exported');
        LibraryReportDataset.SetXmlNodeList('DataItem[@name="GLAccounts"]');
        Assert.AreEqual(6, LibraryReportDataset.RowCount(), 'Created GL Accounts should be exported');
    end;

    [Test]
    [HandlerFunctions('EXRTrialBalanceExcelHandler')]
    procedure TrialBalanceExportsOnlyTheUsedDimensionValues()
    var
        GLAccount: Record "G/L Account";
        Dimension: Record Dimension;
        DimensionValue: Record "Dimension Value";
        Variant: Variant;
        ReportValue, RequestPageXml : Text;
    begin
        // [SCENARIO] The report should only export the Dimension Values for which it has a total
        // [GIVEN] A trial balance for an entry with Global Dimension 2 value defined
        Initialize();
        CreateSampleGLAccounts(10, GLAccount);
        CreateSampleGlobalDimensionAndDimensionValues(Dimension, DimensionValue);
        CreateGLEntry(GLAccount."No.", DimensionValue.Code);
        Commit();
        // [WHEN] Running the report
        RequestPageXml := Report.RunRequestPage(Report::"EXR Trial Balance Excel", RequestPageXml);
        LibraryReportDataset.RunReportAndLoad(Report::"EXR Trial Balance Excel", Variant, RequestPageXml);
        // [THEN] All the GLAccounts should be exported
        LibraryReportDataset.SetXmlNodeList('DataItem[@name="GLAccounts"]');
        Assert.AreEqual(10, LibraryReportDataset.RowCount(), 'Created GL Accounts should be exported');
        // [THEN] The only Dimension1 exported is the one of the entry (blank)
        LibraryReportDataset.SetXmlNodeList('DataItem[@name="Dimension1"]');
        Assert.AreEqual(1, LibraryReportDataset.RowCount(), 'There should be 1 "Global dimension 1" exported, the blank dimension');
        LibraryReportDataset.GetNextRow();
        LibraryReportDataset.FindCurrentRowValue('Dim1Code', Variant);
        ReportValue := Variant;
        Assert.AreEqual('', ReportValue, 'The exported dimension should be the blank dimension');
        // [THEN] The only Dimension2 exported is the one defined on the entry
        LibraryReportDataset.SetXmlNodeList('DataItem[@name="Dimension2"]');
        Assert.AreEqual(1, LibraryReportDataset.RowCount(), 'There should be 1 "Global dimension 2" exported');
        LibraryReportDataset.GetNextRow();
        LibraryReportDataset.FindCurrentRowValue('Dim2Code', Variant);
        ReportValue := Variant;
        Assert.AreEqual(DimensionValue.Code, ReportValue, 'The exported dimension should be the dimension in the GLEntry');
    end;

    [Test]
    [HandlerFunctions('EXRTrialBalanceByPeriodHideZeroValuesHandler')]
    procedure TrialBalanceByPeriodDoesntExportZeroValueDimensionCombinations()
    var
        Variant: Variant;
        RequestPageXml: Text;
    begin
        // [FEATURE] [Trial Balance by Period] [Dimensions]
        // [SCENARIO] Trial Balance by Period only exports dimension combinations with a net change.
        // [GIVEN] A G/L account, two values for each global dimension and one entry with one value of each
        Initialize();
        CreateTrialBalanceByPeriodDataWithUnusedDimensions();
        Commit();

        // [WHEN] Running the report for the entry's date with Hide Lines with Zero Values enabled
        RequestPageXml := Report.RunRequestPage(Report::"EXR Trial Bal by Period Excel", RequestPageXml);
        LibraryReportDataset.RunReportAndLoad(Report::"EXR Trial Bal by Period Excel", Variant, RequestPageXml);

        // [THEN] Only the entry's period exports lines: the account total, its two dimension values and their combination
        LibraryReportDataset.SetXmlNodeList('DataItem[@name="EXRTrialBalanceBuffer"]');
        Assert.AreEqual(4, LibraryReportDataset.RowCount(), 'Only dimension combinations with a net change should be exported');
    end;

    [Test]
    [HandlerFunctions('EXRTrialBalanceByPeriodIncludeZeroValuesHandler')]
    procedure TrialBalanceByPeriodExportsZeroValueDimensionCombinationsWhenRequested()
    var
        Variant: Variant;
        RequestPageXml: Text;
    begin
        // [FEATURE] [Trial Balance by Period] [Dimensions]
        // [SCENARIO] Trial Balance by Period exports zero-value dimension combinations when requested.
        // [GIVEN] A G/L account, two values for each global dimension and one entry with one value of each
        Initialize();
        CreateTrialBalanceByPeriodDataWithUnusedDimensions();
        Commit();

        // [WHEN] Running the report for the entry's date with Hide Lines with Zero Values disabled
        RequestPageXml := Report.RunRequestPage(Report::"EXR Trial Bal by Period Excel", RequestPageXml);
        LibraryReportDataset.RunReportAndLoad(Report::"EXR Trial Bal by Period Excel", Variant, RequestPageXml);

        // [THEN] Each of the two periods exports the account total, both values of each dimension and all four combinations
        LibraryReportDataset.SetXmlNodeList('DataItem[@name="EXRTrialBalanceBuffer"]');
        Assert.AreEqual(18, LibraryReportDataset.RowCount(), 'All dimension combinations should be exported');
    end;

    [Test]
    [HandlerFunctions('EXRTrialBalanceByPeriodTwoPeriodsHandler')]
    procedure TrialBalanceByPeriodAggregatesNetChangePerDimensionCombination()
    var
        PostingGLAccount: Record "G/L Account";
        TotalGLAccount: Record "G/L Account";
        Dimension1: Record Dimension;
        Dimension2: Record Dimension;
        DimensionValueA1: Record "Dimension Value";
        DimensionValueA2: Record "Dimension Value";
        DimensionValueB1: Record "Dimension Value";
        DimensionValueB2: Record "Dimension Value";
        NetChangePerCombination: Dictionary of [Text, Decimal];
        Variant: Variant;
        RequestPageXml: Text;
        SecondPeriodStart: Date;
    begin
        // [FEATURE] [Trial Balance by Period] [Dimensions]
        // [SCENARIO] Trial Balance by Period calculates the net change per account and period for the total, each global dimension value and each combination
        Initialize();
        // [GIVEN] A posting account and an End-Total account totaling it
        CreateGLAccount(PostingGLAccount);
        CreateGLAccount(TotalGLAccount, Enum::"G/L Account Type"::"End-Total", PostingGLAccount."No.");
        // [GIVEN] Global dimension 1 values A1, A2 and global dimension 2 values B1, B2
        CreateGlobalDimensionValue(Dimension1, DimensionValueA1, 1);
        CreateGlobalDimensionValue(Dimension1, DimensionValueA2, 1);
        CreateGlobalDimensionValue(Dimension2, DimensionValueB1, 2);
        CreateGlobalDimensionValue(Dimension2, DimensionValueB2, 2);
        // [GIVEN] First period entries (A1, B1, 100), (A1, B2, -30), (A2, B1, 50) and (blank, B2, 7)
        CreateGLEntryWithAmount(PostingGLAccount."No.", DimensionValueA1.Code, DimensionValueB1.Code, '', WorkDate(), 100);
        CreateGLEntryWithAmount(PostingGLAccount."No.", DimensionValueA1.Code, DimensionValueB2.Code, '', WorkDate(), -30);
        CreateGLEntryWithAmount(PostingGLAccount."No.", DimensionValueA2.Code, DimensionValueB1.Code, '', WorkDate(), 50);
        CreateGLEntryWithAmount(PostingGLAccount."No.", '', DimensionValueB2.Code, '', WorkDate(), 7);
        // [GIVEN] Second period entry (A2, B2, 20)
        SecondPeriodStart := CalcDate('<1M>', WorkDate());
        CreateGLEntryWithAmount(PostingGLAccount."No.", DimensionValueA2.Code, DimensionValueB2.Code, '', SecondPeriodStart, 20);
        Commit();

        // [WHEN] Running the report for WorkDate..WorkDate+1M+1D with period length 1M hiding zero lines
        RequestPageXml := Report.RunRequestPage(Report::"EXR Trial Bal by Period Excel", RequestPageXml);
        LibraryReportDataset.RunReportAndLoad(Report::"EXR Trial Bal by Period Excel", Variant, RequestPageXml);
        CollectNetChangePerCombination(NetChangePerCombination);

        // [THEN] Both the posting and the total account show the same net change per period and dimension combination
        VerifyNetChangePerCombination(NetChangePerCombination, PostingGLAccount."No.", SecondPeriodStart, DimensionValueA1.Code, DimensionValueA2.Code, DimensionValueB1.Code, DimensionValueB2.Code);
        VerifyNetChangePerCombination(NetChangePerCombination, TotalGLAccount."No.", SecondPeriodStart, DimensionValueA1.Code, DimensionValueA2.Code, DimensionValueB1.Code, DimensionValueB2.Code);
    end;

    [Test]
    [HandlerFunctions('EXRTrialBalanceByPeriodVATReportingDateFilterHandler')]
    procedure TrialBalanceByPeriodAppliesVATReportingDateFilterToNetChange()
    var
        GLAccount: Record "G/L Account";
        Dimension1: Record Dimension;
        DimensionValueA1: Record "Dimension Value";
        NetChangePerCombination: Dictionary of [Text, Decimal];
        Variant: Variant;
        RequestPageXml: Text;
    begin
        // [FEATURE] [Trial Balance by Period]
        // [SCENARIO] A VAT Reporting Date Filter limits the net change, like the "Net Change" flowfield.
        Initialize();
        CreateGLAccount(GLAccount);
        CreateGlobalDimensionValue(Dimension1, DimensionValueA1, 1);
        // [GIVEN] An entry (A1, 100) with a VAT reporting date before the VAT Reporting Date Filter
        CreateGLEntryWithVATReportingDate(GLAccount."No.", DimensionValueA1.Code, WorkDate(), WorkDate() - 1, 100);
        // [GIVEN] An entry (blank, 40) with a VAT reporting date within the filter
        CreateGLEntryWithVATReportingDate(GLAccount."No.", '', WorkDate(), WorkDate(), 40);
        Commit();

        // [WHEN] Running the report with VAT Reporting Date Filter WorkDate..WorkDate+1Y hiding zero lines
        RequestPageXml := Report.RunRequestPage(Report::"EXR Trial Bal by Period Excel", RequestPageXml);
        LibraryReportDataset.RunReportAndLoad(Report::"EXR Trial Bal by Period Excel", Variant, RequestPageXml);
        CollectNetChangePerCombination(NetChangePerCombination);

        // [THEN] Only the account total is exported, with the net change of the entry within the VAT Reporting Date Filter
        VerifyNetChangeForCombination(NetChangePerCombination, GLAccount."No.", WorkDate(), '', '', 40);
        VerifyCombinationNotExported(NetChangePerCombination, GLAccount."No.", WorkDate(), DimensionValueA1.Code, '');
        Assert.AreEqual(1, NetChangePerCombination.Count(), 'Only the account total has a net change');
    end;

    [Test]
    [HandlerFunctions('EXRTrialBalanceByPeriodDimensionFiltersHandler')]
    procedure TrialBalanceByPeriodRespectsGlobalDimension2Filter()
    var
        GLAccount: Record "G/L Account";
        DimensionValueA1: Record "Dimension Value";
        DimensionValueA2: Record "Dimension Value";
        DimensionValueB1: Record "Dimension Value";
        DimensionValueB2: Record "Dimension Value";
        NetChangePerCombination: Dictionary of [Text, Decimal];
        Variant: Variant;
        RequestPageXml: Text;
    begin
        // [FEATURE] [Trial Balance by Period] [Dimensions]
        // [SCENARIO 662556] The Global Dimension 2 Filter limits every exported line, including the account total.
        // [GIVEN] A G/L account, values A1, A2 for global dimension 1 and B1, B2 for global dimension 2
        // [GIVEN] Entries (A1, B1, 100), (A1, B2, -30), (A2, B1, 50), (blank, B2, 7) and (A2, blank, 11)
        Initialize();
        CreateTrialBalanceByPeriodDimensionFilterData(GLAccount, DimensionValueA1, DimensionValueA2, DimensionValueB1, DimensionValueB2);
        Commit();

        // [WHEN] Running the report with Global Dimension 2 Filter = B1, hiding zero lines
        LibraryVariableStorage.Enqueue('');
        LibraryVariableStorage.Enqueue(DimensionValueB1.Code);
        LibraryVariableStorage.Enqueue(true);
        RequestPageXml := Report.RunRequestPage(Report::"EXR Trial Bal by Period Excel", RequestPageXml);
        LibraryReportDataset.RunReportAndLoad(Report::"EXR Trial Bal by Period Excel", Variant, RequestPageXml);
        CollectNetChangePerCombination(NetChangePerCombination);

        // [THEN] Only entries with B1 are included, and no line is exported for B2
        VerifyNetChangeForCombination(NetChangePerCombination, GLAccount."No.", WorkDate(), '', '', 150);
        VerifyNetChangeForCombination(NetChangePerCombination, GLAccount."No.", WorkDate(), DimensionValueA1.Code, '', 100);
        VerifyNetChangeForCombination(NetChangePerCombination, GLAccount."No.", WorkDate(), DimensionValueA2.Code, '', 50);
        VerifyNetChangeForCombination(NetChangePerCombination, GLAccount."No.", WorkDate(), DimensionValueA1.Code, DimensionValueB1.Code, 100);
        VerifyNetChangeForCombination(NetChangePerCombination, GLAccount."No.", WorkDate(), DimensionValueA2.Code, DimensionValueB1.Code, 50);
        VerifyNetChangeForCombination(NetChangePerCombination, GLAccount."No.", WorkDate(), '', DimensionValueB1.Code, 150);
        Assert.AreEqual(6, NetChangePerCombination.Count(), 'Only lines within the Global Dimension 2 Filter should be exported');

        // [THEN] The Global Dimension 2 values exported with the report are limited to B1
        LibraryReportDataset.SetXmlNodeList('DataItem[@name="Dimension2"]');
        Assert.AreEqual(1, LibraryReportDataset.RowCount(), 'Only the filtered Global Dimension 2 value should be exported');
        // The cursor is still on the last buffer line read above, so it is moved to the first Global Dimension 2 value.
        LibraryReportDataset.MoveToRow(1);
        LibraryReportDataset.FindCurrentRowValue('Dim2Code', Variant);
        Assert.AreEqual(DimensionValueB1.Code, Format(Variant), 'The exported Global Dimension 2 value should be the filtered one');
    end;

    [Test]
    [HandlerFunctions('EXRTrialBalanceByPeriodDimensionFiltersHandler')]
    procedure TrialBalanceByPeriodLimitsAllDimensionCombinationsToGlobalDimension1Filter()
    var
        GLAccount: Record "G/L Account";
        DimensionValueA1: Record "Dimension Value";
        DimensionValueA2: Record "Dimension Value";
        DimensionValueB1: Record "Dimension Value";
        DimensionValueB2: Record "Dimension Value";
        NetChangePerCombination: Dictionary of [Text, Decimal];
        Variant: Variant;
        RequestPageXml: Text;
    begin
        // [FEATURE] [Trial Balance by Period] [Dimensions]
        // [SCENARIO 662556] With zero lines shown, the full grid of combinations is limited to the Global Dimension 1 Filter.
        // [GIVEN] A G/L account, values A1, A2 for global dimension 1 and B1, B2 for global dimension 2
        // [GIVEN] Entries (A1, B1, 100), (A1, B2, -30), (A2, B1, 50), (blank, B2, 7) and (A2, blank, 11)
        Initialize();
        CreateTrialBalanceByPeriodDimensionFilterData(GLAccount, DimensionValueA1, DimensionValueA2, DimensionValueB1, DimensionValueB2);
        Commit();

        // [WHEN] Running the report with Global Dimension 1 Filter = A1, showing zero lines
        LibraryVariableStorage.Enqueue(DimensionValueA1.Code);
        LibraryVariableStorage.Enqueue('');
        LibraryVariableStorage.Enqueue(false);
        RequestPageXml := Report.RunRequestPage(Report::"EXR Trial Bal by Period Excel", RequestPageXml);
        LibraryReportDataset.RunReportAndLoad(Report::"EXR Trial Bal by Period Excel", Variant, RequestPageXml);
        CollectNetChangePerCombination(NetChangePerCombination);

        // [THEN] Each of the two periods exports the total, A1, A1 x B1, A1 x B2, B1 and B2, and nothing for A2
        Assert.AreEqual(12, NetChangePerCombination.Count(), 'Only combinations within the Global Dimension 1 Filter should be exported');
        VerifyCombinationNotExported(NetChangePerCombination, GLAccount."No.", WorkDate(), DimensionValueA2.Code, '');
        // [THEN] The amounts only include entries with A1
        VerifyNetChangeForCombination(NetChangePerCombination, GLAccount."No.", WorkDate(), '', '', 70);
        VerifyNetChangeForCombination(NetChangePerCombination, GLAccount."No.", WorkDate(), DimensionValueA1.Code, '', 70);
        VerifyNetChangeForCombination(NetChangePerCombination, GLAccount."No.", WorkDate(), DimensionValueA1.Code, DimensionValueB1.Code, 100);
        VerifyNetChangeForCombination(NetChangePerCombination, GLAccount."No.", WorkDate(), DimensionValueA1.Code, DimensionValueB2.Code, -30);
        VerifyNetChangeForCombination(NetChangePerCombination, GLAccount."No.", WorkDate(), '', DimensionValueB1.Code, 100);
        VerifyNetChangeForCombination(NetChangePerCombination, GLAccount."No.", WorkDate(), '', DimensionValueB2.Code, -30);
    end;

    [Test]
    [HandlerFunctions('EXRTrialBalanceByPeriodHideZeroValuesHandler')]
    procedure TrialBalanceByPeriodHidesAccountsWithoutLines()
    var
        ExpectedAccounts: List of [Code[20]];
        ExportedAccounts: List of [Text];
        Variant: Variant;
        RequestPageXml: Text;
    begin
        // [FEATURE] [Trial Balance by Period]
        // [SCENARIO 662556] With Hide Lines with Zero Values, G/L accounts without lines are not exported,
        // and a Begin-Total is exported together with the End-Total closing its block.
        Initialize();
        // [GIVEN] A Begin-Total/End-Total block with an account with a net change, one without entries and one whose entries net to zero
        // [GIVEN] A second block with an account without entries
        CreateChartOfAccountsWithTotalBlocks(true, ExpectedAccounts);
        Commit();

        // [WHEN] Running the report hiding zero lines
        RequestPageXml := Report.RunRequestPage(Report::"EXR Trial Bal by Period Excel", RequestPageXml);
        LibraryReportDataset.RunReportAndLoad(Report::"EXR Trial Bal by Period Excel", Variant, RequestPageXml);

        // [THEN] Only the block with a net change is exported: its Begin-Total, the account with a net change and its End-Total
        LibraryReportDataset.SetXmlNodeList('DataItem[@name="TrialBalanceByPeriod"]');
        while LibraryReportDataset.GetNextRow() do begin
            LibraryReportDataset.FindCurrentRowValue('AccountNumber', Variant);
            ExportedAccounts.Add(Format(Variant));
        end;
        VerifyExportedAccounts(ExportedAccounts, ExpectedAccounts);
    end;

    [Test]
    [HandlerFunctions('EXRTrialBalanceByPeriodPeriodLengthHandler')]
    procedure TrialBalanceByPeriodUsesOneMonthWhenPeriodLengthIsEmpty()
    var
        GLAccount: Record "G/L Account";
        StartDate: Date;
        PeriodEndDate: Date;
    begin
        // [FEATURE] [AI test 1.0] [Trial Balance by Period]
        // [SCENARIO 666610] Trial Balance by Period uses periods of one month when Period Length is empty.
        Initialize();

        // [GIVEN] A G/L account with an entry of 100 on January 1
        StartDate := DMY2Date(1, 1, Date2DMY(WorkDate(), 3));
        PeriodEndDate := DMY2Date(31, 1, Date2DMY(WorkDate(), 3));
        CreateGLAccount(GLAccount);
        CreateGLEntryWithAmount(GLAccount."No.", '', '', '', StartDate, 100);
        Commit();

        // [WHEN] Running the report for January 1 with an empty Period Length
        EnqueuePeriodLengthAndDateFilter('', StartDate, StartDate);
        Report.Run(Report::"EXR Trial Bal by Period Excel");

        // [THEN] The entry is reported in a period from January 1 to January 31
        VerifyNetChangeInPeriod(StartDate, PeriodEndDate, 100);
        LibraryVariableStorage.AssertEmpty();
    end;

    [Test]
    [HandlerFunctions('EXRTrialBalanceByPeriodPeriodLengthHandler')]
    procedure TrialBalanceByPeriodAcceptsPeriodLengthThatKeepsMovingDate()
    var
        GLAccount: Record "G/L Account";
        StartDate: Date;
        PeriodEndDate: Date;
    begin
        // [FEATURE] [AI test 1.0] [Trial Balance by Period]
        // [SCENARIO 666610] Trial Balance by Period still runs with a Period Length that starts with CM and moves past the end of the month.
        Initialize();

        // [GIVEN] A G/L account with an entry of 100 on January 31
        StartDate := DMY2Date(1, 1, Date2DMY(WorkDate(), 3));
        PeriodEndDate := DMY2Date(31, 1, Date2DMY(WorkDate(), 3));
        CreateGLAccount(GLAccount);
        CreateGLEntryWithAmount(GLAccount."No.", '', '', '', PeriodEndDate, 100);
        Commit();

        // [WHEN] Running the report for January 1 to March 31 with Period Length CM+1D
        EnqueuePeriodLengthAndDateFilter('CM+1D', StartDate, DMY2Date(31, 3, Date2DMY(WorkDate(), 3)));
        Report.Run(Report::"EXR Trial Bal by Period Excel");

        // [THEN] The entry is reported in a period from January 1 to January 31
        VerifyNetChangeInPeriod(StartDate, PeriodEndDate, 100);
        LibraryVariableStorage.AssertEmpty();
    end;

    [Test]
    [HandlerFunctions('EXRTrialBalanceByPeriodPeriodLengthHandler')]
    procedure TrialBalanceByPeriodFailsWhenPeriodLengthIsZeroDays()
    var
        StartDate: Date;
    begin
        // [FEATURE] [AI test 1.0] [Trial Balance by Period]
        // [SCENARIO 666610] Trial Balance by Period stops with an error when Period Length is 0D.
        Initialize();
        Commit();

        // [GIVEN] Period Length 0D and Date Filter January 1
        StartDate := DMY2Date(1, 1, Date2DMY(WorkDate(), 3));
        EnqueuePeriodLengthAndDateFilter('0D', StartDate, StartDate);

        // [WHEN] Running the report
        asserterror Report.Run(Report::"EXR Trial Bal by Period Excel");

        // [THEN] The error names the period length and January 1
        VerifyPeriodLengthNotMovingDateError('0D', StartDate);
        LibraryVariableStorage.AssertEmpty();
    end;

    [Test]
    [HandlerFunctions('EXRTrialBalanceByPeriodPeriodLengthHandler')]
    procedure TrialBalanceByPeriodFailsWhenPeriodLengthIsNegative()
    var
        StartDate: Date;
    begin
        // [FEATURE] [AI test 1.0] [Trial Balance by Period]
        // [SCENARIO 666610] Trial Balance by Period stops with an error when Period Length moves the date backward.
        Initialize();
        Commit();

        // [GIVEN] Period Length -1M and Date Filter January 1
        StartDate := DMY2Date(1, 1, Date2DMY(WorkDate(), 3));
        EnqueuePeriodLengthAndDateFilter('-1M', StartDate, StartDate);

        // [WHEN] Running the report
        asserterror Report.Run(Report::"EXR Trial Bal by Period Excel");

        // [THEN] The error names the period length and January 1
        VerifyPeriodLengthNotMovingDateError('-1M', StartDate);
        LibraryVariableStorage.AssertEmpty();
    end;

    [Test]
    [HandlerFunctions('EXRTrialBalanceByPeriodPeriodLengthHandler')]
    procedure TrialBalanceByPeriodFailsWhenPeriodLengthStopsMovingDate()
    var
        StartDate: Date;
    begin
        // [FEATURE] [AI test 1.0] [Trial Balance by Period]
        // [SCENARIO 666610] Trial Balance by Period stops with an error when Period Length moves the date once and then no further.
        Initialize();
        Commit();

        // [GIVEN] Period Length CM and Date Filter January 1 to December 31
        StartDate := DMY2Date(1, 1, Date2DMY(WorkDate(), 3));
        EnqueuePeriodLengthAndDateFilter('CM', StartDate, DMY2Date(31, 12, Date2DMY(WorkDate(), 3)));

        // [WHEN] Running the report
        asserterror Report.Run(Report::"EXR Trial Bal by Period Excel");

        // [THEN] The error names the period length and January 31, the date it doesn't move past
        VerifyPeriodLengthNotMovingDateError('CM', DMY2Date(31, 1, Date2DMY(WorkDate(), 3)));
        LibraryVariableStorage.AssertEmpty();
    end;

    [Test]
    [HandlerFunctions('EXRTrialBalanceBudgetExcelHandler')]
    procedure TrialBalanceBudgetExportsOnlyTheUsedDimensionValues()
    var
        GLAccount: Record "G/L Account";
        Dimension: Record Dimension;
        DimensionValue: Record "Dimension Value";
        Variant: Variant;
        ReportValue, RequestPageXml : Text;
    begin
        // [SCENARIO] The report should only export the Dimension Values for which it has a total
        // [GIVEN] A trial balance for an entry with Global Dimension 2 value defined
        Initialize();
        CreateSampleGLAccounts(10, GLAccount);
        CreateSampleGlobalDimensionAndDimensionValues(Dimension, DimensionValue);
        CreateGLEntry(GLAccount."No.", DimensionValue.Code);
        Commit();
        // [WHEN] Running the report
        RequestPageXml := Report.RunRequestPage(Report::"EXR Trial BalanceBudgetExcel", RequestPageXml);
        LibraryReportDataset.RunReportAndLoad(Report::"EXR Trial BalanceBudgetExcel", Variant, RequestPageXml);
        // [THEN] All the GLAccounts should be exported
        LibraryReportDataset.SetXmlNodeList('DataItem[@name="GLAccounts"]');
        Assert.AreEqual(10, LibraryReportDataset.RowCount(), 'Created GL Accounts should be exported');
        // [THEN] The only Dimension1 exported is the one of the entry (blank)
        LibraryReportDataset.SetXmlNodeList('DataItem[@name="Dimension1"]');
        Assert.AreEqual(1, LibraryReportDataset.RowCount(), 'There should be 1 "Global dimension 1" exported, the blank dimension');
        LibraryReportDataset.GetNextRow();
        LibraryReportDataset.FindCurrentRowValue('Dim1Code', Variant);
        ReportValue := Variant;
        Assert.AreEqual('', ReportValue, 'The exported dimension should be the blank dimension');
        // [THEN] The only Dimension2 exported is the one defined on the entry
        LibraryReportDataset.SetXmlNodeList('DataItem[@name="Dimension2"]');
        Assert.AreEqual(1, LibraryReportDataset.RowCount(), 'There should be 1 "Global dimension 2" exported');
        LibraryReportDataset.GetNextRow();
        LibraryReportDataset.FindCurrentRowValue('Dim2Code', Variant);
        ReportValue := Variant;
        Assert.AreEqual(DimensionValue.Code, ReportValue, 'The exported dimension should be the dimension in the GLEntry');
    end;

    [Test]
    [HandlerFunctions('EXRConsolidatedTrialBalanceHandler')]
    procedure ConsolidatedTrialBalanceExportsOnlyTheUsedDimensionValues()
    var
        GLAccount: Record "G/L Account";
        Dimension: Record Dimension;
        DimensionValue: Record "Dimension Value";
        Variant: Variant;
        ReportValue, RequestPageXml : Text;
    begin
        // [SCENARIO] The report should only export the Dimension Values for which it has a total
        // [GIVEN] A trial balance for an entry with Global Dimension 2 value defined
        Initialize();
        CreateSampleGLAccounts(10, GLAccount);
        CreateSampleBusinessUnits(1);
        CreateSampleGlobalDimensionAndDimensionValues(Dimension, DimensionValue);
        CreateGLEntry(GLAccount."No.", DimensionValue.Code);
        Commit();
        // [WHEN] Running the report
        RequestPageXml := Report.RunRequestPage(Report::"EXR Consolidated Trial Balance", RequestPageXml);
        LibraryReportDataset.RunReportAndLoad(Report::"EXR Consolidated Trial Balance", Variant, RequestPageXml);
        // [THEN] All the GLAccounts should be exported
        LibraryReportDataset.SetXmlNodeList('DataItem[@name="GLAccounts"]');
        Assert.AreEqual(10, LibraryReportDataset.RowCount(), 'Created GL Accounts should be exported');
        // [THEN] The only Dimension1 exported is the one of the entry (blank)
        LibraryReportDataset.SetXmlNodeList('DataItem[@name="Dimension1"]');
        Assert.AreEqual(1, LibraryReportDataset.RowCount(), 'There should be 1 "Global dimension 1" exported, the blank dimension');
        LibraryReportDataset.GetNextRow();
        LibraryReportDataset.FindCurrentRowValue('Dim1Code', Variant);
        ReportValue := Variant;
        Assert.AreEqual('', ReportValue, 'The exported dimension should be the blank dimension');
        // [THEN] The only Dimension2 exported is the one defined on the entry
        LibraryReportDataset.SetXmlNodeList('DataItem[@name="Dimension2"]');
        Assert.AreEqual(1, LibraryReportDataset.RowCount(), 'There should be 1 "Global dimension 2" exported');
        LibraryReportDataset.GetNextRow();
        LibraryReportDataset.FindCurrentRowValue('Dim2Code', Variant);
        ReportValue := Variant;
        Assert.AreEqual(DimensionValue.Code, ReportValue, 'The exported dimension should be the dimension in the GLEntry');
    end;

    [Test]
    [HandlerFunctions('EXRConsolidatedTrialBalanceHandler')]
    procedure ConsolidatedTrialBalanceShouldErrorWithNoBusinessUnits()
    var
        GLAccount: Record "G/L Account";
        Variant: Variant;
        RequestPageXml: Text;
    begin
        // [SCENARIO 544098] Running Consolidation Trial Balance should fail when there are no business units configured.
        // [GIVEN] A company without business units
        Initialize();
        CreateSampleGLAccounts(10, GLAccount);
        Commit();
        // [WHEN] Running the Consolidation Trial Balance report
        RequestPageXml := Report.RunRequestPage(Report::"EXR Consolidated Trial Balance", RequestPageXml);
        // [THEN] It should fail and not produce a corrupt Excel file.
        asserterror LibraryReportDataset.RunReportAndLoad(Report::"EXR Consolidated Trial Balance", Variant, RequestPageXml);
    end;

    [Test]
    procedure QueryPathProducesCorrectAmounts()
    var
        GLAccount: Record "G/L Account";
        TempDimensionValue: Record "Dimension Value" temporary;
        TempTrialBalanceData: Record "EXR Trial Balance Buffer";
        TrialBalance: Codeunit "Trial Balance";
        PostingAccount: Code[20];
        BeforePeriodAmount: Decimal;
        InPeriodAmount: Decimal;
    begin
        // [SCENARIO] The query path computes correct Starting Balance, Net Change, and Balance for a posting account.
        // [GIVEN] A posting account with entries before and within the date range
        Initialize();
        CreateGLAccount(GLAccount);
        PostingAccount := GLAccount."No.";
        BeforePeriodAmount := 1000;
        InPeriodAmount := 250;
        CreateGLEntryWithAmount(PostingAccount, '', '', '', DMY2Date(15, 1, Date2DMY(WorkDate(), 3) - 1), BeforePeriodAmount);
        CreateGLEntryWithAmount(PostingAccount, '', '', '', DMY2Date(15, 6, Date2DMY(WorkDate(), 3)), InPeriodAmount);

        // [WHEN] Running the query-based trial balance for the current year
        GLAccount.SetRange("No.", PostingAccount);
        GLAccount.SetRange("Date Filter", DMY2Date(1, 1, Date2DMY(WorkDate(), 3)), DMY2Date(31, 12, Date2DMY(WorkDate(), 3)));
        TrialBalance.ConfigureTrialBalance(false, false);
        TrialBalance.InsertTrialBalanceReportData(GLAccount, TempDimensionValue, TempDimensionValue, TempTrialBalanceData);

        // [THEN] The buffer has correct amounts
        TempTrialBalanceData.SetRange("G/L Account No.", PostingAccount);
        Assert.IsTrue(TempTrialBalanceData.FindFirst(), 'Buffer record should exist for the posting account');
        Assert.AreEqual(BeforePeriodAmount, TempTrialBalanceData."Starting Balance", 'Starting Balance should equal the entry before the period');
        Assert.AreEqual(InPeriodAmount, TempTrialBalanceData."Net Change", 'Net Change should equal the entry within the period');
        Assert.AreEqual(BeforePeriodAmount + InPeriodAmount, TempTrialBalanceData.Balance, 'Balance should equal Starting Balance + Net Change');
    end;

    [Test]
    procedure GrossDebitAndCreditTurnoverReportedForEachAccount()
    var
        GLAccount: Record "G/L Account";
        TempDimensionValue: Record "Dimension Value" temporary;
        TempTrialBalanceData: Record "EXR Trial Balance Buffer";
        TrialBalance: Codeunit "Trial Balance";
        PostingAccount: Code[20];
        DebitAmount: Decimal;
        CreditAmount: Decimal;
    begin
        // [SCENARIO] The query path produces gross debit and credit turnover, not netted amounts.
        // [GIVEN] A posting account with both debit and credit entries in the same period
        Initialize();
        CreateGLAccount(GLAccount);
        PostingAccount := GLAccount."No.";
        DebitAmount := 5000;
        CreditAmount := -8000;
        CreateGLEntryWithAmount(PostingAccount, '', '', '', DMY2Date(1, 3, Date2DMY(WorkDate(), 3)), DebitAmount);
        CreateGLEntryWithAmount(PostingAccount, '', '', '', DMY2Date(15, 3, Date2DMY(WorkDate(), 3)), CreditAmount);

        // [WHEN] Running the query-based trial balance for the current year
        GLAccount.SetRange("No.", PostingAccount);
        GLAccount.SetRange("Date Filter", DMY2Date(1, 1, Date2DMY(WorkDate(), 3)), DMY2Date(31, 12, Date2DMY(WorkDate(), 3)));
        TrialBalance.ConfigureTrialBalance(false, false);
        TrialBalance.InsertTrialBalanceReportData(GLAccount, TempDimensionValue, TempDimensionValue, TempTrialBalanceData);

        // [THEN] The buffer has gross debit and credit amounts, not netted
        TempTrialBalanceData.SetRange("G/L Account No.", PostingAccount);
        Assert.IsTrue(TempTrialBalanceData.FindFirst(), 'Buffer record should exist for the posting account');
        Assert.AreEqual(DebitAmount + CreditAmount, TempTrialBalanceData."Net Change", 'Net Change should be the algebraic sum');
        Assert.AreEqual(DebitAmount, TempTrialBalanceData."Net Change (Debit)", 'Net Change (Debit) should be the gross debit amount');
        Assert.AreEqual(-CreditAmount, TempTrialBalanceData."Net Change (Credit)", 'Net Change (Credit) should be the gross credit amount');
    end;

    [Test]
    procedure QueryPathComputesEndTotalAndTotalAccounts()
    var
        PostingAccount1, PostingAccount2, EndTotalAccount, TotalAccount, GLAccount : Record "G/L Account";
        Dimension: Record Dimension;
        DimensionValue1, DimensionValue2 : Record "Dimension Value";
        TempDimension1Values, TempDimension2Values : Record "Dimension Value" temporary;
        TempTrialBalanceData: Record "EXR Trial Balance Buffer";
        TrialBalance: Codeunit "Trial Balance";
        Amount1Dim1, Amount2Dim1, Amount1Dim2 : Decimal;
    begin
        // [SCENARIO] End-Total and Total accounts aggregate per-dimension combination from their posting children.
        // [GIVEN] Two posting accounts, an End-Total, and a Total account in the same range, with entries across two dimension values
        Initialize();

        // Create the CoA: Posting1, Posting2, End-Total (totaling Posting1..Posting2), Total (same totaling)
        CreateGLAccount(PostingAccount1);
        CreateGLAccount(PostingAccount2);
        CreateGLAccount(EndTotalAccount, Enum::"G/L Account Type"::"End-Total", PostingAccount1."No." + '..' + PostingAccount2."No.");
        CreateGLAccount(TotalAccount, Enum::"G/L Account Type"::Total, PostingAccount1."No." + '..' + PostingAccount2."No.");

        // Create dimension values for Dim2
        LibraryERM.CreateDimension(Dimension);
        LibraryERM.CreateDimensionValue(DimensionValue1, Dimension.Code);
        DimensionValue1."Global Dimension No." := 2;
        DimensionValue1.Modify();
        LibraryERM.CreateDimensionValue(DimensionValue2, Dimension.Code);
        DimensionValue2."Global Dimension No." := 2;
        DimensionValue2.Modify();

        // Post entries: Account1 with Dim2=Value1, Account2 with Dim2=Value1, Account1 with Dim2=Value2
        Amount1Dim1 := 500;
        Amount2Dim1 := 300;
        Amount1Dim2 := 200;
        CreateGLEntryWithAmount(PostingAccount1."No.", '', DimensionValue1.Code, '', WorkDate(), Amount1Dim1);
        CreateGLEntryWithAmount(PostingAccount2."No.", '', DimensionValue1.Code, '', WorkDate(), Amount2Dim1);
        CreateGLEntryWithAmount(PostingAccount1."No.", '', DimensionValue2.Code, '', WorkDate(), Amount1Dim2);

        // [WHEN] Running the trial balance for the current year
        GLAccount.SetRange("Date Filter", DMY2Date(1, 1, Date2DMY(WorkDate(), 3)), DMY2Date(31, 12, Date2DMY(WorkDate(), 3)));
        TrialBalance.ConfigureTrialBalance(false, false);
        TrialBalance.InsertTrialBalanceReportData(GLAccount, TempDimension1Values, TempDimension2Values, TempTrialBalanceData);

        // [THEN] End-Total has per-dimension rows with correct sums
        TempTrialBalanceData.Reset();
        TempTrialBalanceData.SetRange("G/L Account No.", EndTotalAccount."No.");
        Assert.AreEqual(2, TempTrialBalanceData.Count(), 'End-Total should have 2 rows (one per Dim2 value)');

        TempTrialBalanceData.SetRange("Dimension 2 Code", DimensionValue1.Code);
        TempTrialBalanceData.FindFirst();
        Assert.AreEqual(Amount1Dim1 + Amount2Dim1, TempTrialBalanceData.Balance, 'End-Total Dim2=Value1 should sum both posting accounts');

        TempTrialBalanceData.SetRange("Dimension 2 Code", DimensionValue2.Code);
        TempTrialBalanceData.FindFirst();
        Assert.AreEqual(Amount1Dim2, TempTrialBalanceData.Balance, 'End-Total Dim2=Value2 should have only Account1 amount');

        // [THEN] Total account has identical per-dimension rows
        TempTrialBalanceData.Reset();
        TempTrialBalanceData.SetRange("G/L Account No.", TotalAccount."No.");
        Assert.AreEqual(2, TempTrialBalanceData.Count(), 'Total should have 2 rows (one per Dim2 value)');

        TempTrialBalanceData.SetRange("Dimension 2 Code", DimensionValue1.Code);
        TempTrialBalanceData.FindFirst();
        Assert.AreEqual(Amount1Dim1 + Amount2Dim1, TempTrialBalanceData.Balance, 'Total Dim2=Value1 should sum both posting accounts');
    end;

    [Test]
    procedure QueryPathDoesNotDoubleCountNestedTotals()
    var
        GLAccount: Record "G/L Account";
        TempDimension1Values, TempDimension2Values : Record "Dimension Value" temporary;
        TempTrialBalanceData: Record "EXR Trial Balance Buffer";
        TrialBalance: Codeunit "Trial Balance";
        PostingAccountNo, ChildTotalNo, ParentTotalNo : Code[20];
        EntryAmount: Decimal;
    begin
        // [SCENARIO] A parent End-Total whose Totaling range contains a nested child End-Total must not double-count the child's amounts.
        // [GIVEN] A posting account (10000), a child End-Total (20000) totaling the posting account,
        //         and a parent End-Total (30000) whose range 10000..29999 spans BOTH the posting account and the child End-Total's number.
        // The total accounts are processed in No. order, so the child (20000) is inserted into the buffer before the parent (30000) is computed.
        Initialize();
        PostingAccountNo := CreateGLAccountWithNo('10000', Enum::"G/L Account Type"::Posting, '');
        ChildTotalNo := CreateGLAccountWithNo('20000', Enum::"G/L Account Type"::"End-Total", '10000..19999');
        ParentTotalNo := CreateGLAccountWithNo('30000', Enum::"G/L Account Type"::"End-Total", '10000..29999');

        // [GIVEN] A single entry posted to the posting account
        EntryAmount := 1000;
        CreateGLEntryWithAmount(PostingAccountNo, '', '', '', WorkDate(), EntryAmount);

        // [WHEN] Running the query-based trial balance for the current year
        GLAccount.SetRange("Date Filter", DMY2Date(1, 1, Date2DMY(WorkDate(), 3)), DMY2Date(31, 12, Date2DMY(WorkDate(), 3)));
        TrialBalance.ConfigureTrialBalance(false, false);
        TrialBalance.InsertTrialBalanceReportData(GLAccount, TempDimension1Values, TempDimension2Values, TempTrialBalanceData);

        // [THEN] The child End-Total equals the entry amount (the posting account counted once)
        TempTrialBalanceData.Reset();
        TempTrialBalanceData.SetRange("G/L Account No.", ChildTotalNo);
        TempTrialBalanceData.FindFirst();
        Assert.AreEqual(EntryAmount, TempTrialBalanceData.Balance, 'Child End-Total should sum the posting account once');

        // [THEN] The parent End-Total ALSO equals the entry amount, not twice:
        // its Totaling range includes the child End-Total's already-inserted buffer row, which must not be re-summed.
        TempTrialBalanceData.Reset();
        TempTrialBalanceData.SetRange("G/L Account No.", ParentTotalNo);
        TempTrialBalanceData.FindFirst();
        Assert.AreEqual(EntryAmount, TempTrialBalanceData.Balance, 'Parent End-Total must not double-count the nested child End-Total');
    end;

    [Test]
    procedure QueryPathPopulatesBudgetFields()
    var
        GLAccount: Record "G/L Account";
        GLBudgetName: Record "G/L Budget Name";
        GLBudgetEntry: Record "G/L Budget Entry";
        TempDimension1Values, TempDimension2Values : Record "Dimension Value" temporary;
        TempTrialBalanceData: Record "EXR Trial Balance Buffer";
        TrialBalance: Codeunit "Trial Balance";
        PostingAccount: Code[20];
        EntryAmount, BudgetInPeriod, BudgetBeforePeriod : Decimal;
        PeriodStart, PeriodEnd : Date;
    begin
        // [SCENARIO] The query path populates Budget (Net) and Budget (Bal. at Date) fields.
        // [GIVEN] A posting account with GL entries and budget entries
        Initialize();
        LibraryERM.CreateGLAccount(GLAccount);
        PostingAccount := GLAccount."No.";
        PeriodStart := DMY2Date(1, 1, Date2DMY(WorkDate(), 3));
        PeriodEnd := DMY2Date(31, 12, Date2DMY(WorkDate(), 3));

        EntryAmount := 1000;
        CreateGLEntryWithAmount(PostingAccount, '', '', '', DMY2Date(15, 6, Date2DMY(WorkDate(), 3)), EntryAmount);

        LibraryERM.CreateGLBudgetName(GLBudgetName);
        BudgetBeforePeriod := 400;
        BudgetInPeriod := 600;
        LibraryERM.CreateGLBudgetEntry(GLBudgetEntry, PeriodStart - 30, PostingAccount, GLBudgetName.Name);
        GLBudgetEntry.Validate(Amount, BudgetBeforePeriod);
        GLBudgetEntry.Modify();
        LibraryERM.CreateGLBudgetEntry(GLBudgetEntry, DMY2Date(15, 6, Date2DMY(WorkDate(), 3)), PostingAccount, GLBudgetName.Name);
        GLBudgetEntry.Validate(Amount, BudgetInPeriod);
        GLBudgetEntry.Modify();

        // [WHEN] Running with budget data included
        GLAccount.SetRange("No.", PostingAccount);
        GLAccount.SetRange("Date Filter", PeriodStart, PeriodEnd);
        TrialBalance.ConfigureTrialBalance(false, true);
        TrialBalance.InsertTrialBalanceReportData(GLAccount, TempDimension1Values, TempDimension2Values, TempTrialBalanceData);

        // [THEN] Budget fields are populated
        TempTrialBalanceData.SetRange("G/L Account No.", PostingAccount);
        Assert.IsTrue(TempTrialBalanceData.FindFirst(), 'Buffer record should exist');
        Assert.AreEqual(BudgetInPeriod, TempTrialBalanceData."Budget (Net)", 'Budget (Net) should be the budget entry within the period');
        Assert.AreEqual(BudgetBeforePeriod + BudgetInPeriod, TempTrialBalanceData."Budget (Bal. at Date)", 'Budget (Bal. at Date) should be cumulative up to period end');
    end;

    [Test]
    procedure ConsolidatedQueryPathBreaksDownByBusinessUnit()
    var
        GLAccount: Record "G/L Account";
        BusinessUnit1, BusinessUnit2 : Record "Business Unit";
        TempDimension1Values, TempDimension2Values : Record "Dimension Value" temporary;
        TempTrialBalanceData: Record "EXR Trial Balance Buffer";
        TrialBalance: Codeunit "Trial Balance";
        PostingAccount: Code[20];
        AmountBU1, AmountBU2 : Decimal;
    begin
        // [SCENARIO] The consolidated trial balance query path produces separate rows per Business Unit.
        // [GIVEN] A posting account with entries for two different Business Units
        Initialize();
        LibraryERM.CreateGLAccount(GLAccount);
        PostingAccount := GLAccount."No.";
        LibraryERM.CreateBusinessUnit(BusinessUnit1);
        LibraryERM.CreateBusinessUnit(BusinessUnit2);

        AmountBU1 := 750;
        AmountBU2 := 320;
        CreateGLEntryWithAmount(PostingAccount, '', '', BusinessUnit1.Code, WorkDate(), AmountBU1);
        CreateGLEntryWithAmount(PostingAccount, '', '', BusinessUnit2.Code, WorkDate(), AmountBU2);

        // [WHEN] Running with BU breakdown
        GLAccount.SetRange("No.", PostingAccount);
        GLAccount.SetRange("Date Filter", DMY2Date(1, 1, Date2DMY(WorkDate(), 3)), DMY2Date(31, 12, Date2DMY(WorkDate(), 3)));
        TrialBalance.ConfigureTrialBalance(true, false);
        TrialBalance.InsertTrialBalanceReportData(GLAccount, TempDimension1Values, TempDimension2Values, TempTrialBalanceData);

        // [THEN] Two buffer records exist, one per BU, with correct amounts
        TempTrialBalanceData.SetRange("G/L Account No.", PostingAccount);
        Assert.AreEqual(2, TempTrialBalanceData.Count(), 'Should have one row per Business Unit');

        TempTrialBalanceData.SetRange("Business Unit Code", BusinessUnit1.Code);
        TempTrialBalanceData.FindFirst();
        Assert.AreEqual(AmountBU1, TempTrialBalanceData.Balance, 'BU1 balance should match its entries');

        TempTrialBalanceData.SetRange("Business Unit Code", BusinessUnit2.Code);
        TempTrialBalanceData.FindFirst();
        Assert.AreEqual(AmountBU2, TempTrialBalanceData.Balance, 'BU2 balance should match its entries');
    end;

    [Test]
    procedure QueryPathRespectsAccountNoFilter()
    var
        GLAccount1, GLAccount2, GLAccount3, GLAccount : Record "G/L Account";
        TempDimension1Values, TempDimension2Values : Record "Dimension Value" temporary;
        TempTrialBalanceData: Record "EXR Trial Balance Buffer";
        TrialBalance: Codeunit "Trial Balance";
    begin
        // [SCENARIO] The query path only returns data for accounts matching the No. filter.
        // [GIVEN] Three accounts with entries, but the filter selects only one
        Initialize();
        LibraryERM.CreateGLAccount(GLAccount1);
        LibraryERM.CreateGLAccount(GLAccount2);
        LibraryERM.CreateGLAccount(GLAccount3);
        CreateGLEntryWithAmount(GLAccount1."No.", '', '', '', WorkDate(), 100);
        CreateGLEntryWithAmount(GLAccount2."No.", '', '', '', WorkDate(), 200);
        CreateGLEntryWithAmount(GLAccount3."No.", '', '', '', WorkDate(), 300);

        // [WHEN] Running with a filter on the second account only
        GLAccount.SetRange("No.", GLAccount2."No.");
        GLAccount.SetRange("Date Filter", DMY2Date(1, 1, Date2DMY(WorkDate(), 3)), DMY2Date(31, 12, Date2DMY(WorkDate(), 3)));
        TrialBalance.ConfigureTrialBalance(false, false);
        TrialBalance.InsertTrialBalanceReportData(GLAccount, TempDimension1Values, TempDimension2Values, TempTrialBalanceData);

        // [THEN] Only the filtered account appears in the buffer
        Assert.AreEqual(1, TempTrialBalanceData.Count(), 'Only one account should be in the buffer');
        TempTrialBalanceData.FindFirst();
        Assert.AreEqual(GLAccount2."No.", TempTrialBalanceData."G/L Account No.", 'The filtered account should be the one returned');
        Assert.AreEqual(200, TempTrialBalanceData.Balance, 'Amount should match the filtered account entry');
    end;

    [Test]
    procedure QueryPathIncludesAccountsThatNetToZero()
    var
        GLAccount: Record "G/L Account";
        TempDimension1Values, TempDimension2Values : Record "Dimension Value" temporary;
        TempTrialBalanceData: Record "EXR Trial Balance Buffer";
        TrialBalance: Codeunit "Trial Balance";
        ZeroAccount, NonZeroAccount : Code[20];
        GrossAmount: Decimal;
    begin
        // [SCENARIO] Accounts that have entries are included even when they net to zero. The query only returns
        // accounts with activity, so a zero net change still represents real (offsetting) turnover worth showing.
        // [GIVEN] One account with cancelling entries (net zero, gross turnover) and another with a non-zero balance
        Initialize();
        LibraryERM.CreateGLAccount(GLAccount);
        ZeroAccount := GLAccount."No.";
        LibraryERM.CreateGLAccount(GLAccount);
        NonZeroAccount := GLAccount."No.";

        GrossAmount := 500;
        CreateGLEntryWithAmount(ZeroAccount, '', '', '', WorkDate(), GrossAmount);
        CreateGLEntryWithAmount(ZeroAccount, '', '', '', WorkDate(), -GrossAmount);
        CreateGLEntryWithAmount(NonZeroAccount, '', '', '', WorkDate(), 100);

        // [WHEN] Running the trial balance
        GLAccount.SetFilter("No.", '%1|%2', ZeroAccount, NonZeroAccount);
        GLAccount.SetRange("Date Filter", DMY2Date(1, 1, Date2DMY(WorkDate(), 3)), DMY2Date(31, 12, Date2DMY(WorkDate(), 3)));
        TrialBalance.ConfigureTrialBalance(false, false);
        TrialBalance.InsertTrialBalanceReportData(GLAccount, TempDimension1Values, TempDimension2Values, TempTrialBalanceData);

        // [THEN] Both accounts are in the buffer
        Assert.AreEqual(2, TempTrialBalanceData.Count(), 'Both accounts with entries should be in the buffer');
        // [THEN] The net-zero account is present with zero net change and balance, but its gross turnover is reported
        TempTrialBalanceData.SetRange("G/L Account No.", ZeroAccount);
        Assert.IsTrue(TempTrialBalanceData.FindFirst(), 'The net-zero account should be included');
        Assert.AreEqual(0, TempTrialBalanceData."Net Change", 'Net Change should be zero');
        Assert.AreEqual(0, TempTrialBalanceData.Balance, 'Balance should be zero');
        Assert.AreEqual(GrossAmount, TempTrialBalanceData."Net Change (Debit)", 'Gross debit turnover should be reported');
        Assert.AreEqual(GrossAmount, TempTrialBalanceData."Net Change (Credit)", 'Gross credit turnover should be reported');
    end;

    [Test]
    procedure QueryPathReportsCorrectDebitCreditSplitsForZeroEndBalance()
    var
        GLAccount, KeptAccount : Record "G/L Account";
        TempDimension1Values, TempDimension2Values : Record "Dimension Value" temporary;
        TempTrialBalanceData: Record "EXR Trial Balance Buffer";
        TrialBalance: Codeunit "Trial Balance";
        OpeningDebit: Decimal;
        PriorYear: Integer;
    begin
        // [SCENARIO] A combination that nets to zero at the end date but has period activity keeps correct debit/credit
        // splits: the first pass inserts it (carrying the end-date totals) so the second pass can subtract the opening.
        Initialize();
        PriorYear := Date2DMY(WorkDate(), 3) - 1;
        OpeningDebit := 1000;

        // [GIVEN] An account whose opening debit is fully reversed by a credit within the period (net-zero end, period activity)
        CreateGLAccount(KeptAccount);
        CreateGLEntryWithAmount(KeptAccount."No.", '', '', '', DMY2Date(15, 6, PriorYear), OpeningDebit);
        CreateGLEntryWithAmount(KeptAccount."No.", '', '', '', DMY2Date(15, 6, Date2DMY(WorkDate(), 3)), -OpeningDebit);

        // [WHEN] Running the query-based trial balance for the current year
        GLAccount.SetRange("Date Filter", DMY2Date(1, 1, Date2DMY(WorkDate(), 3)), DMY2Date(31, 12, Date2DMY(WorkDate(), 3)));
        TrialBalance.ConfigureTrialBalance(false, false);
        TrialBalance.InsertTrialBalanceReportData(GLAccount, TempDimension1Values, TempDimension2Values, TempTrialBalanceData);

        // [THEN] The combination is present with correct net AND gross debit/credit columns
        TempTrialBalanceData.SetRange("G/L Account No.", KeptAccount."No.");
        Assert.IsTrue(TempTrialBalanceData.FindFirst(), 'Buffer record should exist for the net-zero-at-end combination');
        Assert.AreEqual(OpeningDebit, TempTrialBalanceData."Starting Balance", 'Starting Balance should equal the opening debit');
        Assert.AreEqual(-OpeningDebit, TempTrialBalanceData."Net Change", 'Net Change should reverse the opening');
        Assert.AreEqual(0, TempTrialBalanceData.Balance, 'Balance should net to zero at the end date');
        Assert.AreEqual(OpeningDebit, TempTrialBalanceData."Starting Balance (Debit)", 'Opening debit split');
        Assert.AreEqual(0, TempTrialBalanceData."Net Change (Debit)", 'No period debit turnover');
        Assert.AreEqual(OpeningDebit, TempTrialBalanceData."Net Change (Credit)", 'Period credit turnover equals the reversal');
        Assert.AreEqual(OpeningDebit, TempTrialBalanceData."Balance (Debit)", 'Cumulative debit at the end date');
        Assert.AreEqual(OpeningDebit, TempTrialBalanceData."Balance (Credit)", 'Cumulative credit at the end date');
    end;

    [Test]
    procedure QueryPathStartingBalanceIncludesClosingDateEntries()
    var
        GLAccount: Record "G/L Account";
        TempDimensionValue: Record "Dimension Value" temporary;
        TempTrialBalanceData: Record "EXR Trial Balance Buffer";
        TrialBalance: Codeunit "Trial Balance";
        PostingAccount: Code[20];
        ActivityAmount: Decimal;
        PriorYear: Integer;
    begin
        // [SCENARIO] Starting Balance includes closing date entries from the prior fiscal year, emulating what "Close Income Statement" produces.
        // [GIVEN] A posting account with activity during the prior year
        Initialize();
        CreateGLAccount(GLAccount);
        PostingAccount := GLAccount."No.";
        PriorYear := Date2DMY(WorkDate(), 3) - 1;
        ActivityAmount := 5000;
        CreateGLEntryWithAmount(PostingAccount, '', '', '', DMY2Date(15, 6, PriorYear), ActivityAmount);
        // [GIVEN] A closing entry on ClosingDate(31/12) that zeroes out the account (emulates Close Income Statement)
        CreateGLEntryWithAmount(PostingAccount, '', '', '', ClosingDate(DMY2Date(31, 12, PriorYear)), -ActivityAmount);
        // [GIVEN] An entry on the first day of the current year so the old FindFirst logic derives cutoff ..31/12 (normal date), which misses C31/12
        CreateGLEntryWithAmount(PostingAccount, '', '', '', DMY2Date(1, 1, Date2DMY(WorkDate(), 3)), 100);

        // [WHEN] Running the trial balance for the current year
        GLAccount.SetRange("No.", PostingAccount);
        GLAccount.SetRange("Date Filter", DMY2Date(1, 1, Date2DMY(WorkDate(), 3)), DMY2Date(31, 12, Date2DMY(WorkDate(), 3)));
        TrialBalance.ConfigureTrialBalance(false, false);
        TrialBalance.InsertTrialBalanceReportData(GLAccount, TempDimensionValue, TempDimensionValue, TempTrialBalanceData);

        // [THEN] Starting Balance is zero because the closing entry zeroed out the account
        TempTrialBalanceData.SetRange("G/L Account No.", PostingAccount);
        TempTrialBalanceData.FindFirst();
        Assert.AreEqual(0, TempTrialBalanceData."Starting Balance", 'Starting Balance should be zero after closing entries')
    end;

    [Test]
    procedure QueryPathSupportsClosingDateAsStartingDate()
    var
        GLAccount: Record "G/L Account";
        TempDimensionValue: Record "Dimension Value" temporary;
        TempTrialBalanceData: Record "EXR Trial Balance Buffer";
        TrialBalance: Codeunit "Trial Balance";
        PostingAccount: Code[20];
        PriorYearActivity, ClosingAmount, CurrentYearActivity : Decimal;
        PriorYear, CurrentYear : Integer;
    begin
        // [SCENARIO 638353] The query path supports a closing date as the starting date instead of crashing,
        // and includes that day's closing entries in the period rather than the opening balance.
        // [GIVEN] A posting account with prior-year activity, a year-end closing entry, and current-year activity
        Initialize();
        CreateGLAccount(GLAccount);
        PostingAccount := GLAccount."No.";
        CurrentYear := Date2DMY(WorkDate(), 3);
        PriorYear := CurrentYear - 1;
        PriorYearActivity := 5000;
        ClosingAmount := -2000;
        CurrentYearActivity := 300;
        CreateGLEntryWithAmount(PostingAccount, '', '', '', DMY2Date(15, 6, PriorYear), PriorYearActivity);
        CreateGLEntryWithAmount(PostingAccount, '', '', '', ClosingDate(DMY2Date(31, 12, PriorYear)), ClosingAmount);
        CreateGLEntryWithAmount(PostingAccount, '', '', '', DMY2Date(15, 6, CurrentYear), CurrentYearActivity);

        // [WHEN] Running the trial balance with the starting date set to the prior year's closing date
        GLAccount.SetRange("No.", PostingAccount);
        GLAccount.SetRange("Date Filter", ClosingDate(DMY2Date(31, 12, PriorYear)), DMY2Date(31, 12, CurrentYear));
        TrialBalance.ConfigureTrialBalance(false, false);
        TrialBalance.InsertTrialBalanceReportData(GLAccount, TempDimensionValue, TempDimensionValue, TempTrialBalanceData);

        // [THEN] The opening balance holds only the activity strictly before the closing date
        TempTrialBalanceData.SetRange("G/L Account No.", PostingAccount);
        Assert.IsTrue(TempTrialBalanceData.FindFirst(), 'Buffer record should exist for the posting account');
        Assert.AreEqual(PriorYearActivity, TempTrialBalanceData."Starting Balance", 'Starting Balance should exclude the closing-date entry');
        // [THEN] The closing-date entry falls inside the reported period together with current-year activity
        Assert.AreEqual(ClosingAmount + CurrentYearActivity, TempTrialBalanceData."Net Change", 'Net Change should include the closing-date entry');
        Assert.AreEqual(PriorYearActivity + ClosingAmount + CurrentYearActivity, TempTrialBalanceData.Balance, 'Balance should equal Starting Balance + Net Change');
    end;

    [Test]
    procedure QueryPathRespectsGlobalDimension1Filter()
    var
        GLAccount: Record "G/L Account";
        Dimension: Record Dimension;
        DimensionValue1, DimensionValue2 : Record "Dimension Value";
        TempDimension1Values, TempDimension2Values : Record "Dimension Value" temporary;
        TempTrialBalanceData: Record "EXR Trial Balance Buffer";
        TrialBalance: Codeunit "Trial Balance";
        PostingAccount: Code[20];
        MatchingAmount, OtherAmount : Decimal;
    begin
        // [FEATURE] [Trial Balance] [Dimensions] [AI test 0.4]
        // [SCENARIO 647661] The query path only returns data for entries matching the Global Dimension 1 Filter.
        // [GIVEN] A posting account with entries under two different Global Dimension 1 values
        Initialize();
        CreateGLAccount(GLAccount);
        PostingAccount := GLAccount."No.";
        MatchingAmount := LibraryRandom.RandDecInRange(100, 10000, 2);
        OtherAmount := LibraryRandom.RandDecInRange(100, 10000, 2);
        CreateGlobalDimensionValue(Dimension, DimensionValue1, 1);
        CreateGlobalDimensionValue(Dimension, DimensionValue2, 1);
        CreateGLEntryWithAmount(PostingAccount, DimensionValue1.Code, '', '', WorkDate(), MatchingAmount);
        CreateGLEntryWithAmount(PostingAccount, DimensionValue2.Code, '', '', WorkDate(), OtherAmount);

        // [WHEN] Running the query-based trial balance filtered on the first Global Dimension 1 value
        ApplyCurrentYearFilter(GLAccount, PostingAccount);
        GLAccount.SetFilter("Global Dimension 1 Filter", DimensionValue1.Code);
        TrialBalance.ConfigureTrialBalance(false, false);
        TrialBalance.InsertTrialBalanceReportData(GLAccount, TempDimension1Values, TempDimension2Values, TempTrialBalanceData);

        // [THEN] Only the combination matching the Global Dimension 1 Filter is returned
        Assert.AreEqual(1, TempTrialBalanceData.Count(), 'Only the filtered Global Dimension 1 combination should be in the buffer');
        TempTrialBalanceData.FindFirst();
        Assert.AreEqual(DimensionValue1.Code, TempTrialBalanceData."Dimension 1 Code", 'The filtered dimension value should be the one returned');
        Assert.AreEqual(MatchingAmount, TempTrialBalanceData.Balance, 'Balance should match only the filtered dimension entry');
    end;

    [Test]
    procedure QueryPathRespectsGlobalDimension2Filter()
    var
        GLAccount: Record "G/L Account";
        Dimension: Record Dimension;
        DimensionValue1, DimensionValue2 : Record "Dimension Value";
        TempDimension1Values, TempDimension2Values : Record "Dimension Value" temporary;
        TempTrialBalanceData: Record "EXR Trial Balance Buffer";
        TrialBalance: Codeunit "Trial Balance";
        PostingAccount: Code[20];
        MatchingAmount, OtherAmount : Decimal;
    begin
        // [FEATURE] [Trial Balance] [Dimensions] [AI test 0.4]
        // [SCENARIO 647661] The query path only returns data for entries matching the Global Dimension 2 Filter.
        // [GIVEN] A posting account with entries under two different Global Dimension 2 values
        Initialize();
        CreateGLAccount(GLAccount);
        PostingAccount := GLAccount."No.";
        MatchingAmount := LibraryRandom.RandDecInRange(100, 10000, 2);
        OtherAmount := LibraryRandom.RandDecInRange(100, 10000, 2);
        CreateGlobalDimensionValue(Dimension, DimensionValue1, 2);
        CreateGlobalDimensionValue(Dimension, DimensionValue2, 2);
        CreateGLEntryWithAmount(PostingAccount, '', DimensionValue1.Code, '', WorkDate(), MatchingAmount);
        CreateGLEntryWithAmount(PostingAccount, '', DimensionValue2.Code, '', WorkDate(), OtherAmount);

        // [WHEN] Running the query-based trial balance filtered on the first Global Dimension 2 value
        ApplyCurrentYearFilter(GLAccount, PostingAccount);
        GLAccount.SetFilter("Global Dimension 2 Filter", DimensionValue1.Code);
        TrialBalance.ConfigureTrialBalance(false, false);
        TrialBalance.InsertTrialBalanceReportData(GLAccount, TempDimension1Values, TempDimension2Values, TempTrialBalanceData);

        // [THEN] Only the combination matching the Global Dimension 2 Filter is returned
        Assert.AreEqual(1, TempTrialBalanceData.Count(), 'Only the filtered Global Dimension 2 combination should be in the buffer');
        TempTrialBalanceData.FindFirst();
        Assert.AreEqual(DimensionValue1.Code, TempTrialBalanceData."Dimension 2 Code", 'The filtered dimension value should be the one returned');
        Assert.AreEqual(MatchingAmount, TempTrialBalanceData.Balance, 'Balance should match only the filtered dimension entry');
    end;

    [Test]
    procedure QueryPathRespectsCombinedDim1AndDim2Filters()
    var
        GLAccount: Record "G/L Account";
        Dimension1, Dimension2 : Record Dimension;
        Dim1ValueA, Dim1ValueB, Dim2ValueA, Dim2ValueB : Record "Dimension Value";
        TempDimension1Values, TempDimension2Values : Record "Dimension Value" temporary;
        TempTrialBalanceData: Record "EXR Trial Balance Buffer";
        TrialBalance: Codeunit "Trial Balance";
        PostingAccount: Code[20];
        MatchingAmount, OtherAmount1, OtherAmount2 : Decimal;
    begin
        // [FEATURE] [Trial Balance] [Dimensions] [AI test 0.4]
        // [SCENARIO 647661] The query path applies both the Global Dimension 1 and Global Dimension 2 filters together.
        // [GIVEN] A posting account with entries across several Dim1/Dim2 combinations
        Initialize();
        CreateGLAccount(GLAccount);
        PostingAccount := GLAccount."No.";
        MatchingAmount := LibraryRandom.RandDecInRange(100, 10000, 2);
        OtherAmount1 := LibraryRandom.RandDecInRange(100, 10000, 2);
        OtherAmount2 := LibraryRandom.RandDecInRange(100, 10000, 2);
        CreateGlobalDimensionValue(Dimension1, Dim1ValueA, 1);
        CreateGlobalDimensionValue(Dimension1, Dim1ValueB, 1);
        CreateGlobalDimensionValue(Dimension2, Dim2ValueA, 2);
        CreateGlobalDimensionValue(Dimension2, Dim2ValueB, 2);
        CreateGLEntryWithAmount(PostingAccount, Dim1ValueA.Code, Dim2ValueA.Code, '', WorkDate(), MatchingAmount);
        CreateGLEntryWithAmount(PostingAccount, Dim1ValueA.Code, Dim2ValueB.Code, '', WorkDate(), OtherAmount1);
        CreateGLEntryWithAmount(PostingAccount, Dim1ValueB.Code, Dim2ValueA.Code, '', WorkDate(), OtherAmount2);

        // [WHEN] Running the query-based trial balance filtered on Dim1=A and Dim2=A
        ApplyCurrentYearFilter(GLAccount, PostingAccount);
        GLAccount.SetFilter("Global Dimension 1 Filter", Dim1ValueA.Code);
        GLAccount.SetFilter("Global Dimension 2 Filter", Dim2ValueA.Code);
        TrialBalance.ConfigureTrialBalance(false, false);
        TrialBalance.InsertTrialBalanceReportData(GLAccount, TempDimension1Values, TempDimension2Values, TempTrialBalanceData);

        // [THEN] Only the single intersecting combination is returned
        Assert.AreEqual(1, TempTrialBalanceData.Count(), 'Only the combination matching both dimension filters should be in the buffer');
        TempTrialBalanceData.FindFirst();
        Assert.AreEqual(Dim1ValueA.Code, TempTrialBalanceData."Dimension 1 Code", 'Dimension 1 should be the filtered value');
        Assert.AreEqual(Dim2ValueA.Code, TempTrialBalanceData."Dimension 2 Code", 'Dimension 2 should be the filtered value');
        Assert.AreEqual(MatchingAmount, TempTrialBalanceData.Balance, 'Balance should match only the intersecting combination');
    end;

    [Test]
    procedure QueryPathDimensionFilterAppliesToStartingBalance()
    var
        GLAccount: Record "G/L Account";
        Dimension: Record Dimension;
        DimensionValue1, DimensionValue2 : Record "Dimension Value";
        TempDimension1Values, TempDimension2Values : Record "Dimension Value" temporary;
        TempTrialBalanceData: Record "EXR Trial Balance Buffer";
        TrialBalance: Codeunit "Trial Balance";
        PostingAccount: Code[20];
        OpeningAmount, InPeriodAmount, OtherDimOpening : Decimal;
        PriorYear: Integer;
    begin
        // [FEATURE] [Trial Balance] [Dimensions] [AI test 0.4]
        // [SCENARIO 647661] The Global Dimension 1 filter constrains the Starting Balance too, not only the Net Change.
        // [GIVEN] A posting account with opening (prior-year) and in-period entries under two Global Dimension 1 values
        Initialize();
        CreateGLAccount(GLAccount);
        PostingAccount := GLAccount."No.";
        PriorYear := Date2DMY(WorkDate(), 3) - 1;
        OpeningAmount := LibraryRandom.RandDecInRange(1000, 10000, 2);
        InPeriodAmount := LibraryRandom.RandDecInRange(100, 1000, 2);
        OtherDimOpening := LibraryRandom.RandDecInRange(100, 1000, 2);
        CreateGlobalDimensionValue(Dimension, DimensionValue1, 1);
        CreateGlobalDimensionValue(Dimension, DimensionValue2, 1);
        CreateGLEntryWithAmount(PostingAccount, DimensionValue1.Code, '', '', DMY2Date(15, 6, PriorYear), OpeningAmount);
        CreateGLEntryWithAmount(PostingAccount, DimensionValue2.Code, '', '', DMY2Date(15, 6, PriorYear), OtherDimOpening);
        CreateGLEntryWithAmount(PostingAccount, DimensionValue1.Code, '', '', DMY2Date(15, 6, Date2DMY(WorkDate(), 3)), InPeriodAmount);

        // [WHEN] Running the query-based trial balance filtered on the first Global Dimension 1 value
        ApplyCurrentYearFilter(GLAccount, PostingAccount);
        GLAccount.SetFilter("Global Dimension 1 Filter", DimensionValue1.Code);
        TrialBalance.ConfigureTrialBalance(false, false);
        TrialBalance.InsertTrialBalanceReportData(GLAccount, TempDimension1Values, TempDimension2Values, TempTrialBalanceData);

        // [THEN] Only the filtered dimension is present, and its Starting Balance excludes the other dimension's opening
        Assert.AreEqual(1, TempTrialBalanceData.Count(), 'Only the filtered dimension combination should be in the buffer');
        TempTrialBalanceData.FindFirst();
        Assert.AreEqual(DimensionValue1.Code, TempTrialBalanceData."Dimension 1 Code", 'The filtered dimension value should be the one returned');
        Assert.AreEqual(OpeningAmount, TempTrialBalanceData."Starting Balance", 'Starting Balance should only include the filtered dimension opening');
        Assert.AreEqual(InPeriodAmount, TempTrialBalanceData."Net Change", 'Net Change should only include the filtered dimension activity');
        Assert.AreEqual(OpeningAmount + InPeriodAmount, TempTrialBalanceData.Balance, 'Balance should equal Starting Balance + Net Change for the filtered dimension');
    end;

    [Test]
    procedure QueryPathDimensionFilterSupportsFilterExpression()
    var
        GLAccount: Record "G/L Account";
        Dimension: Record Dimension;
        DimensionValue1, DimensionValue2, DimensionValue3 : Record "Dimension Value";
        TempDimension1Values, TempDimension2Values : Record "Dimension Value" temporary;
        TempTrialBalanceData: Record "EXR Trial Balance Buffer";
        TrialBalance: Codeunit "Trial Balance";
        PostingAccount: Code[20];
        ListedAmount1, ListedAmount2, UnlistedAmount : Decimal;
    begin
        // [FEATURE] [Trial Balance] [Dimensions] [AI test 0.4]
        // [SCENARIO 647661] The Global Dimension 1 filter accepts a filter expression (value list) and returns the union.
        // [GIVEN] A posting account with entries under three different Global Dimension 1 values
        Initialize();
        CreateGLAccount(GLAccount);
        PostingAccount := GLAccount."No.";
        ListedAmount1 := LibraryRandom.RandDecInRange(100, 10000, 2);
        ListedAmount2 := LibraryRandom.RandDecInRange(100, 10000, 2);
        UnlistedAmount := LibraryRandom.RandDecInRange(100, 10000, 2);
        CreateGlobalDimensionValue(Dimension, DimensionValue1, 1);
        CreateGlobalDimensionValue(Dimension, DimensionValue2, 1);
        CreateGlobalDimensionValue(Dimension, DimensionValue3, 1);
        CreateGLEntryWithAmount(PostingAccount, DimensionValue1.Code, '', '', WorkDate(), ListedAmount1);
        CreateGLEntryWithAmount(PostingAccount, DimensionValue2.Code, '', '', WorkDate(), ListedAmount2);
        CreateGLEntryWithAmount(PostingAccount, DimensionValue3.Code, '', '', WorkDate(), UnlistedAmount);

        // [WHEN] Running the query-based trial balance filtered on a list of two dimension values
        ApplyCurrentYearFilter(GLAccount, PostingAccount);
        GLAccount.SetFilter("Global Dimension 1 Filter", '%1|%2', DimensionValue1.Code, DimensionValue2.Code);
        TrialBalance.ConfigureTrialBalance(false, false);
        TrialBalance.InsertTrialBalanceReportData(GLAccount, TempDimension1Values, TempDimension2Values, TempTrialBalanceData);

        // [THEN] Only the two listed dimension combinations are returned, the third is excluded
        Assert.AreEqual(2, TempTrialBalanceData.Count(), 'Only the two listed dimension combinations should be in the buffer');
        TempTrialBalanceData.SetRange("Dimension 1 Code", DimensionValue1.Code);
        TempTrialBalanceData.FindFirst();
        Assert.AreEqual(ListedAmount1, TempTrialBalanceData.Balance, 'First listed dimension balance should match');
        TempTrialBalanceData.SetRange("Dimension 1 Code", DimensionValue2.Code);
        TempTrialBalanceData.FindFirst();
        Assert.AreEqual(ListedAmount2, TempTrialBalanceData.Balance, 'Second listed dimension balance should match');
        TempTrialBalanceData.SetRange("Dimension 1 Code", DimensionValue3.Code);
        Assert.IsTrue(TempTrialBalanceData.IsEmpty(), 'The unlisted dimension should be excluded');
    end;

    [Test]
    procedure ConsolidatedQueryPathRespectsDimensionFilters()
    var
        GLAccount: Record "G/L Account";
        BusinessUnit1, BusinessUnit2 : Record "Business Unit";
        Dimension: Record Dimension;
        DimensionValue1, DimensionValue2 : Record "Dimension Value";
        TempDimension1Values, TempDimension2Values : Record "Dimension Value" temporary;
        TempTrialBalanceData: Record "EXR Trial Balance Buffer";
        TrialBalance: Codeunit "Trial Balance";
        PostingAccount: Code[20];
        AmountBU1, AmountBU2, OtherDimAmount : Decimal;
    begin
        // [FEATURE] [Trial Balance] [Dimensions] [Consolidation] [AI test 0.4]
        // [SCENARIO 647661] The consolidated (Business Unit) query path also honors the Global Dimension filters.
        // [GIVEN] A posting account with entries for two Business Units across two Global Dimension 1 values
        Initialize();
        CreateGLAccount(GLAccount);
        PostingAccount := GLAccount."No.";
        LibraryERM.CreateBusinessUnit(BusinessUnit1);
        LibraryERM.CreateBusinessUnit(BusinessUnit2);
        CreateGlobalDimensionValue(Dimension, DimensionValue1, 1);
        CreateGlobalDimensionValue(Dimension, DimensionValue2, 1);
        AmountBU1 := LibraryRandom.RandDecInRange(100, 10000, 2);
        AmountBU2 := LibraryRandom.RandDecInRange(100, 10000, 2);
        OtherDimAmount := LibraryRandom.RandDecInRange(100, 10000, 2);
        CreateGLEntryWithAmount(PostingAccount, DimensionValue1.Code, '', BusinessUnit1.Code, WorkDate(), AmountBU1);
        CreateGLEntryWithAmount(PostingAccount, DimensionValue2.Code, '', BusinessUnit1.Code, WorkDate(), OtherDimAmount);
        CreateGLEntryWithAmount(PostingAccount, DimensionValue1.Code, '', BusinessUnit2.Code, WorkDate(), AmountBU2);

        // [WHEN] Running the consolidated trial balance filtered on the first Global Dimension 1 value
        ApplyCurrentYearFilter(GLAccount, PostingAccount);
        GLAccount.SetFilter("Global Dimension 1 Filter", DimensionValue1.Code);
        TrialBalance.ConfigureTrialBalance(true, false);
        TrialBalance.InsertTrialBalanceReportData(GLAccount, TempDimension1Values, TempDimension2Values, TempTrialBalanceData);

        // [THEN] Only the filtered dimension is returned, split per Business Unit
        TempTrialBalanceData.SetRange("G/L Account No.", PostingAccount);
        Assert.AreEqual(2, TempTrialBalanceData.Count(), 'Only the filtered dimension should remain, one row per Business Unit');

        TempTrialBalanceData.SetRange("Business Unit Code", BusinessUnit1.Code);
        TempTrialBalanceData.FindFirst();
        Assert.AreEqual(DimensionValue1.Code, TempTrialBalanceData."Dimension 1 Code", 'BU1 row should be the filtered dimension');
        Assert.AreEqual(AmountBU1, TempTrialBalanceData.Balance, 'BU1 balance should match only the filtered dimension entry');

        TempTrialBalanceData.SetRange("Business Unit Code", BusinessUnit2.Code);
        TempTrialBalanceData.FindFirst();
        Assert.AreEqual(DimensionValue1.Code, TempTrialBalanceData."Dimension 1 Code", 'BU2 row should be the filtered dimension');
        Assert.AreEqual(AmountBU2, TempTrialBalanceData.Balance, 'BU2 balance should match only the filtered dimension entry');
    end;

    local procedure CreateSampleBusinessUnits(HowMany: Integer)
    var
        BusinessUnit: Record "Business Unit";
    begin
        CreateSampleBusinessUnits(HowMany, BusinessUnit);
    end;

    local procedure CreateSampleBusinessUnits(HowMany: Integer; var BusinessUnit: Record "Business Unit")
    var
        i: Integer;
    begin
        for i := 1 to HowMany do
            LibraryERM.CreateBusinessUnit(BusinessUnit);
    end;

    local procedure CreateSampleGLAccounts(HowMany: Integer)
    var
        GLAccount: Record "G/L Account";
    begin
        CreateSampleGLAccounts(HowMany, GLAccount);
    end;

    local procedure CreateSampleGLAccounts(HowMany: Integer; var GLAccount: Record "G/L Account")
    var
        i: Integer;
    begin
        for i := 1 to HowMany do
            CreateGLAccount(GLAccount);
    end;

    local procedure CreateGLAccount(var GLAccount: Record "G/L Account")
    begin
        CreateGLAccount(GLAccount, Enum::"G/L Account Type"::Posting, '');
    end;

    local procedure CreateGLAccount(var GLAccount: Record "G/L Account"; AccountType: Enum "G/L Account Type"; Totaling: Text)
    begin
        LibraryERM.CreateGLAccount(GLAccount);
        GLAccount."Account Type" := AccountType;
        GLAccount.Totaling := CopyStr(Totaling, 1, 250);
        GLAccount.Modify();
    end;

    local procedure CreateChartOfAccountsWithTotalBlocks(WithNetZeroAccount: Boolean; var ExpectedAccounts: List of [Code[20]])
    var
        GLAccount: Record "G/L Account";
        AccountNos: List of [Code[20]];
        NoOfAccounts: Integer;
        Offset: Integer;
        i: Integer;
    begin
        // Two blocks as set up by Indent Chart of Accounts, in "No." order: Begin-Total, an account with an entry,
        // an account without entries, optionally an account whose entries net to zero, End-Total; then Begin-Total,
        // an account without entries, End-Total. The expected accounts are the first block without its inactive accounts.
        if WithNetZeroAccount then
            Offset := 1;
        NoOfAccounts := 7 + Offset;
        for i := 1 to NoOfAccounts do
            LibraryERM.CreateGLAccount(GLAccount);
        GLAccount.Reset();
        GLAccount.SetLoadFields("No.");
        GLAccount.FindSet();
        repeat
            AccountNos.Add(GLAccount."No.");
        until GLAccount.Next() = 0;
        Assert.AreEqual(NoOfAccounts, AccountNos.Count(), 'Only the accounts of the two blocks should exist');

        SetTotalBlockAccount(AccountNos.Get(1), Enum::"G/L Account Type"::"Begin-Total", '', 0);
        SetTotalBlockAccount(AccountNos.Get(2), Enum::"G/L Account Type"::Posting, '', 1);
        SetTotalBlockAccount(AccountNos.Get(3), Enum::"G/L Account Type"::Posting, '', 1);
        if WithNetZeroAccount then
            SetTotalBlockAccount(AccountNos.Get(4), Enum::"G/L Account Type"::Posting, '', 1);
        SetTotalBlockAccount(AccountNos.Get(4 + Offset), Enum::"G/L Account Type"::"End-Total", AccountNos.Get(1) + '..' + AccountNos.Get(4 + Offset), 0);
        SetTotalBlockAccount(AccountNos.Get(5 + Offset), Enum::"G/L Account Type"::"Begin-Total", '', 0);
        SetTotalBlockAccount(AccountNos.Get(6 + Offset), Enum::"G/L Account Type"::Posting, '', 1);
        SetTotalBlockAccount(AccountNos.Get(7 + Offset), Enum::"G/L Account Type"::"End-Total", AccountNos.Get(5 + Offset) + '..' + AccountNos.Get(7 + Offset), 0);

        CreateGLEntryWithAmount(AccountNos.Get(2), '', '', '', WorkDate(), 100);
        if WithNetZeroAccount then begin
            CreateGLEntryWithAmount(AccountNos.Get(4), '', '', '', WorkDate(), 50);
            CreateGLEntryWithAmount(AccountNos.Get(4), '', '', '', WorkDate(), -50);
        end;

        ExpectedAccounts.Add(AccountNos.Get(1));
        ExpectedAccounts.Add(AccountNos.Get(2));
        ExpectedAccounts.Add(AccountNos.Get(4 + Offset));
    end;

    local procedure SetTotalBlockAccount(AccountNo: Code[20]; AccountType: Enum "G/L Account Type"; Totaling: Text; Indentation: Integer)
    var
        GLAccount: Record "G/L Account";
    begin
        GLAccount.Get(AccountNo);
        GLAccount."Account Type" := AccountType;
        GLAccount.Totaling := CopyStr(Totaling, 1, MaxStrLen(GLAccount.Totaling));
        GLAccount.Indentation := Indentation;
        GLAccount.Modify();
    end;

    local procedure VerifyExportedAccounts(ExportedAccounts: List of [Text]; ExpectedAccounts: List of [Code[20]])
    var
        ExpectedAccountNo: Code[20];
    begin
        Assert.AreEqual(ExpectedAccounts.Count(), ExportedAccounts.Count(), 'Only the block with a net change should be exported');
        foreach ExpectedAccountNo in ExpectedAccounts do
            Assert.IsTrue(ExportedAccounts.Contains(ExpectedAccountNo), StrSubstNo(AccountNotExportedErr, ExpectedAccountNo));
    end;

    local procedure CreateGLAccountWithNo(No: Code[20]; AccountType: Enum "G/L Account Type"; Totaling: Text): Code[20]
    var
        GLAccount: Record "G/L Account";
    begin
        // Insert with an explicit No. so the test controls both the FindSet (No.) ordering of the
        // total accounts and whether one total's number falls inside another total's Totaling range.
        GLAccount.Init();
        GLAccount."No." := No;
        GLAccount.Name := No;
        GLAccount."Account Type" := AccountType;
        GLAccount.Totaling := CopyStr(Totaling, 1, MaxStrLen(GLAccount.Totaling));
        GLAccount.Insert();
        exit(No);
    end;

    local procedure Initialize()
    var
        GLAccount: Record "G/L Account";
        GLEntry: Record "G/L Entry";
        GLBudgetEntry: Record "G/L Budget Entry";
        GLBudgetName: Record "G/L Budget Name";
        Dimension: Record Dimension;
        DimensionValue: Record "Dimension Value";
        BusinessUnit: Record "Business Unit";
    begin
        DimensionValue.DeleteAll();
        Dimension.DeleteAll();
        GLAccount.DeleteAll();
        BusinessUnit.DeleteAll();
        GLEntry.DeleteAll();
        GLBudgetEntry.DeleteAll();
        GLBudgetName.DeleteAll();
        LibraryVariableStorage.Clear();
        if BindSubscription(this) then;
    end;

    local procedure CreateSampleGlobalDimensionAndDimensionValues()
    var
        Dimension: Record Dimension;
        DimensionValue: Record "Dimension Value";
    begin
        CreateSampleGlobalDimensionAndDimensionValues(Dimension, DimensionValue);
    end;

    local procedure CreateSampleGlobalDimensionAndDimensionValues(var Dimension: Record Dimension; var DimensionValue: Record "Dimension Value")
    begin
        LibraryERM.CreateDimension(Dimension);
        LibraryERM.CreateDimensionValue(DimensionValue, Dimension.Code);
        DimensionValue."Global Dimension No." := 1;
        DimensionValue.Modify();
        LibraryERM.CreateDimensionValue(DimensionValue, Dimension.Code);
        DimensionValue."Global Dimension No." := 1;
        DimensionValue.Modify();
        LibraryERM.CreateDimension(Dimension);
        LibraryERM.CreateDimensionValue(DimensionValue, Dimension.Code);
        DimensionValue."Global Dimension No." := 2;
        DimensionValue.Modify();
        LibraryERM.CreateDimensionValue(DimensionValue, Dimension.Code);
        DimensionValue."Global Dimension No." := 2;
        DimensionValue.Modify();
        LibraryERM.CreateDimensionValue(DimensionValue, Dimension.Code);
        DimensionValue."Global Dimension No." := 2;
        DimensionValue.Modify();
    end;

    local procedure CreateTrialBalanceByPeriodDataWithUnusedDimensions()
    var
        GLAccount: Record "G/L Account";
        Dimension1: Record Dimension;
        Dimension2: Record Dimension;
        DimensionValue1: Record "Dimension Value";
        DimensionValue2: Record "Dimension Value";
    begin
        CreateGLAccount(GLAccount);
        LibraryERM.CreateDimension(Dimension1);
        LibraryERM.CreateDimensionValue(DimensionValue1, Dimension1.Code);
        DimensionValue1."Global Dimension No." := 1;
        DimensionValue1.Modify();
        LibraryERM.CreateDimensionValue(DimensionValue1, Dimension1.Code);
        DimensionValue1."Global Dimension No." := 1;
        DimensionValue1.Modify();
        LibraryERM.CreateDimension(Dimension2);
        LibraryERM.CreateDimensionValue(DimensionValue2, Dimension2.Code);
        DimensionValue2."Global Dimension No." := 2;
        DimensionValue2.Modify();
        LibraryERM.CreateDimensionValue(DimensionValue2, Dimension2.Code);
        DimensionValue2."Global Dimension No." := 2;
        DimensionValue2.Modify();
        CreateGLEntryWithAmount(GLAccount."No.", DimensionValue1.Code, DimensionValue2.Code, '', WorkDate(), 100);
    end;

    local procedure CollectNetChangePerCombination(var NetChangePerCombination: Dictionary of [Text, Decimal])
    var
        Variant: Variant;
        AccountNo, Dimension1Code, Dimension2Code, PeriodStart : Text;
        NetChange: Decimal;
    begin
        LibraryReportDataset.SetXmlNodeList('DataItem[@name="EXRTrialBalanceBuffer"]');
        while LibraryReportDataset.GetNextRow() do begin
            LibraryReportDataset.FindCurrentRowValue('Account', Variant);
            AccountNo := Format(Variant);
            LibraryReportDataset.FindCurrentRowValue('PeriodStart', Variant);
            PeriodStart := Format(EvaluateDatasetDate(Format(Variant)), 0, 9);
            LibraryReportDataset.FindCurrentRowValue('Dimension1Code', Variant);
            Dimension1Code := Format(Variant);
            LibraryReportDataset.FindCurrentRowValue('Dimension2Code', Variant);
            Dimension2Code := Format(Variant);
            LibraryReportDataset.FindCurrentRowValue('NetChange', Variant);
            NetChange := EvaluateDatasetDecimal(Format(Variant));
            NetChangePerCombination.Add(GetCombinationKey(AccountNo, PeriodStart, Dimension1Code, Dimension2Code), NetChange);
        end;
    end;

    // The XML dataset may contain values in XML format or in the session's regional format, so both are accepted.
    local procedure EvaluateDatasetDate(Value: Text) Result: Date
    begin
        if Evaluate(Result, CopyStr(Value, 1, 10), 9) then
            exit(Result);
        Evaluate(Result, Value);
    end;

    local procedure EvaluateDatasetDecimal(Value: Text) Result: Decimal
    begin
        if Value = '' then
            exit(0);
        if Evaluate(Result, Value, 9) then
            exit(Result);
        Evaluate(Result, Value);
    end;

    local procedure VerifyNetChangePerCombination(var NetChangePerCombination: Dictionary of [Text, Decimal]; AccountNo: Code[20]; SecondPeriodStart: Date; DimensionA1Code: Code[20]; DimensionA2Code: Code[20]; DimensionB1Code: Code[20]; DimensionB2Code: Code[20])
    begin
        // First period
        VerifyNetChangeForCombination(NetChangePerCombination, AccountNo, WorkDate(), '', '', 127);
        VerifyNetChangeForCombination(NetChangePerCombination, AccountNo, WorkDate(), DimensionA1Code, '', 70);
        VerifyNetChangeForCombination(NetChangePerCombination, AccountNo, WorkDate(), DimensionA2Code, '', 50);
        VerifyNetChangeForCombination(NetChangePerCombination, AccountNo, WorkDate(), DimensionA1Code, DimensionB1Code, 100);
        VerifyNetChangeForCombination(NetChangePerCombination, AccountNo, WorkDate(), DimensionA1Code, DimensionB2Code, -30);
        VerifyNetChangeForCombination(NetChangePerCombination, AccountNo, WorkDate(), DimensionA2Code, DimensionB1Code, 50);
        VerifyNetChangeForCombination(NetChangePerCombination, AccountNo, WorkDate(), '', DimensionB1Code, 150);
        VerifyNetChangeForCombination(NetChangePerCombination, AccountNo, WorkDate(), '', DimensionB2Code, -23);
        VerifyCombinationNotExported(NetChangePerCombination, AccountNo, WorkDate(), DimensionA2Code, DimensionB2Code);
        // Second period: only the (A2, B2) entry has a net change, combinations with only a balance are not exported
        VerifyNetChangeForCombination(NetChangePerCombination, AccountNo, SecondPeriodStart, '', '', 20);
        VerifyNetChangeForCombination(NetChangePerCombination, AccountNo, SecondPeriodStart, DimensionA2Code, '', 20);
        VerifyNetChangeForCombination(NetChangePerCombination, AccountNo, SecondPeriodStart, DimensionA2Code, DimensionB2Code, 20);
        VerifyNetChangeForCombination(NetChangePerCombination, AccountNo, SecondPeriodStart, '', DimensionB2Code, 20);
        VerifyCombinationNotExported(NetChangePerCombination, AccountNo, SecondPeriodStart, DimensionA1Code, '');
        VerifyCombinationNotExported(NetChangePerCombination, AccountNo, SecondPeriodStart, DimensionA1Code, DimensionB1Code);
        VerifyCombinationNotExported(NetChangePerCombination, AccountNo, SecondPeriodStart, '', DimensionB1Code);
    end;

    local procedure VerifyNetChangeForCombination(var NetChangePerCombination: Dictionary of [Text, Decimal]; AccountNo: Text; PeriodStart: Date; Dimension1Code: Text; Dimension2Code: Text; ExpectedNetChange: Decimal)
    var
        CombinationKey: Text;
    begin
        CombinationKey := GetCombinationKey(AccountNo, Format(PeriodStart, 0, 9), Dimension1Code, Dimension2Code);
        Assert.IsTrue(NetChangePerCombination.ContainsKey(CombinationKey), StrSubstNo(CombinationNotExportedErr, CombinationKey));
        Assert.AreEqual(ExpectedNetChange, NetChangePerCombination.Get(CombinationKey), StrSubstNo(UnexpectedNetChangeErr, CombinationKey));
    end;

    local procedure VerifyCombinationNotExported(var NetChangePerCombination: Dictionary of [Text, Decimal]; AccountNo: Text; PeriodStart: Date; Dimension1Code: Text; Dimension2Code: Text)
    var
        CombinationKey: Text;
    begin
        CombinationKey := GetCombinationKey(AccountNo, Format(PeriodStart, 0, 9), Dimension1Code, Dimension2Code);
        Assert.IsFalse(NetChangePerCombination.ContainsKey(CombinationKey), StrSubstNo(CombinationExportedErr, CombinationKey));
    end;

    local procedure CreateTrialBalanceByPeriodDimensionFilterData(var GLAccount: Record "G/L Account"; var DimensionValueA1: Record "Dimension Value"; var DimensionValueA2: Record "Dimension Value"; var DimensionValueB1: Record "Dimension Value"; var DimensionValueB2: Record "Dimension Value")
    var
        Dimension1: Record Dimension;
        Dimension2: Record Dimension;
    begin
        // Global dimension 1 values A1, A2 and global dimension 2 values B1, B2
        CreateGLAccount(GLAccount);
        CreateGlobalDimensionValue(Dimension1, DimensionValueA1, 1);
        CreateGlobalDimensionValue(Dimension1, DimensionValueA2, 1);
        CreateGlobalDimensionValue(Dimension2, DimensionValueB1, 2);
        CreateGlobalDimensionValue(Dimension2, DimensionValueB2, 2);
        // Entries (A1, B1, 100), (A1, B2, -30), (A2, B1, 50), (blank, B2, 7) and (A2, blank, 11)
        CreateGLEntryWithAmount(GLAccount."No.", DimensionValueA1.Code, DimensionValueB1.Code, '', WorkDate(), 100);
        CreateGLEntryWithAmount(GLAccount."No.", DimensionValueA1.Code, DimensionValueB2.Code, '', WorkDate(), -30);
        CreateGLEntryWithAmount(GLAccount."No.", DimensionValueA2.Code, DimensionValueB1.Code, '', WorkDate(), 50);
        CreateGLEntryWithAmount(GLAccount."No.", '', DimensionValueB2.Code, '', WorkDate(), 7);
        CreateGLEntryWithAmount(GLAccount."No.", DimensionValueA2.Code, '', '', WorkDate(), 11);
    end;

    local procedure EnqueuePeriodLengthAndDateFilter(PeriodLength: Text; FromDate: Date; ToDate: Date)
    begin
        LibraryVariableStorage.Enqueue(PeriodLength);
        LibraryVariableStorage.Enqueue(Format(FromDate) + '..' + Format(ToDate));
    end;

    local procedure VerifyNetChangeInPeriod(PeriodStartDate: Date; PeriodEndDate: Date; ExpectedNetChange: Decimal)
    var
        Variant: Variant;
    begin
        LibraryReportDataset.LoadDataSetFile();
        LibraryReportDataset.SetRange('NetChange', ExpectedNetChange);
        Assert.IsTrue(LibraryReportDataset.GetNextRow(), StrSubstNo(NetChangeNotExportedErr, ExpectedNetChange));
        LibraryReportDataset.FindCurrentRowValue('PeriodStart', Variant);
        Assert.AreEqual(PeriodStartDate, EvaluateDatasetDate(Format(Variant)), 'Unexpected period start');
        LibraryReportDataset.FindCurrentRowValue('PeriodEnd', Variant);
        Assert.AreEqual(PeriodEndDate, EvaluateDatasetDate(Format(Variant)), 'Unexpected period end');
    end;

    local procedure VerifyPeriodLengthNotMovingDateError(PeriodLength: Text; LastDate: Date)
    begin
        Assert.ExpectedError(StrSubstNo(PeriodLengthNotMovingDateErr, PeriodLength, LastDate));
        Assert.ExpectedErrorCode('Dialog');
    end;

    local procedure GetCombinationKey(AccountNo: Text; PeriodStart: Text; Dimension1Code: Text; Dimension2Code: Text): Text
    begin
        exit(AccountNo + '|' + PeriodStart + '|' + Dimension1Code + '|' + Dimension2Code);
    end;

    local procedure CreateGLEntryWithVATReportingDate(GLAccountNo: Code[20]; Dim1Code: Code[20]; PostingDate: Date; VATReportingDate: Date; Amount: Decimal)
    var
        GLEntry: Record "G/L Entry";
    begin
        CreateGLEntryWithAmount(GLAccountNo, Dim1Code, '', '', PostingDate, Amount);
        GLEntry.FindLast();
        GLEntry."VAT Reporting Date" := VATReportingDate;
        GLEntry.Modify();
    end;

    local procedure CreateGLEntry(GLAccountNo: Code[20]; DimensionValue2Code: Code[20])
    begin
        CreateGLEntryWithAmount(GLAccountNo, '', DimensionValue2Code, '', WorkDate(), 1337);
    end;

    local procedure CreateGlobalDimensionValue(var Dimension: Record Dimension; var DimensionValue: Record "Dimension Value"; GlobalDimensionNo: Integer)
    begin
        if Dimension.Code = '' then
            LibraryERM.CreateDimension(Dimension);
        LibraryERM.CreateDimensionValue(DimensionValue, Dimension.Code);
        DimensionValue."Global Dimension No." := GlobalDimensionNo;
        DimensionValue.Modify();
    end;

    local procedure ApplyCurrentYearFilter(var GLAccount: Record "G/L Account"; PostingAccount: Code[20])
    begin
        GLAccount.SetRange("No.", PostingAccount);
        GLAccount.SetRange("Date Filter", DMY2Date(1, 1, Date2DMY(WorkDate(), 3)), DMY2Date(31, 12, Date2DMY(WorkDate(), 3)));
    end;

    local procedure CreateGLEntryWithAmount(GLAccountNo: Code[20]; Dim1Code: Code[20]; Dim2Code: Code[20]; BusinessUnitCode: Code[20]; PostingDate: Date; Amount: Decimal)
    var
        GLEntry: Record "G/L Entry";
        EntryNo: Integer;
    begin
        if GLEntry.FindLast() then;
        EntryNo := GLEntry."Entry No." + 1;
        Clear(GLEntry);
        GLEntry."Entry No." := EntryNo;
        GLEntry."G/L Account No." := GLAccountNo;
        GLEntry."Global Dimension 1 Code" := Dim1Code;
        GLEntry."Global Dimension 2 Code" := Dim2Code;
        GLEntry."Business Unit Code" := BusinessUnitCode;
        GLEntry.Amount := Amount;
        GLEntry."Additional-Currency Amount" := Amount;
        if Amount > 0 then begin
            GLEntry."Debit Amount" := Amount;
            GLEntry."Add.-Currency Debit Amount" := Amount;
        end else begin
            GLEntry."Credit Amount" := -Amount;
            GLEntry."Add.-Currency Credit Amount" := -Amount;
        end;
        GLEntry."Posting Date" := PostingDate;
        GLEntry.Insert();
    end;

    [RequestPageHandler]
    procedure EXRTrialBalanceExcelHandler(var EXRTrialBalanceExcel: TestRequestPage "EXR Trial Balance Excel")
    begin
        EXRTrialBalanceExcel.GLAccounts.SetFilter("Date Filter", Format(DMY2Date(1, 1, Date2DMY(WorkDate(), 3))) + '..' + Format(DMY2Date(31, 12, Date2DMY(WorkDate(), 3))));
        EXRTrialBalanceExcel.OK().Invoke();
    end;

    [RequestPageHandler]
    procedure EXRTrialBalanceByPeriodHideZeroValuesHandler(var EXRTrialBalanceByPeriodExcel: TestRequestPage "EXR Trial Bal by Period Excel")
    begin
        EXRTrialBalanceByPeriodExcel.TrialBalanceByPeriod.SetFilter("Date Filter", Format(WorkDate()));
        EXRTrialBalanceByPeriodExcel.HideLinesWithZeroValuesField.SetValue(true);
        EXRTrialBalanceByPeriodExcel.OK().Invoke();
    end;

    [RequestPageHandler]
    procedure EXRTrialBalanceByPeriodTwoPeriodsHandler(var EXRTrialBalanceByPeriodExcel: TestRequestPage "EXR Trial Bal by Period Excel")
    begin
        EXRTrialBalanceByPeriodExcel.TrialBalanceByPeriod.SetFilter("Date Filter", Format(WorkDate()) + '..' + Format(CalcDate('<1M+1D>', WorkDate())));
        EXRTrialBalanceByPeriodExcel.HideLinesWithZeroValuesField.SetValue(true);
        EXRTrialBalanceByPeriodExcel.OK().Invoke();
    end;

    [RequestPageHandler]
    procedure EXRTrialBalanceByPeriodVATReportingDateFilterHandler(var EXRTrialBalanceByPeriodExcel: TestRequestPage "EXR Trial Bal by Period Excel")
    begin
        EXRTrialBalanceByPeriodExcel.TrialBalanceByPeriod.SetFilter("Date Filter", Format(WorkDate()));
        EXRTrialBalanceByPeriodExcel.TrialBalanceByPeriod.SetFilter("VAT Reporting Date Filter", Format(WorkDate()) + '..' + Format(CalcDate('<1Y>', WorkDate())));
        EXRTrialBalanceByPeriodExcel.HideLinesWithZeroValuesField.SetValue(true);
        EXRTrialBalanceByPeriodExcel.OK().Invoke();
    end;

    [RequestPageHandler]
    procedure EXRTrialBalanceByPeriodDimensionFiltersHandler(var EXRTrialBalanceByPeriodExcel: TestRequestPage "EXR Trial Bal by Period Excel")
    begin
        EXRTrialBalanceByPeriodExcel.TrialBalanceByPeriod.SetFilter("Date Filter", Format(WorkDate()));
        EXRTrialBalanceByPeriodExcel.TrialBalanceByPeriod.SetFilter("Global Dimension 1 Filter", LibraryVariableStorage.DequeueText());
        EXRTrialBalanceByPeriodExcel.TrialBalanceByPeriod.SetFilter("Global Dimension 2 Filter", LibraryVariableStorage.DequeueText());
        EXRTrialBalanceByPeriodExcel.HideLinesWithZeroValuesField.SetValue(LibraryVariableStorage.DequeueBoolean());
        EXRTrialBalanceByPeriodExcel.OK().Invoke();
    end;

    [RequestPageHandler]
    procedure EXRTrialBalanceByPeriodIncludeZeroValuesHandler(var EXRTrialBalanceByPeriodExcel: TestRequestPage "EXR Trial Bal by Period Excel")
    begin
        EXRTrialBalanceByPeriodExcel.TrialBalanceByPeriod.SetFilter("Date Filter", Format(WorkDate()));
        EXRTrialBalanceByPeriodExcel.HideLinesWithZeroValuesField.SetValue(false);
        EXRTrialBalanceByPeriodExcel.OK().Invoke();
    end;

    [RequestPageHandler]
    procedure EXRTrialBalanceByPeriodPeriodLengthHandler(var EXRTrialBalanceByPeriodExcel: TestRequestPage "EXR Trial Bal by Period Excel")
    begin
        EXRTrialBalanceByPeriodExcel.PeriodLengthField.SetValue(LibraryVariableStorage.DequeueText());
        EXRTrialBalanceByPeriodExcel.TrialBalanceByPeriod.SetFilter("Date Filter", LibraryVariableStorage.DequeueText());
        EXRTrialBalanceByPeriodExcel.HideLinesWithZeroValuesField.SetValue(true);
        // RunReportAndLoad in earlier tests leaves the library in in-memory mode, which can't read the saved file.
        Clear(LibraryReportDataset);
        // Run from the request page, because Report.SaveAs opens it again and OnOpenPage then resets Period Length to 1M.
        EXRTrialBalanceByPeriodExcel.SaveAsXml(LibraryReportDataset.GetParametersFileName(), LibraryReportDataset.GetFileName());
    end;

    [RequestPageHandler]
    procedure EXRTrialBalanceHideNoActivityHandler(var EXRTrialBalanceExcel: TestRequestPage "EXR Trial Balance Excel")
    begin
        EXRTrialBalanceExcel.GLAccounts.SetFilter("Date Filter", Format(DMY2Date(1, 1, Date2DMY(WorkDate(), 3))) + '..' + Format(DMY2Date(31, 12, Date2DMY(WorkDate(), 3))));
        EXRTrialBalanceExcel.HideAccountsWithNoActivityField.SetValue(true);
        EXRTrialBalanceExcel.OK().Invoke();
    end;

    [RequestPageHandler]
    procedure EXRTrialBalanceBudgetExcelHandler(var EXRTrialBalanceBudgetExcel: TestRequestPage "EXR Trial BalanceBudgetExcel")
    begin
        EXRTrialBalanceBudgetExcel.GLAccounts.SetFilter("Date Filter", Format(DMY2Date(1, 1, Date2DMY(WorkDate(), 3))) + '..' + Format(DMY2Date(31, 12, Date2DMY(WorkDate(), 3))));
        EXRTrialBalanceBudgetExcel.OK().Invoke();
    end;

    [RequestPageHandler]
    procedure EXRConsolidatedTrialBalanceHandler(var EXRConsolidatedTrialBalance: TestRequestPage "EXR Consolidated Trial Balance")
    begin
        EXRConsolidatedTrialBalance.EndingDateField.Value := Format(DMY2Date(31, 12, WorkDate().Year));
        EXRConsolidatedTrialBalance.OK().Invoke();
    end;


}
