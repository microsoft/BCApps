// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace System.Test.Agents.PayablesAgent;

using Microsoft.Agent.PayablesAgent;
using System.Agents;
using System.Agents.Internal;

codeunit 133736 "PA Agent Metadata Tests"
{
    Subtype = Test;
    TestType = Uncategorized;
    TestPermissions = Disabled;
    Access = Internal;

    var
        Assert: Codeunit Assert;

    [Test]
    procedure DataQueryToolsAreEnabledForPayablesAgent()
    var
        AgentMetadataProvider: Enum "Agent Metadata Provider";
        AgentExperimental: Interface IAgentExperimental;
    begin
        // [SCENARIO] The registered Payables Agent metadata provider opts in to data query tools.
        AgentMetadataProvider := AgentMetadataProvider::"Payables Agent";
        AgentExperimental := AgentMetadataProvider;

        Assert.IsTrue(AgentExperimental.IsOptInFeatureEnabled(CreateGuid(), Enum::"Agent Opt In Feature"::DataQueryTools), 'Payables Agent must opt in to data query tools.');
    end;

    [Test]
    procedure OtherOptInFeaturesRemainDisabled()
    var
        AgentMetadataProvider: Enum "Agent Metadata Provider";
        AgentExperimental: Interface IAgentExperimental;
        Feature: Enum "Agent Opt In Feature";
        FeatureOrdinal: Integer;
        AgentUserId: Guid;
    begin
        // [SCENARIO] Opting in to data query tools does not enable other optional features.
        AgentMetadataProvider := AgentMetadataProvider::"Payables Agent";
        AgentExperimental := AgentMetadataProvider;
        AgentUserId := CreateGuid();

        foreach FeatureOrdinal in Feature.Ordinals() do begin
            Feature := Enum::"Agent Opt In Feature".FromInteger(FeatureOrdinal);
            if Feature <> Feature::DataQueryTools then
                Assert.IsFalse(AgentExperimental.IsOptInFeatureEnabled(AgentUserId, Feature), StrSubstNo('Payables Agent must not opt in to %1.', Feature));
        end;
    end;
}
