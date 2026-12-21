// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Test.ExpenseAgent;

using Microsoft.ExpenseAgent;
using System.TestLibraries.Environment;

codeunit 148377 "EA Billing Overview UI Test"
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
    procedure BillingOverviewLeavesMissingConsumptionDetailsBlank()
    var
        ExpenseAgentEnvConsumption: Record "Expense Agent Env. Consumption";
        BillingOverview: TestPage "EA Billing Overview";
    begin
        // [FEATURE] [Expense Agent] [Billing] [UI]
        // [SCENARIO] A companion without a consumption record has no billing details or company context.
        Initialize();

        // [GIVEN] A companion without a matching consumption record.
        ExpenseAgentEnvConsumption."Consumption Unique ID" := Format(CreateGuid(), 0, 9);
        ExpenseAgentEnvConsumption."Consumption Source Type" := Enum::"Expense Agent Cons. Source"::Expense;
        ExpenseAgentEnvConsumption."Consumption Source System ID" := CreateGuid();
        ExpenseAgentEnvConsumption.Insert();

        // [WHEN] The companion is shown in the billing overview.
        BillingOverview.OpenView();
        BillingOverview.GoToRecord(ExpenseAgentEnvConsumption);

        // [THEN] All consumption details and the source are blank.
        Assert.AreEqual('', BillingOverview.ConsumptionDateTime.Value, 'A missing consumption must not have a date.');
        Assert.AreEqual('', BillingOverview.ActionsField.Value, 'A missing consumption must not have actions.');
        Assert.AreEqual('', BillingOverview.Credits.Value, 'A missing consumption must not display zero credits.');
        Assert.AreEqual('', BillingOverview.CSFeatureDisplayName.Value, 'A missing consumption must not have a feature name.');
        Assert.AreEqual('', BillingOverview.CSFeatureQuantity.Value, 'A missing consumption must not display a zero quantity.');
        Assert.AreEqual('', BillingOverview.ProcessedForBilling.Value, 'A missing consumption must not display a billing status.');
        Assert.AreEqual('', BillingOverview.CompanyName.Value, 'A missing consumption must not have a company.');
        Assert.AreEqual('', BillingOverview.Source.Value, 'A source must not be resolved without consumption company context.');

        // [WHEN] The description is opened.
        BillingOverview.Description.DrillDown();
        BillingOverview.Close();
        // [THEN] NoDescriptionMessageHandler verifies that no description is available.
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
