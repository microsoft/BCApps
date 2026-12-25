// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Test.ExpenseAgent;

using Microsoft.ExpenseAgent;
using System.AI;

codeunit 148298 "Expense Quota Test"
{
    Subtype = Test;
    TestType = UnitTest;
    TestPermissions = Disabled;
    Permissions = tabledata "Expense Agent Env. Consumption" = rimd;

    var
        Assert: Codeunit Assert;

    [Test]
    procedure RetryingTrialConsumptionAfterExhaustionDoesNotChargePaidQuota()
    var
        ExpenseAgentEnvConsumption: Record "Expense Agent Env. Consumption";
        ExpenseConsumptionHandler: Codeunit "Expense Consumption Handler";
        ExpenseAgentQuotaMock: Codeunit "Expense Agent Quota Mock";
        ConsumptionSourceSystemId: Guid;
        FirstConsumptionId: Guid;
        SecondConsumptionId: Guid;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] Retrying the final trial expense does not report paid consumption
        InitializeQuotaProvider(ExpenseConsumptionHandler, ExpenseAgentQuotaMock, 1, true, false);
        ConsumptionSourceSystemId := CreateGuid();

        FirstConsumptionId := ExpenseConsumptionHandler.LogAIConsumption(
            1, Enum::"Copilot Quota Usage Type"::"Autonomous Action", 'Processed expense', 'Processed expense',
            Enum::"Expense Agent Cons. Source"::Expense, ConsumptionSourceSystemId, 'PROCESS EXPENSE', 'QUOTA TEST');
        Assert.AreEqual(0, ExpenseAgentQuotaMock.GetRemainingTrialQuota(), 'The first consumption should exhaust the trial quota.');
        Assert.AreEqual(1, ExpenseAgentQuotaMock.GetTrialReportCount(), 'The first consumption should be reported as trial usage.');

        SecondConsumptionId := ExpenseConsumptionHandler.LogAIConsumption(
            1, Enum::"Copilot Quota Usage Type"::"Autonomous Action", 'Processed expense', 'Processed expense',
            Enum::"Expense Agent Cons. Source"::Expense, ConsumptionSourceSystemId, 'PROCESS EXPENSE', 'QUOTA TEST');

        Assert.AreEqual(FirstConsumptionId, SecondConsumptionId, 'The retry should return the original consumption ID.');
        ExpenseAgentEnvConsumption.GetBySystemId(SecondConsumptionId);
        Assert.IsTrue(ExpenseAgentEnvConsumption."Is Feature Trial", 'The retry should remain classified as trial consumption.');
        Assert.AreEqual(CompanyName(), ExpenseAgentEnvConsumption."Consumption Company Name", 'A V1 trial companion should retain the consumption company.');
        ExpenseAgentEnvConsumption.SetRange("Consumption Source System ID", ConsumptionSourceSystemId);
        Assert.AreEqual(1, ExpenseAgentEnvConsumption.Count(), 'The retry should not create another consumption record.');
        Assert.AreEqual(2, ExpenseAgentQuotaMock.GetTrialReportCount(), 'The retry should use trial reporting.');
        Assert.AreEqual(FirstConsumptionId, ExpenseAgentQuotaMock.GetLastTrialConsumptionId(), 'Trial reporting should reuse the original idempotency ID.');
        Assert.AreEqual(50, ExpenseAgentQuotaMock.GetLastTrialQuota(), 'Trial reporting should use the configured trial limit.');
        Assert.AreEqual(0, ExpenseAgentQuotaMock.GetRemainingTrialQuota(), 'The retry should not consume additional trial quota.');
        Assert.AreEqual(0, ExpenseAgentQuotaMock.GetPaidReportCount(), 'The trial retry must not report paid consumption.');
    end;

    [Test]
    procedure RetryingPaidConsumptionWithTrialQuotaDoesNotChangeClassification()
    var
        ExpenseAgentEnvConsumption: Record "Expense Agent Env. Consumption";
        ExpenseConsumptionHandler: Codeunit "Expense Consumption Handler";
        ExpenseAgentQuotaMock: Codeunit "Expense Agent Quota Mock";
        ConsumptionSourceSystemId: Guid;
        FirstConsumptionId: Guid;
        SecondConsumptionId: Guid;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] A paid consumption remains paid if trial quota becomes available before a retry
        InitializeQuotaProvider(ExpenseConsumptionHandler, ExpenseAgentQuotaMock, 0, true, false);
        ConsumptionSourceSystemId := CreateGuid();
        FirstConsumptionId := ExpenseConsumptionHandler.LogAIConsumption(
            1, Enum::"Copilot Quota Usage Type"::"Autonomous Action", 'Processed expense', 'Processed expense',
            Enum::"Expense Agent Cons. Source"::Expense, ConsumptionSourceSystemId, 'PROCESS EXPENSE', 'QUOTA TEST');
        Assert.AreEqual(1, ExpenseAgentQuotaMock.GetPaidReportCount(), 'The first consumption should use paid reporting.');

        ExpenseAgentQuotaMock.SetTrialQuota(1);
        SecondConsumptionId := ExpenseConsumptionHandler.LogAIConsumption(
            1, Enum::"Copilot Quota Usage Type"::"Autonomous Action", 'Processed expense', 'Processed expense',
            Enum::"Expense Agent Cons. Source"::Expense, ConsumptionSourceSystemId, 'PROCESS EXPENSE', 'QUOTA TEST');

        Assert.AreEqual(FirstConsumptionId, SecondConsumptionId, 'The retry should return the original consumption ID.');
        ExpenseAgentEnvConsumption.GetBySystemId(SecondConsumptionId);
        Assert.IsFalse(ExpenseAgentEnvConsumption."Is Feature Trial", 'The retry should remain classified as paid consumption.');
        Assert.AreEqual(CompanyName(), ExpenseAgentEnvConsumption."Consumption Company Name", 'A V1 paid companion should retain the consumption company.');
        ExpenseAgentEnvConsumption.SetRange("Consumption Source System ID", ConsumptionSourceSystemId);
        Assert.AreEqual(1, ExpenseAgentEnvConsumption.Count(), 'The retry should not create another consumption record.');
        Assert.AreEqual(2, ExpenseAgentQuotaMock.GetPaidReportCount(), 'The retry should continue using paid reporting.');
        Assert.AreEqual(0, ExpenseAgentQuotaMock.GetTrialReportCount(), 'The paid retry must not report trial consumption.');
        Assert.AreEqual(1, ExpenseAgentQuotaMock.GetRemainingTrialQuota(), 'The paid retry must not consume trial quota.');
    end;

    [Test]
    procedure CanConsumeWithOnlyTrialQuota()
    var
        ExpenseConsumptionHandler: Codeunit "Expense Consumption Handler";
        ExpenseAgentQuotaMock: Codeunit "Expense Agent Quota Mock";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] Trial quota permits consumption without paid quota
        InitializeQuotaProvider(ExpenseConsumptionHandler, ExpenseAgentQuotaMock, 1, false, false);

        Assert.IsTrue(ExpenseConsumptionHandler.CanConsume(), 'Trial quota should permit consumption without paid quota.');
        Assert.AreEqual(0, ExpenseAgentQuotaMock.GetPaidQuotaCheckCount(), 'Paid quota should not be queried while trial quota is available.');
    end;

    [Test]
    procedure CanConsumeWithOnlyPaidQuota()
    var
        ExpenseConsumptionHandler: Codeunit "Expense Consumption Handler";
        ExpenseAgentQuotaMock: Codeunit "Expense Agent Quota Mock";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] Paid quota permits consumption after trial exhaustion
        InitializeQuotaProvider(ExpenseConsumptionHandler, ExpenseAgentQuotaMock, 0, true, false);

        Assert.IsTrue(ExpenseConsumptionHandler.CanConsume(), 'Paid quota should permit consumption after trial exhaustion.');
        Assert.AreEqual(1, ExpenseAgentQuotaMock.GetPaidQuotaCheckCount(), 'Paid quota should be queried after trial exhaustion.');
    end;

    [Test]
    procedure CannotConsumeWithoutTrialOrPaidQuota()
    var
        ExpenseConsumptionHandler: Codeunit "Expense Consumption Handler";
        ExpenseAgentQuotaMock: Codeunit "Expense Agent Quota Mock";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] Consumption is unavailable when neither trial nor paid quota is available
        InitializeQuotaProvider(ExpenseConsumptionHandler, ExpenseAgentQuotaMock, 0, false, false);

        Assert.IsFalse(ExpenseConsumptionHandler.CanConsume(), 'Consumption should be unavailable without trial or paid quota.');
        Assert.AreEqual(1, ExpenseAgentQuotaMock.GetPaidQuotaCheckCount(), 'Paid quota should be queried before consumption is rejected.');
    end;

    [Test]
    procedure CanConsumeWithTrialAndPaidQuota()
    var
        ExpenseConsumptionHandler: Codeunit "Expense Consumption Handler";
        ExpenseAgentQuotaMock: Codeunit "Expense Agent Quota Mock";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] Trial quota takes precedence when both trial and paid quota are available
        InitializeQuotaProvider(ExpenseConsumptionHandler, ExpenseAgentQuotaMock, 1, true, false);

        Assert.IsTrue(ExpenseConsumptionHandler.CanConsume(), 'Available trial and paid quota should permit consumption.');
        Assert.AreEqual(0, ExpenseAgentQuotaMock.GetPaidQuotaCheckCount(), 'Paid quota should not be queried while trial quota is available.');
    end;

    [Test]
    procedure CanConsumeForEntraUserWithTrialQuota()
    var
        ExpenseConsumptionHandler: Codeunit "Expense Consumption Handler";
        ExpenseAgentQuotaMock: Codeunit "Expense Agent Quota Mock";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] Feature trial quota permits consumption without checking the principal's paid quota.
        // [GIVEN] Trial quota is available and paid quota is unavailable.
        InitializeQuotaProvider(ExpenseConsumptionHandler, ExpenseAgentQuotaMock, 1, false, true);

        // [WHEN] Quota is checked for an Entra principal.
        // [THEN] Consumption is allowed without checking paid quota or consuming trial quota.
        Assert.IsTrue(ExpenseConsumptionHandler.CanConsume(CreateGuid()), 'Trial quota should permit consumption for an Entra principal.');
        Assert.AreEqual(0, ExpenseAgentQuotaMock.GetPaidQuotaCheckCount(), 'Paid quota must not be queried while trial quota is available.');
        Assert.AreEqual(1, ExpenseAgentQuotaMock.GetRemainingTrialQuota(), 'Checking quota must not consume trial quota.');
    end;

    [Test]
    procedure CanConsumeForEntraUserWithPaidQuota()
    var
        ExpenseConsumptionHandler: Codeunit "Expense Consumption Handler";
        ExpenseAgentQuotaMock: Codeunit "Expense Agent Quota Mock";
        ConsumptionEntraPrincipalId: Guid;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] After trial exhaustion, the paid quota check receives the supplied Entra principal.
        // [GIVEN] Trial quota is exhausted and paid quota is available.
        InitializeQuotaProvider(ExpenseConsumptionHandler, ExpenseAgentQuotaMock, 0, true, true);
        ConsumptionEntraPrincipalId := CreateGuid();

        // [WHEN] Quota is checked for the supplied Entra principal.
        // [THEN] Consumption is allowed and paid quota is checked for that principal.
        Assert.IsTrue(ExpenseConsumptionHandler.CanConsume(ConsumptionEntraPrincipalId), 'Available paid quota should permit consumption.');
        Assert.AreEqual(1, ExpenseAgentQuotaMock.GetPaidQuotaCheckCount(), 'Paid quota should be queried once.');
        Assert.AreEqual(ConsumptionEntraPrincipalId, ExpenseAgentQuotaMock.GetLastPaidQuotaPrincipalId(), 'Paid quota must be checked for the supplied Entra principal.');
    end;

    [Test]
    procedure CannotConsumeForEntraUserWithoutQuota()
    var
        ExpenseConsumptionHandler: Codeunit "Expense Consumption Handler";
        ExpenseAgentQuotaMock: Codeunit "Expense Agent Quota Mock";
        ConsumptionEntraPrincipalId: Guid;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] Consumption is denied when the feature trial and the principal's paid quota are unavailable.
        // [GIVEN] Neither trial nor paid quota is available.
        InitializeQuotaProvider(ExpenseConsumptionHandler, ExpenseAgentQuotaMock, 0, false, true);
        ConsumptionEntraPrincipalId := CreateGuid();

        // [WHEN] Quota is checked for the supplied Entra principal.
        // [THEN] Consumption is denied after checking that principal's paid quota.
        Assert.IsFalse(ExpenseConsumptionHandler.CanConsume(ConsumptionEntraPrincipalId), 'Consumption must be denied without trial or paid quota.');
        Assert.AreEqual(1, ExpenseAgentQuotaMock.GetPaidQuotaCheckCount(), 'Paid quota must be checked before denying consumption.');
        Assert.AreEqual(ConsumptionEntraPrincipalId, ExpenseAgentQuotaMock.GetLastPaidQuotaPrincipalId(), 'A denied quota check must use the supplied Entra principal.');
    end;

    [Test]
    procedure EntraConsumptionPreservesTrialOnRetryAndForwardsValues()
    var
        ExpenseAgentEnvConsumption: Record "Expense Agent Env. Consumption";
        ExpenseConsumptionHandler: Codeunit "Expense Consumption Handler";
        ExpenseAgentQuotaMock: Codeunit "Expense Agent Quota Mock";
        ConsumptionId: Guid;
        ConsumptionSessionId: Guid;
        InteractionId: Guid;
        CorrelationId: Guid;
        PrincipalId: Guid;
        SourceId: Guid;
        CompanionId: Guid;
        RetryCompanionId: Guid;
        ExpectedConsumption: JsonObject;
        ActualConsumption: JsonObject;
        ExpectedJson: Text;
        ActualJson: Text;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] Entra consumption forwards all values and retains trial classification after exhaustion
        // [GIVEN] One trial unit and a consumption with explicit identity and metadata.
        InitializeQuotaProvider(ExpenseConsumptionHandler, ExpenseAgentQuotaMock, 1, true, true);
        ConsumptionId := CreateGuid();
        ConsumptionSessionId := CreateGuid();
        InteractionId := CreateGuid();
        CorrelationId := CreateGuid();
        PrincipalId := CreateGuid();
        SourceId := CreateGuid();

        CompanionId := ExpenseConsumptionHandler.LogEntraUserAIConsumption(
            ConsumptionId, ConsumptionSessionId, InteractionId, CorrelationId, '{"tokens":1200}',
            PrincipalId, 'Expense user', '{"operation":"process"}', 'Processed expense',
            Enum::"Expense Agent Cons. Source"::Expense, SourceId, 'PROCESS EXPENSE', 'QUOTA TEST');
        Assert.AreEqual(0, ExpenseAgentQuotaMock.GetRemainingTrialQuota(), 'The first expense should exhaust the trial quota.');

        // [WHEN] The same consumption is retried after exhausting the trial.
        RetryCompanionId := ExpenseConsumptionHandler.LogEntraUserAIConsumption(
            ConsumptionId, ConsumptionSessionId, InteractionId, CorrelationId, '{"tokens":1200}',
            PrincipalId, 'Expense user', '{"operation":"process"}', 'Processed expense',
            Enum::"Expense Agent Cons. Source"::Expense, SourceId, 'PROCESS EXPENSE', 'QUOTA TEST');

        // [THEN] The original companion, trial classification, and forwarded values are preserved without another report.
        Assert.AreEqual(ConsumptionId, CompanionId, 'The companion SystemId should be the caller-supplied consumption ID.');
        Assert.AreEqual(CompanionId, RetryCompanionId, 'The retry should reuse the companion record.');
        ExpenseAgentEnvConsumption.GetBySystemId(CompanionId);
        Assert.AreEqual('QUOTA TEST', ExpenseAgentEnvConsumption."Expense User No.", 'The companion should retain the expense user.');
        Assert.AreEqual(Enum::"Expense Agent Cons. Source"::Expense, ExpenseAgentEnvConsumption."Consumption Source Type", 'The companion should retain the source type.');
        Assert.AreEqual(SourceId, ExpenseAgentEnvConsumption."Consumption Source System ID", 'The companion should retain the source ID.');
        Assert.AreEqual('PROCESS EXPENSE', ExpenseAgentEnvConsumption."Consumption Source Operation", 'The companion should retain the operation.');
        Assert.AreEqual(CompanyName(), ExpenseAgentEnvConsumption."Consumption Company Name", 'A V2 companion should retain the consumption company.');
        Assert.IsTrue(ExpenseAgentEnvConsumption."Is Feature Trial", 'The retry should retain trial classification.');
        ExpenseAgentEnvConsumption.SetRange("Consumption Source System ID", SourceId);
        Assert.AreEqual(1, ExpenseAgentEnvConsumption.Count(), 'The retry should not create another companion record.');
        Assert.AreEqual(CompanionId, ExpenseAgentQuotaMock.GetLastTrialConsumptionId(), 'Trial reporting should use the companion ID.');
        Assert.AreEqual(50, ExpenseAgentQuotaMock.GetLastTrialQuota(), 'The existing trial limit should be used.');
        Assert.AreEqual(0, ExpenseAgentQuotaMock.GetRemainingTrialQuota(), 'The retry should not consume additional trial quota.');
        Assert.AreEqual(1, ExpenseAgentQuotaMock.GetEntraReportCount(), 'The retry must not report consumption to the platform again.');
        Assert.AreEqual(1, ExpenseAgentQuotaMock.GetTrialReportCount(), 'The retry must not report trial usage again.');
        Assert.AreEqual(0, ExpenseAgentQuotaMock.GetPaidReportCount(), 'V1 reporting should not be used.');

        ExpectedConsumption.Add('consumptionId', CompanionId);
        ExpectedConsumption.Add('consumptionSessionId', ConsumptionSessionId);
        ExpectedConsumption.Add('interactionId', InteractionId);
        ExpectedConsumption.Add('correlationId', CorrelationId);
        ExpectedConsumption.Add('consumptionUsagePayload', '{"tokens":1200}');
        ExpectedConsumption.Add('consumptionEntraPrincipalId', PrincipalId);
        ExpectedConsumption.Add('consumptionEntraPrincipalDisplayName', 'Expense user');
        ExpectedConsumption.Add('metadata', '{"operation":"process"}');
        ExpectedConsumption.Add('description', 'Processed expense');
        ExpectedConsumption.Add('isFeatureTrial', true);
        ActualConsumption := ExpenseAgentQuotaMock.GetLastEntraConsumption();
        ExpectedConsumption.WriteTo(ExpectedJson);
        ActualConsumption.WriteTo(ActualJson);
        Assert.AreEqual(ExpectedJson, ActualJson, 'The V2 pipeline should receive all supplied values and the stored trial flag.');
    end;

    [Test]
    procedure EntraPaidConsumptionRemainsPaidWhenTrialBecomesAvailable()
    var
        ExpenseAgentEnvConsumption: Record "Expense Agent Env. Consumption";
        ExpenseConsumptionHandler: Codeunit "Expense Consumption Handler";
        ExpenseAgentQuotaMock: Codeunit "Expense Agent Quota Mock";
        ConsumptionId: Guid;
        SourceId: Guid;
        CompanionId: Guid;
        RetryCompanionId: Guid;
        EmptyGuid: Guid;
        ActualConsumption: JsonObject;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] A paid Entra consumption remains paid when trial quota becomes available before retry
        // [GIVEN] Paid consumption and another operation for the same source without trial quota.
        InitializeQuotaProvider(ExpenseConsumptionHandler, ExpenseAgentQuotaMock, 0, true, true);
        ConsumptionId := CreateGuid();
        SourceId := CreateGuid();
        CompanionId := ExpenseConsumptionHandler.LogEntraUserAIConsumption(
            ConsumptionId, CreateGuid(), CreateGuid(), EmptyGuid, '{"tokens":1200}',
            EmptyGuid, '', '', '', Enum::"Expense Agent Cons. Source"::Expense, SourceId, 'PROCESS EXPENSE', 'QUOTA TEST');

        ExpenseConsumptionHandler.LogEntraUserAIConsumption(
            CreateGuid(), CreateGuid(), CreateGuid(), EmptyGuid, '{"tokens":1200}',
            EmptyGuid, '', '', '', Enum::"Expense Agent Cons. Source"::Expense, SourceId, 'PE:MEALS', 'QUOTA TEST');
        ActualConsumption := ExpenseAgentQuotaMock.GetLastEntraConsumption();
        Assert.IsFalse(ActualConsumption.GetBoolean('isFeatureTrial'), 'A paid companion must not confer trial status on a new operation.');

        // [WHEN] Trial quota becomes available and the original consumption is retried.
        ExpenseAgentQuotaMock.SetTrialQuota(1);
        RetryCompanionId := ExpenseConsumptionHandler.LogEntraUserAIConsumption(
            ConsumptionId, CreateGuid(), CreateGuid(), EmptyGuid, '{"tokens":1200}',
            EmptyGuid, '', '', '', Enum::"Expense Agent Cons. Source"::Expense, SourceId, 'PROCESS EXPENSE', 'QUOTA TEST');

        // [THEN] The companion stays paid and the retry neither reports again nor consumes trial quota.
        Assert.AreEqual(CompanionId, RetryCompanionId, 'The retry should reuse the companion record.');
        ExpenseAgentEnvConsumption.GetBySystemId(CompanionId);
        Assert.IsFalse(ExpenseAgentEnvConsumption."Is Feature Trial", 'The companion should remain classified as paid.');
        ActualConsumption := ExpenseAgentQuotaMock.GetLastEntraConsumption();
        Assert.IsFalse(ActualConsumption.GetBoolean('isFeatureTrial'), 'The platform should receive the stored paid classification.');
        Assert.AreEqual(2, ExpenseAgentQuotaMock.GetEntraReportCount(), 'Both new operations should use V2 reporting, without reporting the retry.');
        Assert.AreEqual(0, ExpenseAgentQuotaMock.GetTrialReportCount(), 'Paid consumption should not increment the trial.');
        Assert.AreEqual(1, ExpenseAgentQuotaMock.GetRemainingTrialQuota(), 'Paid retries should not consume trial quota.');
    end;

    [Test]
    procedure EntraNewTrialConsumptionForPaidSourceIncrementsTrialOnce()
    var
        ExpenseAgentEnvConsumption: Record "Expense Agent Env. Consumption";
        ExpenseConsumptionHandler: Codeunit "Expense Consumption Handler";
        ExpenseAgentQuotaMock: Codeunit "Expense Agent Quota Mock";
        SourceId: Guid;
        TrialCompanionId: Guid;
        EmptyGuid: Guid;
        ActualConsumption: JsonObject;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] A source with only paid consumption counts its first new trial consumption against the trial once.
        // [GIVEN] Paid consumption for a source while no trial quota is available.
        InitializeQuotaProvider(ExpenseConsumptionHandler, ExpenseAgentQuotaMock, 0, true, true);
        SourceId := CreateGuid();
        ExpenseConsumptionHandler.LogEntraUserAIConsumption(
            CreateGuid(), CreateGuid(), CreateGuid(), EmptyGuid, '{"tokens":1200}',
            EmptyGuid, '', '', '', Enum::"Expense Agent Cons. Source"::Expense, SourceId, 'PROCESS EXPENSE', 'QUOTA TEST');

        // [WHEN] Trial quota becomes available and a new consumption ID is reported for the source.
        ExpenseAgentQuotaMock.SetTrialQuota(2);
        TrialCompanionId := ExpenseConsumptionHandler.LogEntraUserAIConsumption(
            CreateGuid(), CreateGuid(), CreateGuid(), EmptyGuid, '{"tokens":1200}',
            EmptyGuid, '', '', '', Enum::"Expense Agent Cons. Source"::Expense, SourceId, 'PE:MEALS', 'QUOTA TEST');

        // [THEN] The new consumption is trial usage and the earlier paid companion does not prevent counting it.
        ExpenseAgentEnvConsumption.GetBySystemId(TrialCompanionId);
        Assert.IsTrue(ExpenseAgentEnvConsumption."Is Feature Trial", 'The new consumption should be classified as trial usage.');
        ActualConsumption := ExpenseAgentQuotaMock.GetLastEntraConsumption();
        Assert.IsTrue(ActualConsumption.GetBoolean('isFeatureTrial'), 'The platform should receive the trial classification.');
        Assert.AreEqual(1, ExpenseAgentQuotaMock.GetTrialReportCount(), 'The first trial consumption for the source should increment the trial.');
        Assert.AreEqual(1, ExpenseAgentQuotaMock.GetRemainingTrialQuota(), 'The first trial consumption for the source should consume one trial unit.');

        // [WHEN] Another consumption ID is reported for the same source.
        ExpenseConsumptionHandler.LogEntraUserAIConsumption(
            CreateGuid(), CreateGuid(), CreateGuid(), EmptyGuid, '{"tokens":1200}',
            EmptyGuid, '', '', '', Enum::"Expense Agent Cons. Source"::Expense, SourceId, 'PROCESS EXPENSE', 'QUOTA TEST');

        // [THEN] The source does not consume another trial unit.
        Assert.AreEqual(1, ExpenseAgentQuotaMock.GetTrialReportCount(), 'Further consumption for the source must not increment the trial.');
        Assert.AreEqual(1, ExpenseAgentQuotaMock.GetRemainingTrialQuota(), 'Further consumption for the source must not consume trial quota.');
        Assert.AreEqual(3, ExpenseAgentQuotaMock.GetEntraReportCount(), 'Every new consumption should be reported to the platform.');
    end;

    [Test]
    procedure OlderPolicyEvaluationNeitherConfersNorCountsTrialForEntraConsumption()
    var
        ExpenseConsumptionHandler: Codeunit "Expense Consumption Handler";
        ExpenseAgentQuotaMock: Codeunit "Expense Agent Quota Mock";
        SourceId: Guid;
        EmptyGuid: Guid;
        ActualConsumption: JsonObject;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] A policy evaluation from the older consumption action is free during the trial, so it does not count the source against the trial.
        // [GIVEN] The older action reports a trial policy evaluation, which does not consume trial quota.
        InitializeQuotaProvider(ExpenseConsumptionHandler, ExpenseAgentQuotaMock, 1, true, false);
        SourceId := CreateGuid();
        ExpenseConsumptionHandler.LogAIConsumption(
            1, Enum::"Copilot Quota Usage Type"::"Autonomous Action", 'Evaluated policy', 'Evaluated policy',
            Enum::"Expense Agent Cons. Source"::Expense, SourceId, 'PE:MEALS', 'QUOTA TEST');
        Assert.AreEqual(0, ExpenseAgentQuotaMock.GetTrialReportCount(), 'The older policy evaluation should not increment the trial.');

        // [WHEN] V2 becomes active and the source is processed after trial quota runs out.
        ExpenseAgentQuotaMock.SetV2ConsumptionActive(true);
        ExpenseAgentQuotaMock.SetTrialQuota(0);
        ExpenseConsumptionHandler.LogEntraUserAIConsumption(
            CreateGuid(), CreateGuid(), CreateGuid(), EmptyGuid, '{"tokens":1200}',
            EmptyGuid, '', '', '', Enum::"Expense Agent Cons. Source"::Expense, SourceId, 'PROCESS EXPENSE', 'QUOTA TEST');

        // [THEN] The uncounted policy evaluation does not confer trial status.
        ActualConsumption := ExpenseAgentQuotaMock.GetLastEntraConsumption();
        Assert.IsFalse(ActualConsumption.GetBoolean('isFeatureTrial'), 'An uncounted policy evaluation must not confer trial status.');
        Assert.AreEqual(0, ExpenseAgentQuotaMock.GetTrialReportCount(), 'Paid consumption must not increment the trial.');

        // [WHEN] Trial quota becomes available and the source is processed again.
        ExpenseAgentQuotaMock.SetTrialQuota(1);
        ExpenseConsumptionHandler.LogEntraUserAIConsumption(
            CreateGuid(), CreateGuid(), CreateGuid(), EmptyGuid, '{"tokens":1200}',
            EmptyGuid, '', '', '', Enum::"Expense Agent Cons. Source"::Expense, SourceId, 'PROCESS EXPENSE', 'QUOTA TEST');

        // [THEN] The trial consumption counts the source against the trial once.
        ActualConsumption := ExpenseAgentQuotaMock.GetLastEntraConsumption();
        Assert.IsTrue(ActualConsumption.GetBoolean('isFeatureTrial'), 'The new consumption should be classified as trial usage.');
        Assert.AreEqual(1, ExpenseAgentQuotaMock.GetTrialReportCount(), 'The uncounted policy evaluation must not prevent counting the source.');
        Assert.AreEqual(0, ExpenseAgentQuotaMock.GetRemainingTrialQuota(), 'The source should consume one trial unit.');
    end;

    [Test]
    procedure EntraFirstPolicyEvaluationIncrementsTrial()
    var
        ExpenseAgentEnvConsumption: Record "Expense Agent Env. Consumption";
        ExpenseConsumptionHandler: Codeunit "Expense Consumption Handler";
        ExpenseAgentQuotaMock: Codeunit "Expense Agent Quota Mock";
        CompanionId: Guid;
        EmptyGuid: Guid;
        ActualConsumption: JsonObject;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] The first trial policy evaluation counts as usage for its source record
        // [GIVEN] One trial unit and no previous consumption for the source.
        InitializeQuotaProvider(ExpenseConsumptionHandler, ExpenseAgentQuotaMock, 1, true, true);

        // [WHEN] The first V2 operation is a policy evaluation.
        CompanionId := ExpenseConsumptionHandler.LogEntraUserAIConsumption(
            CreateGuid(), CreateGuid(), CreateGuid(), EmptyGuid, '{"tokens":1200}',
            EmptyGuid, '', '', '', Enum::"Expense Agent Cons. Source"::Expense, CreateGuid(), 'PE:MEALS', 'QUOTA TEST');

        // [THEN] The evaluation consumes one trial unit and is reported as trial usage.
        ExpenseAgentEnvConsumption.GetBySystemId(CompanionId);
        Assert.IsTrue(ExpenseAgentEnvConsumption."Is Feature Trial", 'Policy evaluation should retain trial classification.');
        Assert.AreEqual(1, ExpenseAgentQuotaMock.GetTrialReportCount(), 'The first policy evaluation should increment the trial.');
        Assert.AreEqual(0, ExpenseAgentQuotaMock.GetRemainingTrialQuota(), 'The first policy evaluation should consume one trial unit.');
        Assert.AreEqual(1, ExpenseAgentQuotaMock.GetEntraReportCount(), 'Trial policy usage should still be handed off to V2.');
        ActualConsumption := ExpenseAgentQuotaMock.GetLastEntraConsumption();
        Assert.IsTrue(ActualConsumption.GetBoolean('isFeatureTrial'), 'The platform should receive the trial flag.');
    end;

    [Test]
    procedure EntraSourceLessRetryAndTrialExhaustionFlow()
    var
        ExpenseAgentEnvConsumption: Record "Expense Agent Env. Consumption";
        ExpenseConsumptionHandler: Codeunit "Expense Consumption Handler";
        ExpenseAgentQuotaMock: Codeunit "Expense Agent Quota Mock";
        ConsumptionId: Guid;
        SessionId: Guid;
        InteractionId: Guid;
        FirstCompanionId: Guid;
        RetryCompanionId: Guid;
        SecondCompanionId: Guid;
        ThirdCompanionId: Guid;
        PlatformConsumptionId: Guid;
        EmptyGuid: Guid;
        ActualConsumption: JsonObject;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] A source-less consumption flow retries one ID, exhausts trial quota with a distinct ID, and reports the next ID as paid.
        // [GIVEN] Two trial units and a source-less consumption.
        InitializeQuotaProvider(ExpenseConsumptionHandler, ExpenseAgentQuotaMock, 2, true, true);
        ConsumptionId := CreateGuid();
        SessionId := CreateGuid();
        InteractionId := CreateGuid();

        FirstCompanionId := ExpenseConsumptionHandler.LogEntraUserAIConsumption(
            ConsumptionId, SessionId, InteractionId, EmptyGuid, '{"tokens":1200}',
            EmptyGuid, '', '', '', Enum::"Expense Agent Cons. Source"::Expense, EmptyGuid, 'PE:MEALS', 'QUOTA TEST');
        ActualConsumption := ExpenseAgentQuotaMock.GetLastEntraConsumption();
        Evaluate(PlatformConsumptionId, ActualConsumption.GetText('consumptionId'));
        Assert.AreEqual(FirstCompanionId, PlatformConsumptionId, 'The platform should receive the first companion ID.');
        // [WHEN] The flow retries the initial consumption ID without a source ID.
        RetryCompanionId := ExpenseConsumptionHandler.LogEntraUserAIConsumption(
            ConsumptionId, SessionId, InteractionId, EmptyGuid, '{"tokens":1200}',
            EmptyGuid, '', '', '', Enum::"Expense Agent Cons. Source"::Expense, EmptyGuid, 'PE:MEALS', 'QUOTA TEST');
        // [THEN] The retry reuses the companion without reporting or counting trial usage again.
        Assert.AreEqual(ConsumptionId, FirstCompanionId, 'The source-less companion should use the supplied SystemId.');
        Assert.AreEqual(FirstCompanionId, RetryCompanionId, 'The same consumption ID should reuse the companion even without a source ID.');
        Assert.AreEqual(1, ExpenseAgentQuotaMock.GetEntraReportCount(), 'The source-less retry must not report to the platform.');
        Assert.AreEqual(1, ExpenseAgentQuotaMock.GetTrialReportCount(), 'The source-less retry must not increment the trial.');
        // [WHEN] The same session reports a second consumption ID to exhaust the trial.
        SecondCompanionId := ExpenseConsumptionHandler.LogEntraUserAIConsumption(
            CreateGuid(), SessionId, InteractionId, EmptyGuid, '{"tokens":1200}',
            EmptyGuid, '', '', '', Enum::"Expense Agent Cons. Source"::Expense, EmptyGuid, 'PE:MEALS', 'QUOTA TEST');
        ActualConsumption := ExpenseAgentQuotaMock.GetLastEntraConsumption();
        Evaluate(PlatformConsumptionId, ActualConsumption.GetText('consumptionId'));
        Assert.AreEqual(SecondCompanionId, PlatformConsumptionId, 'The platform should receive the second companion ID.');

        // [THEN] A separate companion consumes the second trial unit.
        Assert.AreNotEqual(FirstCompanionId, SecondCompanionId, 'Different consumption IDs should have separate companion records.');
        ExpenseAgentEnvConsumption.GetBySystemId(FirstCompanionId);
        Assert.IsTrue(IsNullGuid(ExpenseAgentEnvConsumption."Consumption Source System ID"), 'The source ID should remain empty.');
        ExpenseAgentEnvConsumption.GetBySystemId(SecondCompanionId);
        Assert.IsTrue(IsNullGuid(ExpenseAgentEnvConsumption."Consumption Source System ID"), 'The consumption ID should not be stored as the source ID.');
        Assert.AreEqual(0, ExpenseAgentQuotaMock.GetRemainingTrialQuota(), 'Two distinct source-less consumptions should consume two trial units.');
        Assert.AreEqual(2, ExpenseAgentQuotaMock.GetTrialReportCount(), 'Every new source-less trial consumption should increment the trial, including policy evaluations.');

        // [WHEN] The flow finishes by reporting a third consumption ID after trial exhaustion.
        ThirdCompanionId := ExpenseConsumptionHandler.LogEntraUserAIConsumption(
            CreateGuid(), SessionId, InteractionId, EmptyGuid, '{"tokens":1200}',
            EmptyGuid, '', '', '', Enum::"Expense Agent Cons. Source"::Expense, EmptyGuid, 'PE:MEALS', 'QUOTA TEST');
        ActualConsumption := ExpenseAgentQuotaMock.GetLastEntraConsumption();
        Evaluate(PlatformConsumptionId, ActualConsumption.GetText('consumptionId'));
        Assert.AreEqual(ThirdCompanionId, PlatformConsumptionId, 'The platform should receive the third companion ID.');
        // [THEN] The new companion is paid and does not inherit trial status.
        Assert.AreNotEqual(FirstCompanionId, ThirdCompanionId, 'The next source-less call should not reuse the first companion.');
        Assert.AreNotEqual(SecondCompanionId, ThirdCompanionId, 'The next source-less call should not reuse the second companion.');
        Assert.IsFalse(ActualConsumption.GetBoolean('isFeatureTrial'), 'A new source-less consumption must not inherit trial status after quota exhaustion.');
        Assert.AreEqual(2, ExpenseAgentQuotaMock.GetTrialReportCount(), 'A new source-less paid consumption must not increment the trial.');
        Assert.AreEqual(3, ExpenseAgentQuotaMock.GetEntraReportCount(), 'Every new source-less consumption should be reported to the platform.');
    end;

    [Test]
    procedure FurtherOperationsForSameSourceDoNotIncrementTrial()
    var
        ExpenseConsumptionHandler: Codeunit "Expense Consumption Handler";
        ExpenseAgentQuotaMock: Codeunit "Expense Agent Quota Mock";
        SourceId: Guid;
        FirstCompanionId: Guid;
        SecondCompanionId: Guid;
        EmptyGuid: Guid;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] Entra consumption does not increment the trial when an older endpoint already recorded the source
        // [GIVEN] A source already counted against the trial by V1 reporting.
        InitializeQuotaProvider(ExpenseConsumptionHandler, ExpenseAgentQuotaMock, 1, true, false);
        SourceId := CreateGuid();

        FirstCompanionId := ExpenseConsumptionHandler.LogAIConsumption(
            1, Enum::"Copilot Quota Usage Type"::"Autonomous Action", 'Processed expense', 'Processed expense',
            Enum::"Expense Agent Cons. Source"::Expense, SourceId, 'PROCESS EXPENSE', 'QUOTA TEST');
        Assert.AreEqual(1, ExpenseAgentQuotaMock.GetTrialReportCount(), 'The first expense processing entry should increment the trial.');

        // [WHEN] V2 reports another operation and V1 retries the original consumption.
        ExpenseAgentQuotaMock.SetV2ConsumptionActive(true);
        SecondCompanionId := ExpenseConsumptionHandler.LogEntraUserAIConsumption(
            CreateGuid(), CreateGuid(), CreateGuid(), EmptyGuid, '{"tokens":1200}',
            EmptyGuid, '', '', '', Enum::"Expense Agent Cons. Source"::Expense, SourceId, 'PE:MEALS', 'QUOTA TEST');
        Assert.AreEqual(1, ExpenseAgentQuotaMock.GetTrialReportCount(), 'The new endpoint should not increment the trial when another companion entry exists.');
        ExpenseAgentQuotaMock.SetV2ConsumptionActive(false);
        ExpenseConsumptionHandler.LogAIConsumption(
            1, Enum::"Copilot Quota Usage Type"::"Autonomous Action", 'Processed expense', 'Processed expense',
            Enum::"Expense Agent Cons. Source"::Expense, SourceId, 'PROCESS EXPENSE', 'QUOTA TEST');

        // [THEN] The operations have separate companions but consume only one trial unit.
        Assert.AreNotEqual(FirstCompanionId, SecondCompanionId, 'Different operations should retain separate companion records.');
        Assert.AreEqual(2, ExpenseAgentQuotaMock.GetTrialReportCount(), 'The older endpoint should retain its existing idempotent trial reporting on retry.');
        Assert.AreEqual(0, ExpenseAgentQuotaMock.GetRemainingTrialQuota(), 'Only one trial unit should be consumed for the source.');
        Assert.AreEqual(1, ExpenseAgentQuotaMock.GetEntraReportCount(), 'Skipping a trial increment must not skip V2 usage reporting.');
    end;

    [Test]
    procedure OlderEndpointPolicyEvaluationStillDoesNotIncrementTrial()
    var
        ExpenseConsumptionHandler: Codeunit "Expense Consumption Handler";
        ExpenseAgentQuotaMock: Codeunit "Expense Agent Quota Mock";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] The older consumption endpoint retains the policy evaluation trial exclusion
        // [GIVEN] V1 reporting is active and one trial unit remains.
        InitializeQuotaProvider(ExpenseConsumptionHandler, ExpenseAgentQuotaMock, 1, true, false);

        // [WHEN] V1 reports a policy evaluation.
        ExpenseConsumptionHandler.LogAIConsumption(
            1, Enum::"Copilot Quota Usage Type"::"Autonomous Action", 'Evaluated policy', 'Evaluated policy',
            Enum::"Expense Agent Cons. Source"::Expense, CreateGuid(), 'PE:MEALS', 'QUOTA TEST');

        // [THEN] Policy evaluation leaves trial quota unchanged.
        Assert.AreEqual(0, ExpenseAgentQuotaMock.GetTrialReportCount(), 'The older endpoint should not report trial usage for policy evaluation.');
        Assert.AreEqual(1, ExpenseAgentQuotaMock.GetRemainingTrialQuota(), 'The older endpoint should preserve trial quota for policy evaluation.');
    end;

    [Test]
    procedure DifferentSourceTypesAndIdsIncrementTrialSeparately()
    var
        ExpenseConsumptionHandler: Codeunit "Expense Consumption Handler";
        ExpenseAgentQuotaMock: Codeunit "Expense Agent Quota Mock";
        SourceId: Guid;
        EmptyGuid: Guid;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] Trial deduplication requires both the same source type and the same nonempty source ID
        // [GIVEN] Four trial units and a source ID shared by an expense and a report.
        InitializeQuotaProvider(ExpenseConsumptionHandler, ExpenseAgentQuotaMock, 4, true, true);
        SourceId := CreateGuid();

        // [WHEN] Operations are reported for distinct source type/ID pairs and an existing source.
        ExpenseConsumptionHandler.LogEntraUserAIConsumption(
            CreateGuid(), CreateGuid(), CreateGuid(), EmptyGuid, '{"tokens":1200}',
            EmptyGuid, '', '', '', Enum::"Expense Agent Cons. Source"::Expense, SourceId, 'PROCESS', 'QUOTA TEST');
        ExpenseConsumptionHandler.LogEntraUserAIConsumption(
            CreateGuid(), CreateGuid(), CreateGuid(), EmptyGuid, '{"tokens":1200}',
            EmptyGuid, '', '', '', Enum::"Expense Agent Cons. Source"::"Expense Report", SourceId, 'PROCESS', 'QUOTA TEST');
        ExpenseConsumptionHandler.LogEntraUserAIConsumption(
            CreateGuid(), CreateGuid(), CreateGuid(), EmptyGuid, '{"tokens":1200}',
            EmptyGuid, '', '', '', Enum::"Expense Agent Cons. Source"::Expense, CreateGuid(), 'PROCESS', 'QUOTA TEST');
        ExpenseConsumptionHandler.LogEntraUserAIConsumption(
            CreateGuid(), CreateGuid(), CreateGuid(), EmptyGuid, '{"tokens":1200}',
            EmptyGuid, '', '', '', Enum::"Expense Agent Cons. Source"::Expense, SourceId, 'PE:MEALS', 'QUOTA TEST');

        // [THEN] Only the three distinct sources consume trial units.
        Assert.AreEqual(3, ExpenseAgentQuotaMock.GetTrialReportCount(), 'Different source types or source IDs should increment the trial separately.');
        Assert.AreEqual(1, ExpenseAgentQuotaMock.GetRemainingTrialQuota(), 'Three distinct source records should consume three trial units, without counting another operation for the same source.');
    end;

    [Test]
    procedure EntraSourceTrialInheritanceAndIsolationFlow()
    var
        ExpenseAgentEnvConsumption: Record "Expense Agent Env. Consumption";
        ExpenseConsumptionHandler: Codeunit "Expense Consumption Handler";
        ExpenseAgentQuotaMock: Codeunit "Expense Agent Quota Mock";
        SourceId: Guid;
        CompanionId: Guid;
        EmptyGuid: Guid;
        ActualConsumption: JsonObject;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] A source trial flow exhausts quota, retains trial status for that source, and excludes other source types and IDs.
        // [GIVEN] A source whose first operation exhausted the trial.
        InitializeQuotaProvider(ExpenseConsumptionHandler, ExpenseAgentQuotaMock, 1, true, true);
        SourceId := CreateGuid();
        ExpenseConsumptionHandler.LogEntraUserAIConsumption(
            CreateGuid(), CreateGuid(), CreateGuid(), EmptyGuid, '{"tokens":1200}',
            EmptyGuid, '', '', '', Enum::"Expense Agent Cons. Source"::Expense, SourceId, 'PE:MEALS', 'QUOTA TEST');
        Assert.AreEqual(0, ExpenseAgentQuotaMock.GetRemainingTrialQuota(), 'The first operation should exhaust trial quota.');

        // [WHEN] The flow continues with another operation for the source that exhausted the trial.
        CompanionId := ExpenseConsumptionHandler.LogEntraUserAIConsumption(
            CreateGuid(), CreateGuid(), CreateGuid(), EmptyGuid, '{"tokens":1200}',
            EmptyGuid, '', '', '', Enum::"Expense Agent Cons. Source"::Expense, SourceId, 'PROCESS EXPENSE', 'QUOTA TEST');

        // [THEN] The new companion inherits trial status without consuming another trial unit.
        ExpenseAgentEnvConsumption.GetBySystemId(CompanionId);
        Assert.IsTrue(ExpenseAgentEnvConsumption."Is Feature Trial", 'The new companion should inherit trial status from the source.');
        ActualConsumption := ExpenseAgentQuotaMock.GetLastEntraConsumption();
        Assert.IsTrue(ActualConsumption.GetBoolean('isFeatureTrial'), 'The platform should receive trial status after quota exhaustion.');
        Assert.AreEqual(1, ExpenseAgentQuotaMock.GetTrialReportCount(), 'Further operations for the source must not increment the trial.');

        // [WHEN] The same flow reports the source ID under a different source type.
        ExpenseConsumptionHandler.LogEntraUserAIConsumption(
            CreateGuid(), CreateGuid(), CreateGuid(), EmptyGuid, '{"tokens":1200}',
            EmptyGuid, '', '', '', Enum::"Expense Agent Cons. Source"::"Expense Report", SourceId, 'PROCESS EXPENSE', 'QUOTA TEST');
        ActualConsumption := ExpenseAgentQuotaMock.GetLastEntraConsumption();
        // [THEN] The different source type does not inherit trial status.
        Assert.IsFalse(ActualConsumption.GetBoolean('isFeatureTrial'), 'A different source type must not inherit trial status.');

        // [WHEN] The flow finishes by reporting a different source ID under the original source type.
        ExpenseConsumptionHandler.LogEntraUserAIConsumption(
            CreateGuid(), CreateGuid(), CreateGuid(), EmptyGuid, '{"tokens":1200}',
            EmptyGuid, '', '', '', Enum::"Expense Agent Cons. Source"::Expense, CreateGuid(), 'PROCESS EXPENSE', 'QUOTA TEST');
        ActualConsumption := ExpenseAgentQuotaMock.GetLastEntraConsumption();
        // [THEN] The different source ID does not inherit trial status either.
        Assert.IsFalse(ActualConsumption.GetBoolean('isFeatureTrial'), 'A different source ID must not inherit trial status.');
        Assert.AreEqual(4, ExpenseAgentQuotaMock.GetEntraReportCount(), 'Every operation should still be reported to the platform.');
    end;

    [Test]
    procedure EntraDifferentConsumptionIdsForSameSourceCreateSeparateRecords()
    var
        ExpenseAgentEnvConsumption: Record "Expense Agent Env. Consumption";
        ExpenseConsumptionHandler: Codeunit "Expense Consumption Handler";
        ExpenseAgentQuotaMock: Codeunit "Expense Agent Quota Mock";
        SourceId: Guid;
        FirstConsumptionId: Guid;
        SecondConsumptionId: Guid;
        EmptyGuid: Guid;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] Different caller consumption IDs are distinct even for the same source and operation
        // [GIVEN] Trial quota and two consumption IDs for the same source and operation.
        InitializeQuotaProvider(ExpenseConsumptionHandler, ExpenseAgentQuotaMock, 2, true, true);
        SourceId := CreateGuid();
        FirstConsumptionId := CreateGuid();
        SecondConsumptionId := CreateGuid();

        // [WHEN] Both consumption IDs are reported.
        ExpenseConsumptionHandler.LogEntraUserAIConsumption(
            FirstConsumptionId, CreateGuid(), CreateGuid(), EmptyGuid, '{"tokens":1200}',
            EmptyGuid, '', '', '', Enum::"Expense Agent Cons. Source"::Expense, SourceId, 'PROCESS EXPENSE', 'QUOTA TEST');
        ExpenseConsumptionHandler.LogEntraUserAIConsumption(
            SecondConsumptionId, CreateGuid(), CreateGuid(), EmptyGuid, '{"tokens":1200}',
            EmptyGuid, '', '', '', Enum::"Expense Agent Cons. Source"::Expense, SourceId, 'PROCESS EXPENSE', 'QUOTA TEST');

        // [THEN] Both companions are reported while the source consumes only one trial unit.
        Assert.IsTrue(ExpenseAgentEnvConsumption.GetBySystemId(FirstConsumptionId), 'The first caller ID should identify a companion record.');
        Assert.IsTrue(ExpenseAgentEnvConsumption.GetBySystemId(SecondConsumptionId), 'The second caller ID should identify a separate companion record.');
        ExpenseAgentEnvConsumption.SetRange("Consumption Source Type", Enum::"Expense Agent Cons. Source"::Expense);
        ExpenseAgentEnvConsumption.SetRange("Consumption Source System ID", SourceId);
        ExpenseAgentEnvConsumption.SetRange("Consumption Source Operation", 'PROCESS EXPENSE');
        Assert.AreEqual(2, ExpenseAgentEnvConsumption.Count(), 'The source and operation must not deduplicate different consumption IDs.');
        Assert.AreEqual(2, ExpenseAgentQuotaMock.GetEntraReportCount(), 'Both new consumption IDs should be reported to the platform.');
        Assert.AreEqual(1, ExpenseAgentQuotaMock.GetTrialReportCount(), 'The source should still consume only one trial unit.');
    end;

    [Test]
    procedure EntraInactiveReportingThenActivationRetryFlow()
    var
        ExpenseAgentEnvConsumption: Record "Expense Agent Env. Consumption";
        ExpenseConsumptionHandler: Codeunit "Expense Consumption Handler";
        ExpenseAgentQuotaMock: Codeunit "Expense Agent Quota Mock";
        ConsumptionId: Guid;
        SourceId: Guid;
        ResultId: Guid;
        EmptyGuid: Guid;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] A V2 reporting flow skips consumption while inactive and then records the same ID once after activation.
        // [GIVEN] V2 reporting is inactive and one trial unit remains.
        InitializeQuotaProvider(ExpenseConsumptionHandler, ExpenseAgentQuotaMock, 1, true, false);
        ConsumptionId := CreateGuid();
        SourceId := CreateGuid();

        // [WHEN] The flow starts by reporting V2 consumption while its pipeline is inactive.
        ResultId := ExpenseConsumptionHandler.LogEntraUserAIConsumption(
            ConsumptionId, CreateGuid(), CreateGuid(), EmptyGuid, '{"tokens":1200}',
            EmptyGuid, '', '', '', Enum::"Expense Agent Cons. Source"::Expense, SourceId, 'PROCESS EXPENSE', 'QUOTA TEST');

        // [THEN] The supplied ID is returned without creating a companion or consuming quota.
        Assert.AreEqual(ConsumptionId, ResultId, 'The inactive action should return the supplied consumption ID.');
        Assert.IsFalse(ExpenseAgentEnvConsumption.GetBySystemId(ConsumptionId), 'The inactive pipeline must not create a companion record.');
        Assert.AreEqual(0, ExpenseAgentQuotaMock.GetTrialReportCount(), 'The inactive pipeline must not report trial usage.');
        Assert.AreEqual(1, ExpenseAgentQuotaMock.GetRemainingTrialQuota(), 'The inactive pipeline must not decrement trial quota.');
        Assert.AreEqual(0, ExpenseAgentQuotaMock.GetEntraReportCount(), 'The inactive pipeline must not report to the platform.');
        Assert.AreEqual(0, ExpenseAgentQuotaMock.GetPaidReportCount(), 'The inactive action must not fall back to V1 reporting.');

        // [WHEN] The flow activates V2 and retries the same consumption ID.
        ExpenseAgentQuotaMock.SetV2ConsumptionActive(true);
        ExpenseConsumptionHandler.LogEntraUserAIConsumption(
            ConsumptionId, CreateGuid(), CreateGuid(), EmptyGuid, '{"tokens":1200}',
            EmptyGuid, '', '', '', Enum::"Expense Agent Cons. Source"::Expense, SourceId, 'PROCESS EXPENSE', 'QUOTA TEST');

        // [THEN] The active retry creates the companion and reports trial usage once.
        Assert.IsTrue(ExpenseAgentEnvConsumption.GetBySystemId(ConsumptionId), 'The same ID should be recorded once V2 becomes active.');
        Assert.AreEqual(1, ExpenseAgentQuotaMock.GetTrialReportCount(), 'The active retry should report trial usage once.');
        Assert.AreEqual(0, ExpenseAgentQuotaMock.GetRemainingTrialQuota(), 'The active retry should decrement trial quota once.');
        Assert.AreEqual(1, ExpenseAgentQuotaMock.GetEntraReportCount(), 'The active retry should report to the platform once.');
    end;

    [Test]
    procedure OlderConsumptionSuppressionAndRecoveryFlow()
    var
        ExpenseAgentEnvConsumption: Record "Expense Agent Env. Consumption";
        ExpenseConsumptionHandler: Codeunit "Expense Consumption Handler";
        ExpenseAgentQuotaMock: Codeunit "Expense Agent Quota Mock";
        SourceId: Guid;
        ResultId: Guid;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] A V1 reporting flow skips trial and paid consumption while V2 is active, then resumes trial reporting after V2 is disabled.
        // [GIVEN] V2 reporting is active and one trial unit remains.
        InitializeQuotaProvider(ExpenseConsumptionHandler, ExpenseAgentQuotaMock, 1, true, true);
        SourceId := CreateGuid();

        // [WHEN] The flow starts by reporting trial consumption through V1 while V2 is active.
        ResultId := ExpenseConsumptionHandler.LogAIConsumption(
            1, Enum::"Copilot Quota Usage Type"::"Autonomous Action", 'Processed expense', 'Processed expense',
            Enum::"Expense Agent Cons. Source"::Expense, SourceId, 'PROCESS EXPENSE', 'QUOTA TEST');

        // [THEN] V1 returns an empty ID and leaves trial quota unchanged.
        Assert.IsTrue(IsNullGuid(ResultId), 'The inactive V1 pipeline should return an empty GUID.');
        Assert.AreEqual(0, ExpenseAgentQuotaMock.GetTrialReportCount(), 'V1 reporting must not report trial usage while V2 is active.');
        Assert.AreEqual(1, ExpenseAgentQuotaMock.GetRemainingTrialQuota(), 'V1 reporting must not decrement trial quota while V2 is active.');

        // [WHEN] The same flow attempts paid V1 reporting with no trial quota while V2 remains active.
        ExpenseAgentQuotaMock.SetTrialQuota(0);
        ExpenseConsumptionHandler.LogAIConsumption(
            1, Enum::"Copilot Quota Usage Type"::"Autonomous Action", 'Processed expense', 'Processed expense',
            Enum::"Expense Agent Cons. Source"::Expense, SourceId, 'PAID ATTEMPT', 'QUOTA TEST');

        // [THEN] V1 creates no companion and reports no paid or V2 consumption.
        ExpenseAgentEnvConsumption.SetRange("Consumption Source Type", Enum::"Expense Agent Cons. Source"::Expense);
        ExpenseAgentEnvConsumption.SetRange("Consumption Source System ID", SourceId);
        Assert.IsTrue(ExpenseAgentEnvConsumption.IsEmpty(), 'The inactive V1 pipeline must not create companion records.');
        Assert.AreEqual(0, ExpenseAgentQuotaMock.GetPaidReportCount(), 'The inactive V1 pipeline must not report paid consumption.');
        Assert.AreEqual(0, ExpenseAgentQuotaMock.GetEntraReportCount(), 'The inactive V1 pipeline must not fall back to V2 reporting.');

        // [WHEN] The flow restores trial quota, disables V2, and retries the original V1 source and operation.
        ExpenseAgentQuotaMock.SetTrialQuota(1);
        ExpenseAgentQuotaMock.SetV2ConsumptionActive(false);
        ResultId := ExpenseConsumptionHandler.LogAIConsumption(
            1, Enum::"Copilot Quota Usage Type"::"Autonomous Action", 'Processed expense', 'Processed expense',
            Enum::"Expense Agent Cons. Source"::Expense, SourceId, 'PROCESS EXPENSE', 'QUOTA TEST');

        // [THEN] V1 resumes reporting and consumes one trial unit.
        Assert.IsFalse(IsNullGuid(ResultId), 'V1 reporting should resume when V2 is inactive.');
        Assert.AreEqual(1, ExpenseAgentQuotaMock.GetTrialReportCount(), 'The active V1 pipeline should report trial usage once.');
        Assert.AreEqual(0, ExpenseAgentQuotaMock.GetRemainingTrialQuota(), 'The active V1 pipeline should decrement trial quota once.');
    end;

    local procedure InitializeQuotaProvider(
        var ExpenseConsumptionHandler: Codeunit "Expense Consumption Handler";
        var ExpenseAgentQuotaMock: Codeunit "Expense Agent Quota Mock";
        RemainingTrialQuota: Integer;
        PaidQuotaAvailable: Boolean;
        V2ConsumptionActive: Boolean)
    begin
        ExpenseAgentQuotaMock.SetTrialQuota(RemainingTrialQuota);
        ExpenseAgentQuotaMock.SetPaidQuotaAvailable(PaidQuotaAvailable);
        ExpenseAgentQuotaMock.SetV2ConsumptionActive(V2ConsumptionActive);
        ExpenseConsumptionHandler.SetQuotaProvider(ExpenseAgentQuotaMock);
    end;
}
