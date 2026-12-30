// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Finance.GeneralLedger.Reports;

using Microsoft.Purchases.Reports;
using Microsoft.Sales.Reports;
using Microsoft.Sales.Setup;

codeunit 144051 "Report Layout - Local FR"
{
    Subtype = Test;
    TestPermissions = Disabled;
    TestType = IntegrationTest;

    trigger OnRun()
    begin
        isInitialized := false;
    end;

    var
        LibraryFiscalYear: Codeunit "Library - Fiscal Year";
        LibraryTestInitialize: Codeunit "Library - Test Initialize";
        isInitialized: Boolean;

    [Test]
    [HandlerFunctions('RHGLDetailTrialBalance')]
    procedure TestGLDetailTrialBalance()
    begin
        Initialize();
        REPORT.Run(REPORT::"G/L Detail Trial Balance FR");
    end;

    [Test]
    [HandlerFunctions('RHGLJournal')]
    procedure TestGLJournal()
    begin
        Initialize();
        REPORT.Run(REPORT::"G/L Journal FR");
    end;

    [Test]
    [HandlerFunctions('RHGLTrialBalance')]
    procedure TestGLTrialBalance()
    begin
        Initialize();
        REPORT.Run(REPORT::"G/L Trial Balance FR");
    end;

    [Test]
    [HandlerFunctions('RHVendorJournal')]
    procedure TestVendorJournal()
    begin
        Initialize();
        REPORT.Run(REPORT::"Vendor Journal FR");
    end;

    [Test]
    [HandlerFunctions('RHJournals')]
    procedure TestJournals()
    begin
        Initialize();
        REPORT.Run(REPORT::"Journals FR");
    end;

    [Test]
    [HandlerFunctions('RHCustomerJournal')]
    procedure TestCustomerJournal()
    begin
        Initialize();
        REPORT.Run(REPORT::"Customer Journal FR");
    end;

    local procedure Initialize()
    var
        SalesSetup: Record "Sales & Receivables Setup";
    begin
        LibraryTestInitialize.OnTestInitialize(CODEUNIT::"Report Layout - Local FR");
        if isInitialized then
            exit;
        LibraryTestInitialize.OnBeforeTestSuiteInitialize(CODEUNIT::"Report Layout - Local FR");

        if not LibraryFiscalYear.AccountingPeriodsExists() then
            LibraryFiscalYear.CreateFiscalYear();

        // Setup logo to be printed by default
        SalesSetup.Validate("Logo Position on Documents", SalesSetup."Logo Position on Documents"::Center);
        SalesSetup.Modify(true);

        isInitialized := true;
        Commit();
        LibraryTestInitialize.OnAfterTestSuiteInitialize(CODEUNIT::"Report Layout - Local FR");
    end;

    local procedure FomatFileName(ReportCaption: Text) ReportFileName: Text
    begin
        ReportFileName := DelChr(ReportCaption, '=', '/') + '.pdf'
    end;

    procedure GetLastDayOftheMonth(LastDay: Date): Date
    begin
        exit(CalcDate('<CM>', LastDay));
    end;

    [RequestPageHandler]
    procedure RHGLDetailTrialBalance(var GLDetailTrialBalance: TestRequestPage "G/L Detail Trial Balance FR")
    begin
        GLDetailTrialBalance."G/L Account".SetFilter(
          "Date Filter", StrSubstNo('%1..%2', LibraryFiscalYear.GetFirstPostingDate(false),
            GetLastDayOftheMonth(LibraryFiscalYear.GetFirstPostingDate(false))));
        GLDetailTrialBalance.SaveAsPdf(FomatFileName(GLDetailTrialBalance.Caption));
    end;

    [RequestPageHandler]
    procedure RHGLJournal(var GLJournal: TestRequestPage "G/L Journal FR")
    begin
        GLJournal.Date.SetFilter("Period Start", StrSubstNo('%1..%2',
            LibraryFiscalYear.GetFirstPostingDate(false), GetLastDayOftheMonth(LibraryFiscalYear.GetFirstPostingDate(false))));
        GLJournal.SaveAsPdf(FomatFileName(GLJournal.Caption));
    end;

    [RequestPageHandler]
    procedure RHGLTrialBalance(var GLTrialBalance: TestRequestPage "G/L Trial Balance FR")
    begin
        GLTrialBalance."G/L Account".SetFilter("Date Filter", Format(LibraryFiscalYear.GetFirstPostingDate(false)));
        GLTrialBalance.SaveAsPdf(FomatFileName(GLTrialBalance.Caption));
    end;

    [RequestPageHandler]
    procedure RHVendorJournal(var VendorJournal: TestRequestPage "Vendor Journal FR")
    var
        PeriodType: Option Date,Week,Month,Quarter,Year;
    begin
        VendorJournal.Date.SetFilter("Period Type", Format(PeriodType::Quarter));
        VendorJournal.Date.SetFilter("Period Start", Format(CalcDate('<-CQ>', LibraryFiscalYear.GetFirstPostingDate(false))));
        VendorJournal.SaveAsPdf(FomatFileName(VendorJournal.Caption));
    end;

    [RequestPageHandler]
    procedure RHJournals(var Journals: TestRequestPage "Journals FR")
    var
        PeriodType: Option Date,Week,Month,Quarter,Year;
    begin
        Journals.Date.SetFilter("Period Type", Format(PeriodType::Year));
        Journals.Date.SetFilter("Period Start", Format(CalcDate('<-CY>', LibraryFiscalYear.GetFirstPostingDate(false))));
        Journals.SaveAsPdf(FomatFileName(Journals.Caption));
    end;

    [RequestPageHandler]
    procedure RHCustomerJournal(var CustomerJournal: TestRequestPage "Customer Journal FR")
    var
        PeriodType: Option Date,Week,Month,Quarter,Year;
    begin
        CustomerJournal.Date.SetFilter("Period Type", Format(PeriodType::Date));
        CustomerJournal.Date.SetFilter("Period Start", Format(WorkDate()));
        CustomerJournal.SaveAsPdf(FomatFileName(CustomerJournal.Caption));
    end;
}

