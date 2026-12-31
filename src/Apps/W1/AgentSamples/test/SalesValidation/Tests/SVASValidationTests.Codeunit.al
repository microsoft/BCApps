// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace System.Test.Agents.Designer.AgentSamples.SalesValidation;

using Microsoft.Sales.Customer;
using Microsoft.Sales.Document;
using System.TestLibraries.Utilities;
using System.TestTools.TestRunner;

codeunit 133747 "SV-AS Validation Tests"
{
    Subtype = Test;
    TestPermissions = Disabled;

    [Test]
    procedure LoadedSkillObjectIsAccepted()
    begin
        VerifyLoadedSkill(false);
    end;

    [Test]
    procedure LoadedSkillTextIsAccepted()
    begin
        VerifyLoadedSkill(true);
    end;

    [Test]
    procedure ConfiguredSkillWithoutLoadEvidenceFails()
    var
        ExpectedData: Codeunit "Test Input Json";
        TaskDetails: JsonObject;
        Expected: JsonObject;
        ErrorReason: Text;
    begin
        TaskDetails.ReadFrom('{"activeSkills":["Required customer reference"],"memoryEntries":[]}');
        Expected.ReadFrom('{"loaded_skills":["Required customer reference"]}');
        ExpectedData.Initialize(Expected.AsToken());

        Assert.IsFalse(SkillConfiguration.ValidateLoadedSkills(TaskDetails, ExpectedData, ErrorReason), 'Configured skills are not evidence of loading.');
        Assert.IsTrue(ErrorReason.Contains('Required customer reference'), 'The failure must identify the missing skill.');
    end;

    [Test]
    procedure EmptySkillContentDoesNotCountAsLoaded()
    var
        ExpectedData: Codeunit "Test Input Json";
        TaskDetails: JsonObject;
        Expected: JsonObject;
        ErrorReason: Text;
    begin
        TaskDetails.ReadFrom('{"memoryEntries":[{"description":"Load business skill","details":{"title":"Required customer reference","instructions":""}}]}');
        Expected.ReadFrom('{"loaded_skills":["Required customer reference"]}');
        ExpectedData.Initialize(Expected.AsToken());

        Assert.IsFalse(SkillConfiguration.ValidateLoadedSkills(TaskDetails, ExpectedData, ErrorReason), 'Empty skill content must not satisfy the expectation.');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure FieldMismatchReturnsDiagnosticFailure()
    var
        SalesHeader: Record "Sales Header";
        ExpectedData: Codeunit "Test Input Json";
        Expected: JsonObject;
        ExpectedOrder: JsonObject;
        ExpectedFields: JsonObject;
        ExpectedOrders: JsonArray;
        CreatedOrders: List of [Code[20]];
        ErrorReason: Text;
    begin
        SalesHeader."Document Type" := SalesHeader."Document Type"::Order;
        SalesHeader."No." := CopyStr(Format(CreateGuid()), 1, MaxStrLen(SalesHeader."No."));
        SalesHeader."External Document No." := 'GENERATED-REFERENCE';
        SalesHeader.Insert(false);
        CreatedOrders.Add(SalesHeader."No.");
        ExpectedFields.Add('External Document No.', '');
        ExpectedOrder.Add('No.', SalesHeader."No.");
        ExpectedOrder.Add('Status', 'Open');
        ExpectedOrder.Add('fields', ExpectedFields);
        ExpectedOrders.Add(ExpectedOrder);
        Expected.Add('sales_orders', ExpectedOrders);
        ExpectedData.Initialize(Expected.AsToken());

        Assert.IsFalse(TestLibrary.ValidateSalesOrders(ExpectedData, CreatedOrders, ErrorReason), 'The mismatch must return false so task output can be finalized.');
        Assert.IsTrue(ErrorReason.Contains('GENERATED-REFERENCE'), 'The diagnostic must include the actual value.');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure IncorrectFixtureAmountFailsBeforeAgentExecution()
    var
        Customer: Record Customer;
        LibrarySales: Codeunit "Library - Sales";
        SetupData: Codeunit "Test Input Json";
        Setup: JsonObject;
        SetupAction: JsonObject;
        SalesOrderInput: JsonObject;
        SetupActions: JsonArray;
        Orders: JsonArray;
        Lines: JsonArray;
        CreatedOrders: List of [Code[20]];
    begin
        LibrarySales.CreateCustomer(Customer);
        SalesOrderInput.Add('Sell-to Customer No.', Customer."No.");
        SalesOrderInput.Add('External Document No.', '');
        SalesOrderInput.Add('Currency Code', '');
        SalesOrderInput.Add('Prices Including VAT', false);
        SalesOrderInput.Add('expected_amount', 1);
        SalesOrderInput.Add('lines', Lines);
        Orders.Add(SalesOrderInput);
        SetupAction.Add('action_type', 'create_sales_order');
        SetupAction.Add('action_data', Orders);
        SetupActions.Add(SetupAction);
        Setup.Add('setup_actions', SetupActions);
        SetupData.Initialize(Setup.AsToken());

        asserterror TestLibrary.CreateSalesOrderTestData(SetupData, CreatedOrders);
        Assert.ExpectedError('The sales order amount does not match the policy boundary being tested.');
    end;

    local procedure VerifyLoadedSkill(DetailsAsText: Boolean)
    var
        ExpectedData: Codeunit "Test Input Json";
        TaskDetails: JsonObject;
        Details: JsonObject;
        Entry: JsonObject;
        Expected: JsonObject;
        Entries: JsonArray;
        DetailsText: Text;
        ErrorReason: Text;
    begin
        Details.Add('title', 'Required customer reference');
        Details.Add('instructions', 'Leave orders without a customer reference open.');
        Entry.Add('description', 'Load business skill');
        if DetailsAsText then begin
            Details.WriteTo(DetailsText);
            Entry.Add('details', DetailsText);
        end else
            Entry.Add('details', Details);
        Entries.Add(Entry);
        TaskDetails.Add('memoryEntries', Entries);
        Expected.ReadFrom('{"loaded_skills":["Required customer reference"]}');
        ExpectedData.Initialize(Expected.AsToken());

        Assert.IsTrue(SkillConfiguration.ValidateLoadedSkills(TaskDetails, ExpectedData, ErrorReason), ErrorReason);
    end;

    var
        Assert: Codeunit "Library Assert";
        SkillConfiguration: Codeunit "SV-AS Skill Configuration";
        TestLibrary: Codeunit "SV-AS Test Library";
}
