// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Agent.PayablesAgent;

using System.Agents;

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
        TempAgentSetupBuffer.Validate(State, TempAgentSetupBuffer.State::Disabled);
        PASetupUpdateParameters.SetAgentSetupBuffer(TempAgentSetupBuffer);
        PASetupUpdate.Update(PASetupUpdateParameters);
        if IsAgentActive() then
            Error(StillActiveErr);
    end;
}
