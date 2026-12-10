// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Agent.PayablesAgent;

using System.Agents;

/// <summary>
/// Which Payables Agent version runs the scenarios (1 or 2), and the agent's state. Changing the version deactivates
/// the agent first; the next Run activates it again (PA "EnsureActivated"), configured for the selected version.
/// Uses Payables Agent's own setup procedures (internalsVisibleTo), as its evaluation fixtures do.
/// </summary>
codeunit 133318 "PADev Agent Version"
{
    Access = Internal;

    var
        StillActiveErr: Label 'The Payables Agent could not be deactivated.', Locked = true;

    procedure GetVersion(): Integer
    var
        PAV1V2Flag: Codeunit "PA V1V2 Flag";
    begin
        if PAV1V2Flag.IsV2Active() then
            exit(2);
        exit(1);
    end;

    /// <summary>Deactivates the agent, then selects the version. Errors if the version isn't available here.</summary>
    procedure SetVersion(Version: Integer)
    var
        PATestFixtures: Codeunit "PA Test Fixtures";
    begin
        DeactivateAgent();
        PATestFixtures.PrepareEvaluationVersion(Version);
    end;

    procedure IsAgentActive(): Boolean
    var
        PASetup: Codeunit "PA Setup";
    begin
        exit(PASetup.IsStoredAgentEnabled());
    end;

    /// <summary>The agent's state becomes Disabled (email monitoring goes off with it). Nothing if it isn't active.</summary>
    procedure DeactivateAgent()
    var
        TempAgentSetupBuffer: Record "Agent Setup Buffer" temporary;
        PATestFixtures: Codeunit "PA Test Fixtures";
        PASetupUpdate: Codeunit "PA Setup Update";
        PASetupUpdateParameters: Codeunit "PA Setup Update Parameters";
    begin
        if not IsAgentActive() then
            exit;
        PATestFixtures.LoadConfiguration(PASetupUpdateParameters, true);
        PASetupUpdateParameters.GetAgentSetupBuffer(TempAgentSetupBuffer);
        // Validate, not assign: only the State validation marks the change ("State Updated"), and Agent Setup saves the
        // state only when it is marked.
        TempAgentSetupBuffer.Validate(State, TempAgentSetupBuffer.State::Disabled);
        PASetupUpdateParameters.SetAgentSetupBuffer(TempAgentSetupBuffer);
        PASetupUpdate.Update(PASetupUpdateParameters);
        if IsAgentActive() then
            Error(StillActiveErr);
    end;
}
