// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace System.Agents;

using System.Environment;
using System.Environment.Configuration;

/// <summary>
/// Used for setting up new agents and configuring existing agents.
/// </summary>
codeunit 4324 "Agent Setup"
{
    InherentEntitlements = X;
    InherentPermissions = X;

    /// <summary>
    /// Gets the setup record for existing agents or initializes a new setup record for new agents.
    /// </summary>
    /// <param name="AgentSetupBuffer"><see cref="AgentSetupBuffer"/> that contains the setup data.</param>
    /// <param name="UserSecurityID">Agent User Security ID, should be null for new agents</param>
    /// <param name="AgentMetadataProvider">Type of the agent that is being initialized</param>
    /// <param name="DefaultUserName">Default user name for new agents</param>
    /// <param name="DefaultDisplayName">Default display name for new agents</param>
    /// <param name="AgentSummary">Summary information about the agent</param>
    procedure GetSetupRecord(var AgentSetupBuffer: Record "Agent Setup Buffer"; UserSecurityID: Guid; AgentMetadataProvider: Enum "Agent Metadata Provider"; DefaultUserName: Code[50]; DefaultDisplayName: Text[80]; AgentSummary: Text)
    begin
        FeatureAccessManagement.AgentManagementAllowed(true);
        AgentSetupImpl.GetSetupRecord(AgentSetupBuffer, UserSecurityID, AgentMetadataProvider, DefaultUserName, DefaultDisplayName, AgentSummary);
    end;

    /// <summary>
    /// Copies the setup record from the source buffer to the target buffer.
    /// </summary>
    /// <param name="Target"><see cref="AgentSetupBuffer"/> that will receive the setup data.</param>
    /// <param name="Source"><see cref="AgentSetupBuffer"/> that contains the setup data to be copied.</param>
    procedure CopySetupRecord(var Target: Record "Agent Setup Buffer"; var Source: Record "Agent Setup Buffer")
    begin
        FeatureAccessManagement.AgentManagementAllowed(true);
        AgentSetupImpl.CopySetupRecord(Target, Source);
    end;

    /// <summary>
    /// Saves changes done. If the agent does not exist we will create a new agent otherwise we will update the agent.
    /// </summary>
    /// <param name="AgentSetupBuffer"><see cref="AgentSetupBuffer"/> that contains the setup data.</param>
    /// <returns>Agent User ID of the created or updated agent.</returns>
    procedure SaveChanges(var AgentSetupBuffer: Record "Agent Setup Buffer") "Agent User ID": Guid
    begin
        FeatureAccessManagement.AgentManagementAllowed(true);
        exit(AgentSetupImpl.SaveChanges(AgentSetupBuffer));
    end;

    /// <summary>
    /// Checks if there are any changes made in the setup buffer that need to be saved. 
    /// </summary>
    /// <param name="AgentSetupBuffer"><see cref="AgentSetupBuffer"/> that contains the setup data.</param>
    /// <returns>True if there are changes made, false otherwise.</returns>
    procedure GetChangesMade(var AgentSetupBuffer: Record "Agent Setup Buffer"): Boolean
    begin
        FeatureAccessManagement.AgentManagementAllowed(true);
        exit(AgentSetupImpl.GetChangesMade(AgentSetupBuffer));
    end;

    /// <summary>
    /// Opens a page where the language and region settings for the agent can be updated.
    /// </summary>
    /// <param name="AgentSetupBuffer"><see cref="AgentSetupBuffer"/> that contains the setup data.</param>
    /// <returns>True if the language and region settings were updated, false otherwise.</returns>
    procedure OpenLanguageAndRegionPage(var AgentSetupBuffer: Record "Agent Setup Buffer"): Boolean
    begin
        FeatureAccessManagement.AgentManagementAllowed(true);
        exit(AgentSetupImpl.OpenLanguageAndRegionPage(AgentSetupBuffer));
    end;

    /// <summary>
    /// Retrieves the summary information about the agent.
    /// </summary>
    /// <param name="AgentSetupBuffer"><see cref="AgentSetupBuffer"/> that contains the setup data.</param>
    /// <returns>Summary information about the agent.</returns>
    procedure GetAgentSummary(var AgentSetupBuffer: Record "Agent Setup Buffer"): Text
    begin
        FeatureAccessManagement.AgentManagementAllowed(true);
        exit(AgentSetupImpl.GetAgentSummary(AgentSetupBuffer));
    end;

    /// <summary>
    /// Opens a page where the user access control settings for the agent can be updated.
    /// </summary>
    /// <param name="AgentSetupBuffer"><see cref="AgentSetupBuffer"/> that contains the setup data.</param>
    /// <returns>True if the user access control settings were updated, false otherwise.</returns>
    procedure OpenAgentAccessControlPage(var AgentSetupBuffer: Record "Agent Setup Buffer"): Boolean
    begin
        FeatureAccessManagement.AgentManagementAllowed(true);
        exit(AgentSetupImpl.OpenAgentAccessControlSetup(AgentSetupBuffer));
    end;

    /// <summary>
    /// Allows the user to select a profile out of the list of available profiles.
    /// The user settings record will be updated with the selected profile.
    /// </summary>
    /// <param name="UserSettingsRec">User settings to update with the new profile</param>
    procedure OpenProfileLookup(var UserSettingsRec: Record "User Settings"): Boolean
    begin
        FeatureAccessManagement.AgentManagementAllowed(true);
        exit(AgentSetupImpl.OpenProfileLookup(UserSettingsRec));
    end;

    /// <summary>
    /// Allows the user to select an agent out of the list of enabled agents.
    /// </summary>
    /// <returns>The security ID of the selected agent or the empty guid if none selected.</returns>
    procedure OpenAgentLookup(var AgentUserSecurityId: Guid): Boolean
    begin
        FeatureAccessManagement.AgentManagementAllowed(true);
        exit(AgentSetupImpl.OpenAgentLookup(AgentUserSecurityId));
    end;

    /// <summary>
    /// Finds the agent user security ID based on the provided user name.
    /// </summary> 
    /// <param name="AgentUserName">The user name to search for. You can provide a partial or full user name.</param>
    /// <param name="AgentUserSecurityId">The security ID of the agent user if found, otherwise a null guid.</param>
    /// <returns>True if an agent with the provided user name is found, false otherwise.</returns>
    procedure FindAgentByUserName(AgentUserName: Text; var AgentUserSecurityId: Guid): Boolean
    begin
        FeatureAccessManagement.AgentManagementAllowed(true);
        exit(AgentSetupImpl.FindAgentByUserName(AgentUserName, AgentUserSecurityId));
    end;

    /// <summary>
    /// Allows the user to select an agent out of the list of enabled agents.
    /// </summary>
    /// <param name="AgentType">The type of agent to filter the lookup on.</param>
    /// <returns>The security ID of the selected agent or the empty guid if none selected.</returns>
    procedure OpenAgentLookup(AgentType: Enum "Agent Metadata Provider"; var AgentUserSecurityId: Guid): Boolean
    begin
        FeatureAccessManagement.AgentManagementAllowed(true);
        exit(AgentSetupImpl.OpenAgentLookup(AgentType, AgentUserSecurityId));
    end;

    /// <summary>
    /// Opens the setup page for the agent.
    /// </summary>
    /// <param name="AgentSetupBuffer">A record that should point to the agent.</param>
    procedure OpenSetupPage(var AgentSetupBuffer: Record "Agent Setup Buffer")
    begin
        FeatureAccessManagement.AgentManagementAllowed(true);
        AgentSetupImpl.OpenSetupPage(AgentSetupBuffer."User Security ID");
    end;

    /// <summary>
    /// Opens the setup page for the agent.
    /// </summary>
    /// <param name="AgentUserSecurityId">The user security ID of the agent.</param>
    procedure OpenSetupPage(AgentUserSecurityId: Guid)
    begin
        FeatureAccessManagement.AgentManagementAllowed(true);
        AgentSetupImpl.OpenSetupPage(AgentUserSecurityId);
    end;

    /// <summary>
    /// Opens the page where the user access control settings for the agent can be updated.
    /// </summary>
    /// <param name="AgentSetupBuffer"><see cref="AgentSetupBuffer"/> that contains the setup data.</param>
    /// <returns>True if the user access control settings were updated, false otherwise.</returns>
    [Scope('OnPrem')]
    procedure UpdateUserAccessControl(var AgentSetupBuffer: Record "Agent Setup Buffer"): Boolean
    begin
        FeatureAccessManagement.AgentManagementAllowed(true);
        exit(AgentSetupImpl.OpenAgentAccessControlSetup(AgentSetupBuffer));
    end;

    internal procedure GetBusinessSkillsStatus(AgentMetadataProvider: Enum "Agent Metadata Provider"; AgentUserSecurityId: Guid; var StatusText: Text): Boolean
    var
        ShowBusinessSkills: Boolean;
        Handled: Boolean;
    begin
        ShowBusinessSkills := true;
        StatusText := '';
        OnBeforeGetBusinessSkillsStatus(AgentMetadataProvider, AgentUserSecurityId, ShowBusinessSkills, StatusText, Handled);
        if not Handled then begin
            ShowBusinessSkills := true;
            StatusText := '';
        end;

        if not ShowBusinessSkills then
            exit(false);

        if StatusText = '' then
            StatusText := AgentSetupImpl.GetDefaultBusinessSkillsStatusText(AgentUserSecurityId);
        exit(true);
    end;

    internal procedure ConfigureBusinessSkills(AgentMetadataProvider: Enum "Agent Metadata Provider"; AgentUserSecurityId: Guid)
    var
        Handled: Boolean;
    begin
        OnBeforeConfigureBusinessSkills(AgentMetadataProvider, AgentUserSecurityId, Handled);
        if Handled then
            exit;

        AgentSetupImpl.ConfigureBusinessSkills(AgentUserSecurityId);
    end;

    /// <summary>
    /// Raised when the agent setup part determines whether and how to show the business skills entry for an agent.
    /// By default, the entry is shown and its text reflects <c>Business Skill.IsUsingSkills</c>.
    /// Set Handled to true to apply the values of ShowBusinessSkills and StatusText.
    /// </summary>
    /// <param name="AgentMetadataProvider">The type of the agent. Subscribers should only handle their own agent type.</param>
    /// <param name="AgentUserSecurityId">The user security ID of the agent. Empty when the agent is not created yet.</param>
    /// <param name="ShowBusinessSkills">Set to false to hide the business skills entry, for example when the agent does not use business skills.</param>
    /// <param name="StatusText">The status text shown next to the link. Leave empty to show the default status text.</param>
    /// <param name="Handled">Set to true to apply the values of ShowBusinessSkills and StatusText.</param>
    [IntegrationEvent(false, false)]
    local procedure OnBeforeGetBusinessSkillsStatus(AgentMetadataProvider: Enum "Agent Metadata Provider"; AgentUserSecurityId: Guid; var ShowBusinessSkills: Boolean; var StatusText: Text; var Handled: Boolean)
    begin
    end;

    /// <summary>
    /// Raised when the user chooses the business skills link on the agent setup part.
    /// By default, <c>Business Skill.OpenSkillAccess</c> is called for the agent.
    /// Set Handled to true after opening your own business skills configuration.
    /// </summary>
    /// <param name="AgentMetadataProvider">The type of the agent. Subscribers should only handle their own agent type.</param>
    /// <param name="AgentUserSecurityId">The user security ID of the agent. Empty when the agent is not created yet.</param>
    /// <param name="Handled">Set to true to skip the default business skills configuration.</param>
    [IntegrationEvent(false, false)]
    local procedure OnBeforeConfigureBusinessSkills(AgentMetadataProvider: Enum "Agent Metadata Provider"; AgentUserSecurityId: Guid; var Handled: Boolean)
    begin
    end;

    var
        AgentSetupImpl: Codeunit "Agent Setup Impl.";
        FeatureAccessManagement: Codeunit "Feature Access Management";
}