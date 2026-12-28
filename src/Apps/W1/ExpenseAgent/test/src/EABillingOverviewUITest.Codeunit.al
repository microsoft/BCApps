// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Test.ExpenseAgent;

using Microsoft.ExpenseAgent;
using System.AI;
using System.TestLibraries.Environment;

// [FEATURE] [Expense Agent] [Billing] [UI]
codeunit 148379 "EA Billing Overview UI Test"
{
    Subtype = Test;
    TestType = IntegrationTest;
    TestPermissions = Disabled;
    Permissions = tabledata "Expense Agent Env. Consumption" = rimd;

    var
        Assert: Codeunit Assert;
        LibraryExpense: Codeunit "Library - Expense";
        LibraryTestInitialize: Codeunit "Library - Test Initialize";
        IsInitialized: Boolean;

    [Test]
    [HandlerFunctions('NoDescriptionMessageHandler')]
    procedure BillingOverviewLeavesMissingConsumptionDetailsBlankFlow()
    var
        ExpenseAgentEnvConsumption: Record "Expense Agent Env. Consumption";
        BillingOverview: TestPage "EA Billing Overview";
    begin
        // [FEATURE] [Expense Agent] [Billing] [UI]
        // [SCENARIO] A billing overview flow shows no billing details, source, or description for a legacy companion without a stored company or consumption record.
        Initialize();

        // [GIVEN] A legacy companion without a stored company or matching consumption record.
        ExpenseAgentEnvConsumption."Consumption Unique ID" := Format(CreateGuid(), 0, 9);
        ExpenseAgentEnvConsumption."Consumption Source Type" := Enum::"Expense Agent Cons. Source"::Expense;
        ExpenseAgentEnvConsumption."Consumption Source System ID" := CreateGuid();
        ExpenseAgentEnvConsumption.Insert();

        // [WHEN] The companion is shown in the billing overview.
        BillingOverview.OpenView();
        BillingOverview.GoToRecord(ExpenseAgentEnvConsumption);

        // [THEN] The creation date is available while billing details and the source are blank.
        BillingOverview.ConsumptionDateTime.AssertEquals(ExpenseAgentEnvConsumption.SystemCreatedAt);
        Assert.AreEqual('', BillingOverview.ActionsField.Value, 'A missing consumption must not have actions.');
        Assert.AreEqual('', BillingOverview.Credits.Value, 'A missing consumption must not display zero credits.');
        Assert.AreEqual('', BillingOverview.ProcessedForBilling.Value, 'A missing consumption must not display a billing status.');
        Assert.AreEqual('', BillingOverview.CompanyName.Value, 'A legacy companion without a stored company must not have a guessed company.');
        Assert.AreEqual('', BillingOverview.Source.Value, 'A source must not be resolved without consumption company context.');

        // [WHEN] The description is opened.
        BillingOverview.Description.DrillDown();
        BillingOverview.Close();
        // [THEN] NoDescriptionMessageHandler verifies that no description is available.
    end;

    [Test]
    procedure BillingOverviewShowsSourceForV1Trial()
    var
        Expense: Record Expense;
        ExpenseAgentEnvConsumption: Record "Expense Agent Env. Consumption";
        ExpenseCategory: Record "Expense Category";
        ExpenseUser: Record "Expense User";
        ExpenseConsumptionHandler: Codeunit "Expense Consumption Handler";
        ExpenseAgentQuotaMock: Codeunit "Expense Agent Quota Mock";
        BillingOverview: TestPage "EA Billing Overview";
        ConsumptionId: Guid;
    begin
        // [FEATURE] [Expense Agent] [Billing] [UI]
        // [SCENARIO] V1 trial consumption displays its company and source without a consumption ledger record.
        Initialize();

        // [GIVEN] An expense processed through V1 trial consumption.
        LibraryExpense.CreateExpenseUser(ExpenseUser);
        LibraryExpense.CreateExpenseCategory(ExpenseCategory, ExpenseCategory."Reimbursement Type"::"Employee Paid", ExpenseCategory."Expense Detail Required"::" ");
        LibraryExpense.CreateExpense(Expense, ExpenseUser."No.", ExpenseCategory.Code, '', '', true, '', 100);
        ExpenseAgentQuotaMock.SetTrialQuota(1);
        ExpenseAgentQuotaMock.SetV2ConsumptionActive(false);
        ExpenseConsumptionHandler.SetQuotaProvider(ExpenseAgentQuotaMock);
        ConsumptionId := ExpenseConsumptionHandler.LogAIConsumption(
            1, Enum::"Copilot Quota Usage Type"::"Autonomous Action", 'Processed expense', 'Processed expense',
            Enum::"Expense Agent Cons. Source"::Expense, Expense.SystemId, 'PROCESS EXPENSE', '');
        ExpenseAgentEnvConsumption.GetBySystemId(ConsumptionId);

        // [WHEN] The trial companion is shown in the billing overview.
        BillingOverview.OpenView();
        BillingOverview.GoToRecord(ExpenseAgentEnvConsumption);

        // [THEN] Creation date, company, and source are available while credits remain blank.
        BillingOverview.ConsumptionDateTime.AssertEquals(ExpenseAgentEnvConsumption.SystemCreatedAt);
        Assert.AreEqual(CompanyName(), BillingOverview.CompanyName.Value, 'A trial companion must display its stored company without a consumption record.');
        Assert.AreEqual(CopyStr(StrSubstNo('%1 %2', Expense.TableCaption(), Expense."No."), 1, 30), BillingOverview.Source.Value, 'A trial companion must resolve its expense without a consumption record.');
        Assert.AreEqual('', BillingOverview.Credits.Value, 'A trial without a consumption record must not display zero credits.');
        BillingOverview.Close();
    end;

    [MessageHandler]
    procedure NoDescriptionMessageHandler(MessageText: Text[1024])
    begin
        Assert.AreEqual('No description available.', MessageText, 'A missing consumption must not have a description.');
    end;

    local procedure Initialize()
    var
        ExpenseAgentEnvConsumption: Record "Expense Agent Env. Consumption";
        EnvironmentInfoTestLibrary: Codeunit "Environment Info Test Library";
        InstallExpenseAgentSetup: Codeunit "Install Expense Agent Setup";
    begin
        LibraryTestInitialize.OnTestInitialize(Codeunit::"EA Billing Overview UI Test");
        EnvironmentInfoTestLibrary.SetTestabilitySoftwareAsAService(true);
        InstallExpenseAgentSetup.RegisterCapability();
        EnvironmentInfoTestLibrary.SetTestabilitySoftwareAsAService(false);

        ExpenseAgentEnvConsumption.DeleteAll();
        if IsInitialized then
            exit;

        LibraryTestInitialize.OnBeforeTestSuiteInitialize(Codeunit::"EA Billing Overview UI Test");
        LibraryExpense.SetupNumberSeriesInExpenseMgmt();
        IsInitialized := true;
        LibraryTestInitialize.OnAfterTestSuiteInitialize(Codeunit::"EA Billing Overview UI Test");
    end;
}
