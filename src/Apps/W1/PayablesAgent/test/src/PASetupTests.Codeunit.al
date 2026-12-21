// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace System.Test.Agents.PayablesAgent;

using Microsoft.Agent.PayablesAgent;
using System.Agents;
using System.Agents.Internal;
using System.Email;

codeunit 133723 "PA Setup Tests"
{
    Subtype = Test;
    TestType = Uncategorized;
    TestPermissions = Disabled;
    Access = Internal;

    var
        PATestFixtures: Codeunit "PA Test Fixtures";
        Assert: Codeunit Assert;

    [Test]
    procedure IsEmailConfiguredForDemoEmailReturnsTrueWhenConfigured()
    var
        PASetupUpdateParameters: Codeunit "PA Setup Update Parameters";
        PADemoGuide: Codeunit "PA Demo Guide";
    begin
        // [SCENARIO] Email is configured for the demo email when monitoring is on and a mailbox is selected.
        // [GIVEN] A setup proposal with monitoring on and a registered mailbox.
        PATestFixtures.LoadConfiguration(PASetupUpdateParameters, false);
        PATestFixtures.SetEmailMonitoring(PASetupUpdateParameters, true, RegisterMailbox(), "PA Email Review Policy"::Always);

        // [WHEN] The demo guide checks the email configuration.
        // [THEN] Email is reported as configured.
        Assert.IsTrue(PADemoGuide.IsEmailConfiguredForDemoEmail(PASetupUpdateParameters), 'Email should be configured when monitoring is on and a mailbox is set');
    end;

    [Test]
    procedure IsEmailConfiguredForDemoEmailReturnsFalseWhenMonitoringDisabled()
    var
        PASetupUpdateParameters: Codeunit "PA Setup Update Parameters";
        PADemoGuide: Codeunit "PA Demo Guide";
    begin
        // [SCENARIO] Email is not configured for the demo email when monitoring is off.
        // [GIVEN] A setup proposal with a registered mailbox but monitoring off.
        PATestFixtures.LoadConfiguration(PASetupUpdateParameters, false);
        PATestFixtures.SetEmailMonitoring(PASetupUpdateParameters, false, RegisterMailbox(), "PA Email Review Policy"::Always);

        // [WHEN] The demo guide checks the email configuration.
        // [THEN] Email is reported as not configured.
        Assert.IsFalse(PADemoGuide.IsEmailConfiguredForDemoEmail(PASetupUpdateParameters), 'Email should not be configured when monitoring is disabled');
    end;

    [Test]
    procedure IsEmailConfiguredForDemoEmailReturnsFalseWhenNoAccount()
    var
        PASetupUpdateParameters: Codeunit "PA Setup Update Parameters";
        PADemoGuide: Codeunit "PA Demo Guide";
        NullGuid: Guid;
    begin
        // [SCENARIO] Email is not configured for the demo email when no mailbox is selected.
        // [GIVEN] A setup proposal with monitoring on but no mailbox.
        PATestFixtures.LoadConfiguration(PASetupUpdateParameters, false);
        PATestFixtures.SetEmailMonitoring(PASetupUpdateParameters, true, NullGuid, "PA Email Review Policy"::Always);

        // [WHEN] The demo guide checks the email configuration.
        // [THEN] Email is reported as not configured.
        Assert.IsFalse(PADemoGuide.IsEmailConfiguredForDemoEmail(PASetupUpdateParameters), 'Email should not be configured when no mailbox is set');
    end;

    [Test]
    procedure BusinessSkillsOptInAppliesOnlyToTheConfiguredAgent()
    var
        SetupParameters: Codeunit "PA Setup Update Parameters";
        AgentUserId: Guid;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] Business skills default to off and can be enabled and disabled independently of data query tools.
        Initialize(SetupParameters, AgentUserId);

        // [GIVEN] Agent A has no saved preference.
        VerifyBusinessSkills(AgentUserId, false);

        // [WHEN] Business skills are enabled for A.
        ApplyBusinessSkills(SetupParameters, true);

        // [THEN] Only A opts in, and the setup page reflects the saved choice.
        VerifyBusinessSkills(AgentUserId, true);
        VerifyBusinessSkills(CreateGuid(), false);
        VerifySetupChoice(true);

        // [WHEN] Business skills are disabled again.
        ApplyBusinessSkills(SetupParameters, false);

        // [THEN] A can still use data query tools.
        VerifyBusinessSkills(AgentUserId, false);
        VerifySetupChoice(false);
    end;

    [Test]
    procedure DiscardingBusinessSkillsChangePreservesSavedChoice()
    var
        SetupParameters: Codeunit "PA Setup Update Parameters";
        AgentUserId: Guid;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] Editing a setup proposal does not change the agent until Update is chosen.
        Initialize(SetupParameters, AgentUserId);

        // [GIVEN] Agent A uses business skills.
        ApplyBusinessSkills(SetupParameters, true);

        // [WHEN] The user turns off business skills and discards the proposal.
        SetupParameters.SetUseBusinessIQ(false);
        Clear(SetupParameters);

        // [THEN] The agent and the reopened setup still use business skills.
        VerifyBusinessSkills(AgentUserId, true);
        VerifySetupChoice(true);
    end;

    local procedure Initialize(var SetupParameters: Codeunit "PA Setup Update Parameters"; var AgentUserId: Guid)
    var
        Setup: Codeunit "PA Setup";
    begin
        AgentUserId := CreateGuid();
        Setup.SaveUserSecurityId(AgentUserId);
        PATestFixtures.LoadConfiguration(SetupParameters, false);
    end;

    local procedure ApplyBusinessSkills(var SetupParameters: Codeunit "PA Setup Update Parameters"; Enabled: Boolean)
    var
        Proposal: Codeunit "PA Setup";
    begin
        SetupParameters.SetUseBusinessIQ(Enabled);
        SetupParameters.CopyProposal(Proposal);
        Proposal.ApplySetup(false);
    end;

    local procedure VerifyBusinessSkills(AgentUserId: Guid; Expected: Boolean)
    var
        Metadata: Codeunit "Payables Agent Metadata";
    begin
        Assert.AreEqual(Expected, Metadata.IsOptInFeatureEnabled(AgentUserId, "Agent Opt In Feature"::BusinessIQ), 'Unexpected Business Skills opt-in.');
        Assert.IsTrue(Metadata.IsOptInFeatureEnabled(AgentUserId, "Agent Opt In Feature"::DataQueryTools), 'Data query tools must remain enabled.');
    end;

    local procedure VerifySetupChoice(Expected: Boolean)
    var
        SetupParameters: Codeunit "PA Setup Update Parameters";
        Proposal: Codeunit "PA Setup";
    begin
        PATestFixtures.LoadConfiguration(SetupParameters, false);
        SetupParameters.CopyProposal(Proposal);
        Assert.AreEqual(Expected, Proposal.GetPageRecord()."Use Business IQ", 'The setup page should show the saved choice.');
    end;

    local procedure RegisterMailbox(): Guid
    var
        EmailOutlookAccount: Record "Email - Outlook Account";
    begin
        EmailOutlookAccount.Id := CreateGuid();
        EmailOutlookAccount.Name := 'Payables';
        EmailOutlookAccount."Email Address" := LowerCase(DelChr(Format(EmailOutlookAccount.Id), '=', '{}-')) + '@contoso.com';
        EmailOutlookAccount."Outlook API Email Connector" := "Email Connector"::"Microsoft 365";
        EmailOutlookAccount.Insert();
        exit(EmailOutlookAccount.Id);
    end;
}
