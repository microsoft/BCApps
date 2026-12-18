// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace System.Agents.Designer.CustomAgent;

/// <summary>
/// Default implementation of ICustomAgentSampleSkills for samples that do not offer a Business Skills configuration.
/// </summary>
codeunit 4368 "Agent Sample No Skills" implements ICustomAgentSampleSkills
{
    Access = Internal;
    InherentEntitlements = X;
    InherentPermissions = X;

    procedure SupportsBusinessSkills(): Boolean
    begin
        exit(false);
    end;

    procedure GetBusinessSkillsInstructions(var InstructionsOutStream: OutStream)
    begin
    end;

    procedure SetupBusinessSkills()
    begin
    end;
}
