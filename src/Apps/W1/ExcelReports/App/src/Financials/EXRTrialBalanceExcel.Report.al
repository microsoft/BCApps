// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Finance.ExcelReports;

using Microsoft.ExcelReports;
using Microsoft.Finance.Dimension;
using Microsoft.Finance.GeneralLedger.Account;
using Microsoft.Foundation.Company;

report 4405 "EXR Trial Balance Excel"
{
    AdditionalSearchTerms = 'year closing,close accounting period,close fiscal year';
    ApplicationArea = All;
    Caption = 'Trial Balance (Excel)';
    DataAccessIntent = ReadOnly;
    DefaultRenderingLayout = TrialBalanceExcelLayout;
    ExcelLayoutMultipleDataSheets = true;
    UsageCategory = ReportsAndAnalysis;
    MaximumDatasetSize = 1000000;

    dataset
    {
        dataitem(GLAccounts; "G/L Account")
        {
            DataItemTableView = sorting("No.");
            RequestFilterFields = "No.", "Account Type", "Date Filter", "Budget Filter", "Global Dimension 1 Filter", "Global Dimension 2 Filter";
            column(AccountNumber; "No.") { IncludeCaption = true; }
            column(AccountName; Name) { IncludeCaption = true; }
            column(IncomeBalance; "Income/Balance") { IncludeCaption = true; }
            column(AccountCategory; "Account Category") { IncludeCaption = true; }
            column(AccountSubcategory; "Account Subcategory Descript.") { IncludeCaption = true; }
            column(AccountType; "Account Type") { IncludeCaption = true; }
            column(Indentation; Indentation) { IncludeCaption = true; }
            column(IndentedAccountName; IndentedAccountName) { }

            trigger OnAfterGetRecord()
            begin
                if HideAccountsWithNoActivity then
                    if not HasActivity(GLAccounts) then
                        CurrReport.Skip();

                IndentedAccountName := PadStr('', GLAccounts.Indentation * 2, ' ') + GLAccounts.Name;
            end;
        }
        dataitem(Dimension1; "Dimension Value")
        {
            DataItemTableView = sorting("Code");
            UseTemporary = true;

            column(Dim1Code; Dimension1."Code") { IncludeCaption = true; }
            column(Dim1Name; Dimension1.Name) { IncludeCaption = true; }
        }
        dataitem(Dimension2; "Dimension Value")
        {
            DataItemTableView = sorting("Code");
            UseTemporary = true;

            column(Dim2Code; Dimension2."Code") { IncludeCaption = true; }
            column(Dim2Name; Dimension2.Name) { IncludeCaption = true; }
        }
        dataitem(TrialBalanceData; "EXR Trial Balance Buffer")
        {
            RequestFilterFields = "Net Change", Balance;
            column(Account; "G/L Account No.") { IncludeCaption = true; }
            column(Dimension1Code; "Dimension 1 Code") { IncludeCaption = true; }
            column(Dimension2Code; "Dimension 2 Code") { IncludeCaption = true; }
            column(StartingBalance; "Starting Balance") { IncludeCaption = true; }
            column(StartingBalanceDebit; "Starting Balance (Debit)") { IncludeCaption = true; }
            column(StartingBalanceCredit; "Starting Balance (Credit)") { IncludeCaption = true; }
            column(NetChange; "Net Change") { IncludeCaption = true; }
            column(NetChangeDebit; "Net Change (Debit)") { IncludeCaption = true; }
            column(NetChangeCredit; "Net Change (Credit)") { IncludeCaption = true; }
            column(Balance; Balance) { IncludeCaption = true; }
            column(BalanceDebit; "Balance (Debit)") { IncludeCaption = true; }
            column(BalanceCredit; "Balance (Credit)") { IncludeCaption = true; }
            column(StartingBalanceACY; "Starting Balance (ACY)") { IncludeCaption = true; }
            column(StartingBalanceDebitACY; "Starting Balance (Debit) (ACY)") { IncludeCaption = true; }
            column(StartingBalanceCreditACY; "Starting Balance (Credit)(ACY)") { IncludeCaption = true; }
            column(NetChangeACY; "Net Change (ACY)") { IncludeCaption = true; }
            column(NetChangeDebitACY; "Net Change (Debit) (ACY)") { IncludeCaption = true; }
            column(NetChangeCreditACY; "Net Change (Credit) (ACY)") { IncludeCaption = true; }
            column(BalanceACY; "Balance (ACY)") { IncludeCaption = true; }
            column(BalanceDebitACY; "Balance (Debit) (ACY)") { IncludeCaption = true; }
            column(BalanceCreditACY; "Balance (Credit) (ACY)") { IncludeCaption = true; }
        }
    }
    requestpage
    {
        SaveValues = true;
        AboutTitle = 'About Trial Balance (Excel)';
        AboutText = 'View a snapshot of your chart of accounts at a given point to check the debit and credit net change and closing balance. You can see the trial balance in both your local currency (LCY) and additional reporting currency (ACY).';
        layout
        {
            area(content)
            {
                group(Options)
                {
                    Caption = 'Options';

                    field(HideAccountsWithNoActivityField; HideAccountsWithNoActivity)
                    {
                        ApplicationArea = All;
                        Caption = 'Hide Accounts with No Activity';
                        ToolTip = 'Specifies whether to exclude G/L accounts that have no activity for the selected period. When enabled, only accounts with at least one non-zero value across opening balance, turnover, or closing balance are shown. A Begin-Total account is shown when its End-Total account is shown.';
                    }
                    // Used to set the date filter on the report header across multiple languages
                    field(RequestDateFilter; DateFilter)
                    {
                        ApplicationArea = All;
                        Caption = 'Date Filter';
                        ToolTip = 'Specifies the Date Filter applied to the G/L Account.';
                        Visible = false;
                    }
                }
            }
        }
        trigger OnClosePage()
        begin
            DateFilter := GLAccounts.GetFilter("Date Filter");
        end;
    }
    rendering
    {
        layout(TrialBalanceExcelLayout)
        {
            Type = Excel;
            LayoutFile = './ReportLayouts/Excel/GeneralLedger/TrialBalanceExcel.xlsx';
            Caption = 'Trial Balance Excel';
            Summary = 'Built in layout for Trial Balance Excel. This report contains aggregated general ledger data for the trial balance with debit/credit columns for net change and balance. Report uses Query connections.';
        }
    }
    labels
    {
        TrialBalanceLCY = 'Trial Balance (LCY)';
        TrialBalanceACYSheet = 'Trial Balance (ACY)';
        TrialBalanceACY = 'Trial Balance (Additional Reporting Currency)';
        DataRetrieved = 'Data retrieved:';
        TrialBalancePrint = 'Trial Balance List (Print)', MaxLength = 31, Comment = 'Excel worksheet name.';
        TrialBalanceLCYAnalysis = 'Trial Balance LCY (Analysis)', MaxLength = 31, Comment = 'Excel worksheet name.';
        TrialBalanceACYSheetAnalysis = 'Trial Balance ACY (Analysis)', MaxLength = 31, Comment = 'Excel worksheet name.';
        DateFilterLabel = 'Date Filter:';
        // About the report labels
        AboutTheReportLabel = 'About the report', MaxLength = 31, Comment = 'Excel worksheet name.';
        EnvironmentLabel = 'Environment';
        CompanyLabel = 'Company';
        UserLabel = 'User';
        RunOnLabel = 'Run on';
        ReportNameLabel = 'Report name';
        DocumentationLabel = 'Documentation';
    }

    trigger OnPreReport()
    var
        TrialBalance: Codeunit "Trial Balance";
    begin
        TrialBalanceData.SecurityFiltering(SecurityFilter::Filtered);
        CompanyInformation.Get();
        ExcelReportsTelemetry.LogReportUsage(Report::"EXR Trial Balance Excel");
        TrialBalance.ConfigureTrialBalance(false, false);
        TrialBalance.InsertTrialBalanceReportData(GLAccounts, Dimension1, Dimension2, TrialBalanceData);
    end;

    var
        ExcelReportsTelemetry: Codeunit "Excel Reports Telemetry";
        DateFilter: Text;
        HideAccountsWithNoActivity: Boolean;

    protected var
        CompanyInformation: Record "Company Information";
        IndentedAccountName: Text;

    local procedure HasActivity(var GLAccount: Record "G/L Account"): Boolean
    var
        EndTotalGLAccount: Record "G/L Account";
        TrialBalance: Codeunit "Trial Balance";
    begin
        if HasTrialBalanceData(GLAccount."No.") then
            exit(true);
        // A Begin-Total has no data of its own, so it is shown together with the End-Total that closes its block.
        if GLAccount."Account Type" <> "G/L Account Type"::"Begin-Total" then
            exit(false);
        if not TrialBalance.FindEndTotalOfBeginTotal(GLAccount, EndTotalGLAccount) then
            exit(false);
        exit(HasTrialBalanceData(EndTotalGLAccount."No."));
    end;

    local procedure HasTrialBalanceData(GLAccountNo: Code[20]) Result: Boolean
    begin
        // The filter is removed again before the TrialBalanceData data item is exported.
        TrialBalanceData.SetRange("G/L Account No.", GLAccountNo);
        Result := not TrialBalanceData.IsEmpty();
        TrialBalanceData.SetRange("G/L Account No.");
    end;

}
