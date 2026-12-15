// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Test.ExpenseAgent;

using Microsoft.ExpenseAgent;
using System.AI;
using System.Environment.Consumption;
using System.TestLibraries.Environment;

codeunit 148299 "Expense Consumption Test"
{
    Subtype = Test;
    TestType = UnitTest;
    TestPermissions = Disabled;
    Permissions = tabledata "Expense Agent Env. Consumption" = rimd,
                  tabledata "User AI Consumption Data" = rimd,
                  tabledata "AI Consumption Log Entry" = rimd;

    var
        Assert: Codeunit Assert;
        LibraryExpense: Codeunit "Library - Expense";
        LibraryTestInitialize: Codeunit "Library - Test Initialize";
        IsInitialized: Boolean;

    [Test]
    procedure ValidConsumptionJsonIsAccepted()
    var
        ExpenseConsumptionHandler: Codeunit "Expense Consumption Handler";
        AiConsumptionRequestJson: JsonObject;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] Model-only V2 consumption JSON is accepted
        Initialize();

        // [GIVEN] A consumption request with the Daybreak model shape
        AiConsumptionRequestJson := CreateValidConsumptionJson();

        // [WHEN] The consumption JSON is validated
        // [THEN] The request is accepted
        Assert.IsTrue(ExpenseConsumptionHandler.ValidateConsumptionJson(AiConsumptionRequestJson), 'The valid consumption request should be accepted.');
    end;

    [Test]
    procedure ConsumptionJsonWithoutModelIsRejected()
    var
        ExpenseConsumptionHandler: Codeunit "Expense Consumption Handler";
        AiConsumptionRequestJson: JsonObject;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] Consumption JSON without a model is rejected
        Initialize();

        // [GIVEN] A consumption request without a model
        AiConsumptionRequestJson := CreateValidConsumptionJson();
        AiConsumptionRequestJson.Remove('model');

        // [WHEN] The consumption JSON is validated
        // [THEN] The request is rejected
        Assert.IsFalse(ExpenseConsumptionHandler.ValidateConsumptionJson(AiConsumptionRequestJson), 'A consumption request without a model should be rejected.');
    end;

    [Test]
    procedure ConsumptionJsonWithNonObjectModelIsRejected()
    var
        ExpenseConsumptionHandler: Codeunit "Expense Consumption Handler";
        AiConsumptionRequestJson: JsonObject;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] Consumption JSON with a non-object model is rejected
        Initialize();

        // [GIVEN] A consumption request with a text model
        AiConsumptionRequestJson := CreateValidConsumptionJson();
        AiConsumptionRequestJson.Replace('model', 'claude-opus-4-7');

        // [WHEN] The consumption JSON is validated
        // [THEN] The request is rejected
        Assert.IsFalse(ExpenseConsumptionHandler.ValidateConsumptionJson(AiConsumptionRequestJson), 'A consumption request with a non-object model should be rejected.');
    end;

    [Test]
    procedure CombinedConsumptionJsonIsRejected()
    var
        ExpenseConsumptionHandler: Codeunit "Expense Consumption Handler";
        AiConsumptionRequestJson: JsonObject;
        VersionJson: JsonObject;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] V2 doesn't accept a V1 compatibility payload
        Initialize();

        // [GIVEN] A request with both generations
        AiConsumptionRequestJson := CreateValidConsumptionJson();
        VersionJson.Add('usage', 1);
        VersionJson.Add('usageType', 'Autonomous Action');
        AiConsumptionRequestJson.Add('v1', VersionJson);

        // [WHEN] The consumption JSON is validated
        // [THEN] The request is rejected
        Assert.IsFalse(ExpenseConsumptionHandler.ValidateConsumptionJson(AiConsumptionRequestJson), 'V2 must reject combined reporting payloads.');
        AiConsumptionRequestJson.Remove('v1');
        AiConsumptionRequestJson.Add('tools', VersionJson);
        Assert.IsFalse(ExpenseConsumptionHandler.ValidateConsumptionJson(AiConsumptionRequestJson), 'Unsupported dimensions must not be silently discarded.');
    end;

    [Test]
    procedure ConsumptionJsonWithoutModelNameIsRejected()
    var
        ExpenseConsumptionHandler: Codeunit "Expense Consumption Handler";
        AiConsumptionRequestJson: JsonObject;
        ModelJson: JsonObject;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] V2 usage requires a resolved model name
        Initialize();

        // [GIVEN] A request without a model name
        AiConsumptionRequestJson := CreateValidConsumptionJson();
        ModelJson := AiConsumptionRequestJson.GetObject('model');
        ModelJson.Remove('modelResolvedName');

        // [WHEN] The consumption JSON is validated
        // [THEN] The request is rejected
        Assert.IsFalse(ExpenseConsumptionHandler.ValidateConsumptionJson(AiConsumptionRequestJson), 'A resolved model name is required.');
    end;

    [Test]
    procedure ConsumptionJsonWithInvalidTokenCountsIsRejected()
    var
        ExpenseConsumptionHandler: Codeunit "Expense Consumption Handler";
        AiConsumptionRequestJson: JsonObject;
        ModelJson: JsonObject;
        InvalidValues: JsonArray;
        InvalidValue: JsonToken;
        FieldNames: List of [Text];
        FieldName: Text;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] Every token count must be a nonnegative JSON whole number
        Initialize();

        // [GIVEN] Invalid numeric, string, null, boolean, object, and array values
        InvalidValues.ReadFrom('[-1, 0.5, "12", null, true, {}, []]');
        FieldNames.Add('inputTokenCount');
        FieldNames.Add('outputTokenCount');
        FieldNames.Add('promptCacheReadTokenCount');
        FieldNames.Add('promptCacheCreationTokenCount');
        foreach FieldName in FieldNames do begin
            AiConsumptionRequestJson := CreateValidConsumptionJson();
            ModelJson := AiConsumptionRequestJson.GetObject('model');
            ModelJson.Remove(FieldName);
            Assert.IsFalse(ExpenseConsumptionHandler.ValidateConsumptionJson(AiConsumptionRequestJson), 'Missing ' + FieldName + ' must be rejected.');
            foreach InvalidValue in InvalidValues do begin
                ModelJson.Add(FieldName, InvalidValue);
                // [WHEN] [THEN] Invalid counts are rejected without conversion errors
                Assert.IsFalse(ExpenseConsumptionHandler.ValidateConsumptionJson(AiConsumptionRequestJson), 'Invalid ' + FieldName + ' must be rejected.');
                ModelJson.Remove(FieldName);
            end;
        end;
    end;

    [Test]
    procedure ConsumptionJsonWithBlankModelNameIsRejected()
    var
        ExpenseConsumptionHandler: Codeunit "Expense Consumption Handler";
        AiConsumptionRequestJson: JsonObject;
        ModelJson: JsonObject;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] A blank model name isn't a valid billing resource
        Initialize();

        // [GIVEN] A request with a whitespace-only model name
        AiConsumptionRequestJson := CreateValidConsumptionJson();
        ModelJson := AiConsumptionRequestJson.GetObject('model');
        ModelJson.Replace('modelResolvedName', ' ');

        // [WHEN] The consumption JSON is validated
        // [THEN] The request is rejected without a conversion error
        Assert.IsFalse(ExpenseConsumptionHandler.ValidateConsumptionJson(AiConsumptionRequestJson), 'A blank model name must be rejected.');
    end;

    [Test]
    procedure ConsumptionJsonWithNonTextModelNameIsRejected()
    var
        ExpenseConsumptionHandler: Codeunit "Expense Consumption Handler";
        AiConsumptionRequestJson: JsonObject;
        ModelJson: JsonObject;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] A model name must be a JSON string
        Initialize();

        // [GIVEN] A numeric model name
        AiConsumptionRequestJson := CreateValidConsumptionJson();
        ModelJson := AiConsumptionRequestJson.GetObject('model');
        ModelJson.Replace('modelResolvedName', 123);

        // [WHEN] The consumption JSON is validated
        // [THEN] The request is rejected
        Assert.IsFalse(ExpenseConsumptionHandler.ValidateConsumptionJson(AiConsumptionRequestJson), 'A numeric model name must be rejected.');
    end;

    [Test]
    procedure ConsumptionJsonWithNullModelNameIsRejected()
    var
        ExpenseConsumptionHandler: Codeunit "Expense Consumption Handler";
        AiConsumptionRequestJson: JsonObject;
        ModelJson: JsonObject;
        NullValue: JsonValue;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] A null model name is rejected without a conversion error
        Initialize();

        // [GIVEN] A null model name
        AiConsumptionRequestJson := CreateValidConsumptionJson();
        ModelJson := AiConsumptionRequestJson.GetObject('model');
        NullValue.SetValueToNull();
        ModelJson.Replace('modelResolvedName', NullValue);

        // [WHEN] The consumption JSON is validated
        // [THEN] The request is rejected without a conversion error
        Assert.IsFalse(ExpenseConsumptionHandler.ValidateConsumptionJson(AiConsumptionRequestJson), 'A null model name must be rejected.');
    end;

    [Test]
    procedure TrialQuotaIsFiftyExpenses()
    var
        ExpenseConsumptionHandler: Codeunit "Expense Consumption Handler";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] The Expense Agent trial includes fifty expenses
        Initialize();

        // [WHEN] The trial quota is retrieved
        // [THEN] The quota is fifty expenses
        Assert.AreEqual(50, ExpenseConsumptionHandler.TrialQuota(), 'The Expense Agent trial quota should be fifty expenses.');
    end;

    [Test]
    procedure LogConsumptionV2WithoutExpenseUserEntraIdIsRejected()
    var
        ExpenseUser: Record "Expense User";
        ExpenseUserConsAPI: Page "Expense User Cons. API";
        AiConsumptionRequestJson: JsonObject;
        AiConsumptionRequest: Text;
        ExpenseUserEntraId: Guid;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] V2 consumption without an Expense User Entra ID is rejected
        Initialize();

        // [GIVEN] Expense User "U" and a valid V2 consumption request
        LibraryExpense.CreateExpenseUser(ExpenseUser);
        ExpenseUserConsAPI.SetRecord(ExpenseUser);
        AiConsumptionRequestJson := CreateValidConsumptionJson();
        AiConsumptionRequestJson.WriteTo(AiConsumptionRequest);

        // [WHEN] Consumption is logged without an Expense User Entra ID
        asserterror ExpenseUserConsAPI.LogAIConsumptionV2(
            AiConsumptionRequest, CreateGuid(), CreateGuid(), 'Processed expense', ExpenseUserEntraId,
            Enum::"Expense Agent Cons. Source"::Expense, CreateGuid(), 'PROCESS EXPENSE');

        // [THEN] The request is rejected before consumption is logged
        Assert.ExpectedError('Expense User Entra ID must be provided.');
        Assert.ExpectedErrorCode('Dialog');
    end;

    [Test]
    procedure LoggingConsumptionCreatesEnvironmentConsumption()
    var
        ExpenseAgentEnvConsumption: Record "Expense Agent Env. Consumption";
        ExpenseUser: Record "Expense User";
        ExpenseConsumptionHandler: Codeunit "Expense Consumption Handler";
        ExpenseAgentQuotaMock: Codeunit "Expense Agent Quota Mock";
        ConsumptionSourceSystemId: Guid;
        ConsumptionId: Guid;
        ExpectedUniqueId: Text[1024];
        Operation: Code[50];
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] Logging consumption creates an environment consumption record
        Initialize();
        ExpenseAgentQuotaMock.SetTrialQuota(1);
        ExpenseConsumptionHandler.SetQuotaProvider(ExpenseAgentQuotaMock);

        // [GIVEN] Expense User "U" and an expense source
        LibraryExpense.CreateExpenseUser(ExpenseUser);
        ConsumptionSourceSystemId := CreateGuid();
        Operation := 'TODO policy eval';

        // [WHEN] Consumption is logged
        ConsumptionId := ExpenseConsumptionHandler.LogAIConsumption(
            1, Enum::"Copilot Quota Usage Type"::"Autonomous Action", 'Processed expense', 'Processed expense',
            Enum::"Expense Agent Cons. Source"::Expense, ConsumptionSourceSystemId, Operation, ExpenseUser."No.");

        // [THEN] One environment consumption record contains the source details and numeric capability ID
        ExpenseAgentEnvConsumption.GetBySystemId(ConsumptionId);
        ExpectedUniqueId := CopyStr(
            UpperCase(StrSubstNo('6968-1-%1-%2', Format(ConsumptionSourceSystemId, 0, 9), Format(Operation, 0, 9))),
            1, MaxStrLen(ExpectedUniqueId));
        VerifyEnvironmentConsumption(
            ExpenseAgentEnvConsumption, ExpectedUniqueId, ExpenseUser."No.", ConsumptionSourceSystemId, Operation);
    end;

    [Test]
    procedure LoggingSameConsumptionTwiceIsIdempotent()
    var
        ExpenseAgentEnvConsumption: Record "Expense Agent Env. Consumption";
        ExpenseUser: Record "Expense User";
        ExpenseConsumptionHandler: Codeunit "Expense Consumption Handler";
        ExpenseAgentQuotaMock: Codeunit "Expense Agent Quota Mock";
        ConsumptionSourceSystemId: Guid;
        FirstConsumptionId: Guid;
        SecondConsumptionId: Guid;
        Operation: Code[50];
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] Logging the same consumption twice returns the existing record
        Initialize();
        ExpenseAgentQuotaMock.SetTrialQuota(2);
        ExpenseConsumptionHandler.SetQuotaProvider(ExpenseAgentQuotaMock);

        // [GIVEN] Expense User "U" and a logged expense consumption
        LibraryExpense.CreateExpenseUser(ExpenseUser);
        ConsumptionSourceSystemId := CreateGuid();
        Operation := 'TODO policy eval';
        FirstConsumptionId := ExpenseConsumptionHandler.LogAIConsumption(
            1, Enum::"Copilot Quota Usage Type"::"Autonomous Action", 'Processed expense', 'Processed expense',
            Enum::"Expense Agent Cons. Source"::Expense, ConsumptionSourceSystemId, Operation, ExpenseUser."No.");

        // [WHEN] The same consumption is logged again
        SecondConsumptionId := ExpenseConsumptionHandler.LogAIConsumption(
            1, Enum::"Copilot Quota Usage Type"::"Autonomous Action", 'Processed expense', 'Processed expense',
            Enum::"Expense Agent Cons. Source"::Expense, ConsumptionSourceSystemId, Operation, ExpenseUser."No.");

        // [THEN] The existing record is returned without creating another record
        Assert.AreEqual(FirstConsumptionId, SecondConsumptionId, 'Repeated consumption should return the existing environment consumption record.');
        ExpenseAgentEnvConsumption.SetRange("Consumption Source Type", Enum::"Expense Agent Cons. Source"::Expense);
        ExpenseAgentEnvConsumption.SetRange("Consumption Source System ID", ConsumptionSourceSystemId);
        ExpenseAgentEnvConsumption.SetRange("Consumption Source Operation", Operation);
        Assert.AreEqual(1, ExpenseAgentEnvConsumption.Count(), 'Repeated consumption should create one environment consumption record.');
    end;

    [Test]
    procedure LoggingDifferentOperationsCreatesDistinctConsumptions()
    var
        ExpenseAgentEnvConsumption: Record "Expense Agent Env. Consumption";
        ExpenseUser: Record "Expense User";
        ExpenseConsumptionHandler: Codeunit "Expense Consumption Handler";
        ExpenseAgentQuotaMock: Codeunit "Expense Agent Quota Mock";
        ConsumptionSourceSystemId: Guid;
        FirstConsumptionId: Guid;
        SecondConsumptionId: Guid;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] Logging different operations for one source creates distinct records
        Initialize();
        ExpenseAgentQuotaMock.SetTrialQuota(2);
        ExpenseConsumptionHandler.SetQuotaProvider(ExpenseAgentQuotaMock);

        // [GIVEN] Expense User "U" and an expense source
        LibraryExpense.CreateExpenseUser(ExpenseUser);
        ConsumptionSourceSystemId := CreateGuid();

        // [WHEN] Two different operations are logged for the source
        FirstConsumptionId := ExpenseConsumptionHandler.LogAIConsumption(
            1, Enum::"Copilot Quota Usage Type"::"Autonomous Action", 'Evaluated policy', 'Evaluated policy',
            Enum::"Expense Agent Cons. Source"::Expense, ConsumptionSourceSystemId, 'TODO policy eval', ExpenseUser."No.");
        SecondConsumptionId := ExpenseConsumptionHandler.LogAIConsumption(
            1, Enum::"Copilot Quota Usage Type"::"Autonomous Action", 'Processed expense', 'Processed expense',
            Enum::"Expense Agent Cons. Source"::Expense, ConsumptionSourceSystemId, 'PROCESS EXPENSE', ExpenseUser."No.");

        // [THEN] Two distinct environment consumption records are created
        Assert.AreNotEqual(FirstConsumptionId, SecondConsumptionId, 'Different operations should create distinct environment consumption records.');
        ExpenseAgentEnvConsumption.SetRange("Consumption Source Type", Enum::"Expense Agent Cons. Source"::Expense);
        ExpenseAgentEnvConsumption.SetRange("Consumption Source System ID", ConsumptionSourceSystemId);
        Assert.AreEqual(2, ExpenseAgentEnvConsumption.Count(), 'Different operations should create two environment consumption records.');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure V2ReportingPreservesContextAndSkipsCompletedReplay()
    var
        ExpenseAgentEnvConsumption: Record "Expense Agent Env. Consumption";
        TempUserAIConsumptionData: Record "User AI Consumption Data" temporary;
        ExpenseConsumptionHandler: Codeunit "Expense Consumption Handler";
        ExpenseAgentQuotaMock: Codeunit "Expense Agent Quota Mock";
        ConsumptionId: Guid;
        SourceId: Guid;
        SessionId: Guid;
        InteractionId: Guid;
        PrincipalId: Guid;
        ActualConsumptionId: Guid;
        ActualSessionId: Guid;
        ActualInteractionId: Guid;
        ActualPrincipalId: Guid;
        DisplayName: Text;
        Payload: Text;
        IsTrial: Boolean;
        PayloadJson: JsonObject;
    begin
        // [SCENARIO] V2 forwards model usage and caller identity once, without implying billing completion
        Initialize();
        ExpenseConsumptionHandler.SetQuotaProvider(ExpenseAgentQuotaMock);
        SourceId := CreateGuid();
        SessionId := CreateGuid();
        InteractionId := CreateGuid();
        PrincipalId := CreateGuid();

        // [WHEN] Paid V2 usage is reported and the completed request is replayed
        ConsumptionId := ExpenseConsumptionHandler.LogAIConsumptionV2(CreateValidConsumptionJson(), 'Processed expense',
            Enum::"Expense Agent Cons. Source"::Expense, SourceId, 'PROCESS', 'V2 TEST', SessionId, InteractionId, PrincipalId, 'Expense user');
        Assert.AreEqual(ConsumptionId, ExpenseConsumptionHandler.LogAIConsumptionV2(CreateValidConsumptionJson(), 'Processed expense',
            Enum::"Expense Agent Cons. Source"::Expense, SourceId, 'PROCESS', 'V2 TEST', SessionId, InteractionId, PrincipalId, 'Expense user'),
            'Replay must return the original companion ID.');
        ExpenseAgentQuotaMock.GetLastV2Record(ActualConsumptionId, ActualSessionId, ActualInteractionId, ActualPrincipalId, DisplayName, Payload, IsTrial);

        // [THEN] Only V2 received usage, with the supplied identity and stable IDs
        Assert.AreEqual(1, ExpenseAgentQuotaMock.GetV2ReportCount(), 'Completed handoffs must not be submitted again.');
        Assert.AreEqual(0, ExpenseAgentQuotaMock.GetPaidReportCount(), 'V2 must never report to V1.');
        Assert.AreEqual(ConsumptionId, ActualConsumptionId, 'The platform ID must match the persisted companion.');
        Assert.AreEqual(SessionId, ActualSessionId, 'The conversation ID must be forwarded.');
        Assert.AreEqual(InteractionId, ActualInteractionId, 'The turn ID must be forwarded.');
        Assert.AreEqual(PrincipalId, ActualPrincipalId, 'The supplied principal must be forwarded.');
        Assert.AreEqual('Expense user', DisplayName, 'The expense user name must be forwarded.');
        Assert.IsFalse(IsTrial, 'Exhausted trial quota must produce paid V2 usage.');
        PayloadJson.ReadFrom(Payload);
        Assert.IsTrue(PayloadJson.Contains('model'), 'The platform payload must contain model usage.');
        Assert.IsFalse(PayloadJson.Contains('v1'), 'The platform payload must not contain legacy usage.');
        ExpenseAgentEnvConsumption.GetBySystemId(ConsumptionId);
        Assert.IsTrue(ExpenseAgentEnvConsumption."V2 Handoff Completed", 'A normal return completes the handoff.');
        Assert.IsFalse(ExpenseAgentEnvConsumption.GetBillingDetails(TempUserAIConsumptionData), 'Handoff alone must not fabricate a platform ledger entry.');
        Assert.IsFalse(TempUserAIConsumptionData."Processed For Billing", 'Handoff isn't billing completion.');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure V2TrialCountsOnlyExactProcessOperations()
    var
        ExpenseConsumptionHandler: Codeunit "Expense Consumption Handler";
        ExpenseAgentQuotaMock: Codeunit "Expense Agent Quota Mock";
        Operation: Code[50];
        Operations: List of [Code[50]];
    begin
        // [SCENARIO] Every V2 trial operation is recorded, but only PROCESS consumes the feature trial
        Initialize();
        ExpenseAgentQuotaMock.SetTrialQuota(2);
        ExpenseConsumptionHandler.SetQuotaProvider(ExpenseAgentQuotaMock);
        Operations.Add('PROCESS');
        Operations.Add('PROCESS EXPENSE');
        Operations.Add('PE:POLICY');

        // [WHEN] Processing and non-processing operations report model usage
        foreach Operation in Operations do
            ExpenseConsumptionHandler.LogAIConsumptionV2(CreateValidConsumptionJson(), 'Trial usage',
                Enum::"Expense Agent Cons. Source"::Expense, CreateGuid(), Operation, 'V2 TEST', CreateGuid(), CreateGuid(), CreateGuid(), 'Expense user');

        // [THEN] All are V2 handoffs; only exact PROCESS decremented the trial
        Assert.AreEqual(3, ExpenseAgentQuotaMock.GetV2ReportCount(), 'All nonzero V2 usage must be recorded.');
        Assert.AreEqual(1, ExpenseAgentQuotaMock.GetTrialReportCount(), 'Only exact PROCESS must count.');
        Assert.AreEqual(1, ExpenseAgentQuotaMock.GetRemainingTrialQuota(), 'Non-processing usage must not consume feature quota.');
        Assert.AreEqual(0, ExpenseAgentQuotaMock.GetPaidReportCount(), 'Trial usage must not use legacy paid reporting.');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure V2SkipsZeroUsageButRecordsCacheOnlyUsage()
    var
        ExpenseAgentEnvConsumption: Record "Expense Agent Env. Consumption";
        ExpenseConsumptionHandler: Codeunit "Expense Consumption Handler";
        ExpenseAgentQuotaMock: Codeunit "Expense Agent Quota Mock";
        PayloadJson: JsonObject;
        ModelJson: JsonObject;
        EmptyId: Guid;
    begin
        // [SCENARIO] Zero usage creates no companion, while cache usage is billable usage
        Initialize();
        ExpenseConsumptionHandler.SetQuotaProvider(ExpenseAgentQuotaMock);
        PayloadJson := CreateValidConsumptionJson();
        ModelJson := PayloadJson.GetObject('model');
        ModelJson.Replace('inputTokenCount', 0);
        ModelJson.Replace('outputTokenCount', 0);

        // [WHEN] A request with four zero counters is reported
        Assert.AreEqual(EmptyId, ExpenseConsumptionHandler.LogAIConsumptionV2(PayloadJson, 'No usage',
            Enum::"Expense Agent Cons. Source"::Expense, CreateGuid(), 'PROCESS', 'V2 TEST', CreateGuid(), CreateGuid(), CreateGuid(), 'Expense user'),
            'Zero usage must return an empty ID.');
        Assert.AreEqual(0, ExpenseAgentEnvConsumption.Count(), 'Zero usage must not create a companion.');

        // [WHEN] Only the cache creation counter becomes nonzero
        ModelJson.Replace('promptCacheCreationTokenCount', 1);
        ExpenseConsumptionHandler.LogAIConsumptionV2(PayloadJson, 'Cache usage',
            Enum::"Expense Agent Cons. Source"::Expense, CreateGuid(), 'PROCESS', 'V2 TEST', CreateGuid(), CreateGuid(), CreateGuid(), 'Expense user');

        // [THEN] Cache usage is forwarded once to V2
        Assert.AreEqual(1, ExpenseAgentQuotaMock.GetV2ReportCount(), 'Nonzero cache usage must not be skipped.');
        Assert.AreEqual(0, ExpenseAgentQuotaMock.GetPaidReportCount(), 'Zero usage must not fall back to V1.');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure V2RecorderErrorRetainsRetryIdentity()
    begin
        // [SCENARIO] A recorder error leaves a durable pending companion and doesn't fall back to V1
        VerifyV2RetryAfterError(false);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure V2TrialErrorRetainsRetryIdentity()
    begin
        // [SCENARIO] A trial error retries the same V2 and trial IDs without reclassifying the event
        VerifyV2RetryAfterError(true);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure ConsumptionCannotSwitchReportingVersions()
    var
        ExpenseConsumptionHandler: Codeunit "Expense Consumption Handler";
        ExpenseAgentQuotaMock: Codeunit "Expense Agent Quota Mock";
        V1SourceId: Guid;
        V2SourceId: Guid;
    begin
        // [SCENARIO] A source already submitted to one version cannot be charged through the other
        Initialize();
        ExpenseConsumptionHandler.SetQuotaProvider(ExpenseAgentQuotaMock);
        V1SourceId := CreateGuid();
        V2SourceId := CreateGuid();
        ExpenseConsumptionHandler.LogAIConsumption(1, Enum::"Copilot Quota Usage Type"::"Autonomous Action", 'Legacy', 'Legacy',
            Enum::"Expense Agent Cons. Source"::Expense, V1SourceId, 'PROCESS', 'V2 TEST');

        // [WHEN] V2 is called for a legacy source
        asserterror ExpenseConsumptionHandler.LogAIConsumptionV2(CreateValidConsumptionJson(), 'Model usage',
            Enum::"Expense Agent Cons. Source"::Expense, V1SourceId, 'PROCESS', 'V2 TEST', CreateGuid(), CreateGuid(), CreateGuid(), 'Expense user');
        Assert.ExpectedError('This consumption was submitted through a different reporting version.');

        ExpenseConsumptionHandler.LogAIConsumptionV2(CreateValidConsumptionJson(), 'Model usage',
            Enum::"Expense Agent Cons. Source"::Expense, V2SourceId, 'PROCESS', 'V2 TEST', CreateGuid(), CreateGuid(), CreateGuid(), 'Expense user');

        // [WHEN] V1 is called for a V2 source
        asserterror ExpenseConsumptionHandler.LogAIConsumption(1, Enum::"Copilot Quota Usage Type"::"Autonomous Action", 'Legacy', 'Legacy',
            Enum::"Expense Agent Cons. Source"::Expense, V2SourceId, 'PROCESS', 'V2 TEST');
        Assert.ExpectedError('This consumption was submitted through a different reporting version.');

        // [THEN] Each generation received only its original event
        Assert.AreEqual(1, ExpenseAgentQuotaMock.GetPaidReportCount(), 'The V2 source must not reach V1.');
        Assert.AreEqual(1, ExpenseAgentQuotaMock.GetV2ReportCount(), 'The V1 source must not reach V2.');
    end;

    [Test]
    procedure V2BillingReadsOnlyItsLedgerAndLoadsDescriptionOnDemand()
    var
        ExpenseAgentEnvConsumption: Record "Expense Agent Env. Consumption";
        AIConsumptionLogEntry: Record "AI Consumption Log Entry";
        UserAIConsumptionData: Record "User AI Consumption Data";
        TempUserAIConsumptionData: Record "User AI Consumption Data" temporary;
        DescriptionOutStream: OutStream;
    begin
        // [SCENARIO] V2 readback never substitutes V1 billing or a completed handoff for platform reporting
        Initialize();
        ExpenseAgentEnvConsumption."Consumption Unique ID" := Format(CreateGuid());
        ExpenseAgentEnvConsumption."V2 Consumption" := true;
        ExpenseAgentEnvConsumption."V2 Handoff Completed" := true;
        ExpenseAgentEnvConsumption."Source Company Name" := CopyStr(CompanyName(), 1, MaxStrLen(ExpenseAgentEnvConsumption."Source Company Name"));
        ExpenseAgentEnvConsumption.Insert();
        UserAIConsumptionData."Unique Id" := ExpenseAgentEnvConsumption."Consumption Unique ID";
        UserAIConsumptionData."Copilot Credits" := 99;
        UserAIConsumptionData.Insert();
        TempUserAIConsumptionData.Actions := 'Previous row';

        // [WHEN] Only the wrong ledger has a matching entry
        Assert.IsFalse(ExpenseAgentEnvConsumption.GetBillingDetails(TempUserAIConsumptionData), 'V2 must not fall back to V1 readback.');
        Assert.AreEqual(0, TempUserAIConsumptionData."Copilot Credits", 'Missing V2 entries must clear previous credits.');
        Assert.AreEqual('', ExpenseAgentEnvConsumption.GetBillingDescription(), 'Missing V2 entries must not use a V1 description.');

        AIConsumptionLogEntry.SystemId := ExpenseAgentEnvConsumption.SystemId;
        AIConsumptionLogEntry."AI Credits" := 3.5;
        AIConsumptionLogEntry."Reporting State" := Enum::"AI Consumption Reporting State"::Pending;
        AIConsumptionLogEntry.Description.CreateOutStream(DescriptionOutStream, TextEncoding::UTF8);
        DescriptionOutStream.WriteText('Model usage description');
        Clear(DescriptionOutStream);
        AIConsumptionLogEntry.Insert(false, true);

        // [WHEN] The real V2 entry becomes readable
        Assert.IsTrue(ExpenseAgentEnvConsumption.GetBillingDetails(TempUserAIConsumptionData), 'V2 must resolve the companion GUID.');
        Assert.AreEqual(3.5, TempUserAIConsumptionData."Copilot Credits", 'Only V2 credits must be shown.');
        Assert.AreEqual('', TempUserAIConsumptionData.Actions, 'V2 must not invent legacy action text.');
        Assert.AreEqual('', TempUserAIConsumptionData."Copilot Studio Feature", 'V2 must not invent legacy feature quantities.');
        Assert.IsFalse(TempUserAIConsumptionData.Description.HasValue(), 'List readback must not load descriptions.');
        Assert.IsFalse(TempUserAIConsumptionData."Processed For Billing", 'A handoff with pending platform reporting isn't billed.');
        Assert.AreEqual('Model usage description', ExpenseAgentEnvConsumption.GetBillingDescription(), 'Drilldown must load the V2 description.');
        AIConsumptionLogEntry."Reporting State" := Enum::"AI Consumption Reporting State"::Completed;
        AIConsumptionLogEntry.Modify();
        ExpenseAgentEnvConsumption.GetBillingDetails(TempUserAIConsumptionData);
        Assert.IsTrue(TempUserAIConsumptionData."Processed For Billing", 'Only completed platform reporting sets the billing flag.');
    end;

    [Test]
    procedure V1BillingDetailsRemainAvailable()
    var
        ExpenseAgentEnvConsumption: Record "Expense Agent Env. Consumption";
        UserAIConsumptionData: Record "User AI Consumption Data";
        TempUserAIConsumptionData: Record "User AI Consumption Data" temporary;
        DescriptionOutStream: OutStream;
    begin
        // [SCENARIO] Legacy summaries and descriptions still resolve by their original text key
        Initialize();
        ExpenseAgentEnvConsumption."Consumption Unique ID" := Format(CreateGuid());
        ExpenseAgentEnvConsumption.Insert();
        UserAIConsumptionData."Unique Id" := ExpenseAgentEnvConsumption."Consumption Unique ID";
        UserAIConsumptionData.Actions := 'Legacy action';
        UserAIConsumptionData."Copilot Credits" := 7;
        UserAIConsumptionData."Copilot Studio Feature Quantity" := 2;
        UserAIConsumptionData.Description.CreateOutStream(DescriptionOutStream, TextEncoding::UTF8);
        DescriptionOutStream.WriteText('Legacy description');
        Clear(DescriptionOutStream);
        UserAIConsumptionData.Insert();

        // [WHEN] [THEN] The legacy values are preserved
        Assert.IsTrue(ExpenseAgentEnvConsumption.GetBillingDetails(TempUserAIConsumptionData), 'V1 must still resolve by text key.');
        Assert.AreEqual(7, TempUserAIConsumptionData."Copilot Credits", 'V1 credits must be unchanged.');
        Assert.AreEqual('Legacy action', TempUserAIConsumptionData.Actions, 'V1 actions must be unchanged.');
        Assert.AreEqual(2, TempUserAIConsumptionData."Copilot Studio Feature Quantity", 'V1 quantities must be unchanged.');
        Assert.AreEqual('Legacy description', ExpenseAgentEnvConsumption.GetBillingDescription(), 'V1 descriptions must remain available.');
    end;

    local procedure VerifyV2RetryAfterError(FailTrialReporting: Boolean)
    var
        ExpenseAgentEnvConsumption: Record "Expense Agent Env. Consumption";
        ExpenseConsumptionHandler: Codeunit "Expense Consumption Handler";
        ExpenseAgentQuotaMock: Codeunit "Expense Agent Quota Mock";
        SourceId: Guid;
        ConsumptionId: Guid;
        RetryId: Guid;
        SessionId: Guid;
        InteractionId: Guid;
        PrincipalId: Guid;
    begin
        Initialize();
        ExpenseAgentQuotaMock.SetTrialQuota(1);
        ExpenseAgentQuotaMock.FailNextReporting(FailTrialReporting);
        ExpenseConsumptionHandler.SetQuotaProvider(ExpenseAgentQuotaMock);
        SourceId := CreateGuid();
        SessionId := CreateGuid();
        InteractionId := CreateGuid();
        PrincipalId := CreateGuid();

        // [WHEN] Recording or trial reporting throws after the companion was committed
        asserterror ExpenseConsumptionHandler.LogAIConsumptionV2(CreateValidConsumptionJson(), 'Trial usage',
            Enum::"Expense Agent Cons. Source"::Expense, SourceId, 'PROCESS', 'V2 TEST', SessionId, InteractionId, PrincipalId, 'Expense user');
        Assert.ExpectedError('Mock consumption reporting failed.');
        ExpenseAgentEnvConsumption.SetRange("Consumption Source System ID", SourceId);
        ExpenseAgentEnvConsumption.FindFirst();
        ConsumptionId := ExpenseAgentEnvConsumption.SystemId;
        Assert.IsFalse(ExpenseAgentEnvConsumption."V2 Handoff Completed", 'An error must leave the companion pending.');
        ExpenseAgentQuotaMock.SetTrialQuota(0);

        // [WHEN] The same source is retried after trial exhaustion
        RetryId := ExpenseConsumptionHandler.LogAIConsumptionV2(CreateValidConsumptionJson(), 'Trial usage',
            Enum::"Expense Agent Cons. Source"::Expense, SourceId, 'PROCESS', 'V2 TEST', SessionId, InteractionId, PrincipalId, 'Expense user');

        // [THEN] The durable ID and trial classification are reused, with no V1 submission
        Assert.AreEqual(ConsumptionId, RetryId, 'Retry must reuse the persisted ID.');
        Assert.AreEqual(ConsumptionId, ExpenseAgentQuotaMock.GetLastV2ConsumptionId(), 'The recorder must reuse the persisted ID.');
        Assert.AreEqual(ConsumptionId, ExpenseAgentQuotaMock.GetLastTrialConsumptionId(), 'Trial accounting must reuse the same idempotency ID.');
        ExpenseAgentEnvConsumption.GetBySystemId(RetryId);
        Assert.IsTrue(ExpenseAgentEnvConsumption."Is Feature Trial", 'Retry must preserve the original trial classification.');
        Assert.IsTrue(ExpenseAgentEnvConsumption."V2 Handoff Completed", 'Successful retry must complete the handoff.');
        Assert.AreEqual(2, ExpenseAgentQuotaMock.GetV2ReportCount(), 'Retry must resubmit to V2 with the same consumption ID.');
        Assert.AreEqual(0, ExpenseAgentQuotaMock.GetPaidReportCount(), 'Errors must never trigger V1 fallback.');
    end;

    local procedure Initialize()
    var
        ExpenseAgentEnvConsumption: Record "Expense Agent Env. Consumption";
        EnvironmentInfoTestLibrary: Codeunit "Environment Info Test Library";
        InstallExpenseAgentSetup: Codeunit "Install Expense Agent Setup";
    begin
        LibraryTestInitialize.OnTestInitialize(Codeunit::"Expense Consumption Test");
        EnvironmentInfoTestLibrary.SetTestabilitySoftwareAsAService(true);
        InstallExpenseAgentSetup.RegisterCapability();
        EnvironmentInfoTestLibrary.SetTestabilitySoftwareAsAService(false);

        ExpenseAgentEnvConsumption.DeleteAll();
        if IsInitialized then
            exit;

        LibraryTestInitialize.OnBeforeTestSuiteInitialize(Codeunit::"Expense Consumption Test");
        LibraryExpense.SetupNumberSeriesInExpenseMgmt();
        IsInitialized := true;
        LibraryTestInitialize.OnAfterTestSuiteInitialize(Codeunit::"Expense Consumption Test");
    end;

    local procedure CreateValidConsumptionJson() AiConsumptionRequestJson: JsonObject
    var
        ModelJson: JsonObject;
    begin
        ModelJson.Add('modelResolvedName', 'claude-opus-4-7');
        ModelJson.Add('inputTokenCount', 1200);
        ModelJson.Add('outputTokenCount', 600);
        ModelJson.Add('promptCacheReadTokenCount', 0);
        ModelJson.Add('promptCacheCreationTokenCount', 0);

        AiConsumptionRequestJson.Add('model', ModelJson);
    end;

    local procedure VerifyEnvironmentConsumption(
        ExpenseAgentEnvConsumption: Record "Expense Agent Env. Consumption";
        ExpectedUniqueId: Text;
        ExpenseUserNo: Code[20];
        ConsumptionSourceSystemId: Guid;
        Operation: Code[50])
    begin
        Assert.AreEqual(ExpectedUniqueId, ExpenseAgentEnvConsumption."Consumption Unique ID", 'The consumption unique ID is incorrect.');
        Assert.AreEqual(ExpenseUserNo, ExpenseAgentEnvConsumption."Expense User No.", 'The expense user number is incorrect.');
        Assert.AreEqual(Enum::"Expense Agent Cons. Source"::Expense, ExpenseAgentEnvConsumption."Consumption Source Type", 'The consumption source type is incorrect.');
        Assert.AreEqual(ConsumptionSourceSystemId, ExpenseAgentEnvConsumption."Consumption Source System ID", 'The consumption source system ID is incorrect.');
        Assert.AreEqual(Operation, ExpenseAgentEnvConsumption."Consumption Source Operation", 'The consumption source operation is incorrect.');
    end;
}
