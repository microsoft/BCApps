// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Agent.PayablesAgent;

interface "PADev Scenario"
{
    Access = Internal;

    procedure GetDescription(): Text;

    procedure GetExpectedBehavior(): Text;

    procedure GetVariants(var Variant: Record "PADev Scenario Variant" temporary);

    procedure GetPdfResourceName(VariantCode: Code[20]): Text;

    procedure Declare(VariantCode: Code[20]; var Declarations: Codeunit "PADev Scenario Declarations");

    procedure Prepare(VariantCode: Code[20])
    var
        Preparation: Codeunit "PADev Scenario Preparation";
        Declarations: Codeunit "PADev Scenario Declarations";
    begin
        Preparation.CleanCompany();
        Declare(VariantCode, Declarations);
        Declarations.CreateFixtures();
    end;
}
