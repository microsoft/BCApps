// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace System.Agents.Designer.CustomAgent;

/// <summary>
/// Defines the optional contract for sample agents that can run with Business Skills.
/// A sample that supports Business Skills is imported either with its full instructions and Business Skills turned off,
/// or with the instructions returned by GetBusinessSkillsInstructions and the skills created by SetupBusinessSkills.
/// </summary>
interface ICustomAgentSampleSkills
{
    // TODO(agent) change accessibility when opening up.
    Access = Internal;

    /// <summary>
    /// Specifies whether the sample agent offers a Business Skills configuration.
    /// </summary>
    /// <returns>True if the sample agent can run with Business Skills.</returns>
    procedure SupportsBusinessSkills(): Boolean;

    /// <summary>
    /// Writes the instructions the agent uses when it runs with Business Skills.
    /// </summary>
    /// <param name="InstructionsOutStream">The stream to write the instructions to.</param>
    procedure GetBusinessSkillsInstructions(var InstructionsOutStream: OutStream);

    /// <summary>
    /// Creates the Business Skills the sample agent uses. Existing skills must keep their content and status
    /// so that changes made by users are preserved.
    /// </summary>
    procedure SetupBusinessSkills();
}
