// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Agent.PayablesAgent;

codeunit 133320 "PADev Batch Submission"
{
    Access = Internal;

    var
        TempVariant: Record "PADev Scenario Variant" temporary;
        ReviewPolicy: Enum "PADev Review Policy";

    trigger OnRun()
    var
        Runner: Codeunit "PADev Scenario Runner";
    begin
        Runner.Launch(TempVariant, ReviewPolicy);
    end;

    procedure Configure(ScenarioVariant: Record "PADev Scenario Variant" temporary; NewReviewPolicy: Enum "PADev Review Policy")
    begin
        TempVariant := ScenarioVariant;
        ReviewPolicy := NewReviewPolicy;
    end;
}
