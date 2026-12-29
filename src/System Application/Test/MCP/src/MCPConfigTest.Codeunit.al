// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace System.Test.MCP;

using System.AI;
using System.Environment;
using System.MCP;
using System.Privacy;
using System.Reflection;
using System.TestLibraries.AI;
using System.TestLibraries.Environment;
using System.TestLibraries.MCP;
using System.TestLibraries.Utilities;
using System.Text;
using System.Utilities;

codeunit 130130 "MCP Config Test"
{
    Subtype = Test;
    TestPermissions = Disabled;

    var
        Any: Codeunit Any;
        Assert: Codeunit "Library Assert";
        MCPConfig: Codeunit "MCP Config";
        MCPConfigTestLibrary: Codeunit "MCP Config Test Library";
        ExpectedConfigurationName: Text[100];
        ExpectedOtherMappingEntryNo: Integer;
        CopilotConfirmationResponse: Boolean;
        CopilotConfirmationCount: Integer;
        CopilotMappingRemove: Boolean;
        CopilotConfirmationQuestion: Text[1024];
        AzureOpenAITxt: Label 'Azure OpenAI', Locked = true;
        ConfigurationWithMissingAgentJsonTxt: Label '{"name":"Imported configuration","enableAgents":true,"tools":[],"agents":[{"agentId":"%1"}]}', Locked = true;

    #region Configurations

    [Test]
    procedure TestCreateConfiguration()
    var
        MCPConfiguration: Record "MCP Configuration";
        Name: Text[100];
        Description: Text[250];
        ConfigId: Guid;
    begin
        // [GIVEN] Configuration properties
        Name := CopyStr(Any.AlphabeticText(100), 1, 100);
        Description := CopyStr(Any.AlphabeticText(250), 1, 250);

        // [WHEN] Create configuration is called
        ConfigId := MCPConfig.CreateConfiguration(Name, Description);

        // [THEN] Configuration is created
        MCPConfiguration.GetBySystemId(ConfigId);
        Assert.AreEqual(Name, MCPConfiguration.Name, 'Name mismatch');
        Assert.AreEqual(Description, MCPConfiguration.Description, 'Description mismatch');
        Assert.IsFalse(MCPConfiguration.EnablePageTools, 'Page Tools should be disabled by default');
    end;

    [Test]
    procedure TestActivateConfiguration()
    var
        MCPConfiguration: Record "MCP Configuration";
        ConfigId: Guid;
    begin
        // [GIVEN] Configuration is created
        ConfigId := CreateMCPConfig(false, false, true, false);

        // [WHEN] Activate configuration is called
        MCPConfig.ActivateConfiguration(ConfigId, true);

        // [THEN] Configuration is activated
        MCPConfiguration.GetBySystemId(ConfigId);
        Assert.IsTrue(MCPConfiguration.Active, 'Configuration is not active');
    end;

    [Test]
    procedure TestDeactivateConfiguration()
    var
        MCPConfiguration: Record "MCP Configuration";
        ConfigId: Guid;
    begin
        // [GIVEN] Configuration is created
        ConfigId := CreateMCPConfig(true, false, true, false);

        // [WHEN] Deactivate configuration is called
        MCPConfig.ActivateConfiguration(ConfigId, false);

        // [THEN] Configuration is deactivated
        MCPConfiguration.GetBySystemId(ConfigId);
        Assert.IsFalse(MCPConfiguration.Active, 'Configuration is not deactivated');
    end;

    [Test]
    procedure TestEnableDynamicToolMode()
    var
        MCPConfiguration: Record "MCP Configuration";
        ConfigId: Guid;
    begin
        // [GIVEN] Configuration is created with API Tools enabled (Dynamic Tool Mode requires it)
        ConfigId := CreateMCPConfig(false, false, true, false);
        MCPConfig.EnableAPITools(ConfigId, true);

        // [WHEN] Enable tool search mode is called
        MCPConfig.EnableDynamicToolMode(ConfigId, true);

        // [THEN] Dynamic tool mode is enabled
        MCPConfiguration.GetBySystemId(ConfigId);
        Assert.IsTrue(MCPConfiguration.EnableDynamicToolMode, 'Dynamic tool mode is not enabled');
    end;

    [Test]
    procedure TestDisableDynamicToolMode()
    var
        MCPConfiguration: Record "MCP Configuration";
        ConfigId: Guid;
    begin
        // [GIVEN] Configuration is created
        ConfigId := CreateMCPConfig(false, true, true, false);

        // [WHEN] Disable dynamic tool mode is called
        MCPConfig.EnableDynamicToolMode(ConfigId, false);

        // [THEN] Dynamic tool mode is disabled
        MCPConfiguration.GetBySystemId(ConfigId);
        Assert.IsFalse(MCPConfiguration.EnableDynamicToolMode, 'Dynamic tool mode is not disabled');
    end;

    [Test]
    procedure TestDisableDynamicToolModeDisablesDiscoverReadOnlyObjects()
    var
        MCPConfiguration: Record "MCP Configuration";
        ConfigId: Guid;
    begin
        // [GIVEN] Configuration is created
        ConfigId := CreateMCPConfig(false, true, true, true);

        // [WHEN] Disable dynamic tool mode is called
        MCPConfig.EnableDynamicToolMode(ConfigId, false);

        // [THEN] Dynamic tool mode is disabled
        MCPConfiguration.GetBySystemId(ConfigId);
        Assert.IsFalse(MCPConfiguration.EnableDynamicToolMode, 'Dynamic tool mode is not disabled');
        Assert.IsFalse(MCPConfiguration.DiscoverReadOnlyObjects, 'Access to all read-only objects is not disabled');
    end;

    [Test]
    procedure TestEnableDiscoverReadOnlyObjects()
    var
        MCPConfiguration: Record "MCP Configuration";
        ConfigId: Guid;
    begin
        // [GIVEN] Configuration is created
        ConfigId := CreateMCPConfig(false, true, false, false);

        // [WHEN] Enable access to all read-only objects is called
        MCPConfig.EnableDiscoverReadOnlyObjects(ConfigId, true);

        // [THEN] Access to all read-only objects is enabled
        MCPConfiguration.GetBySystemId(ConfigId);
        Assert.IsTrue(MCPConfiguration.DiscoverReadOnlyObjects, 'Access to all read-only objects is not enabled');
    end;

    [Test]
    procedure TestDisableDiscoverReadOnlyObjects()
    var
        MCPConfiguration: Record "MCP Configuration";
        ConfigId: Guid;
    begin
        // [GIVEN] Configuration is created
        ConfigId := CreateMCPConfig(false, true, false, true);

        // [WHEN] Disable access to all read-only objects is called
        MCPConfig.EnableDiscoverReadOnlyObjects(ConfigId, false);

        // [THEN] Access to all read-only objects is disabled
        MCPConfiguration.GetBySystemId(ConfigId);
        Assert.IsFalse(MCPConfiguration.DiscoverReadOnlyObjects, 'Access to all read-only objects is not disabled');
    end;

    [Test]
    procedure TestEnableDiscoverReadOnlyObjectsWithoutDynamicToolMode()
    var
        ConfigId: Guid;
    begin
        // [GIVEN] Configuration is created
        ConfigId := CreateMCPConfig(false, false, false, false);

        // [WHEN] Enable access to all read-only objects is called
        asserterror MCPConfig.EnableDiscoverReadOnlyObjects(ConfigId, true);

        // [THEN] Error message is returned
        Assert.ExpectedError('Dynamic tool mode needs to be enabled to discover read-only objects.');
    end;

    [Test]
    procedure TestAllowCreateUpdateDeleteTools()
    var
        MCPConfigurationTool: Record "MCP Configuration Tool";
        ConfigId: Guid;
        ToolId: Guid;
    begin
        // [GIVEN] Configuration and tool is created
        ConfigId := CreateMCPConfig(false, false, false, false);
        ToolId := CreateMCPConfigTool(ConfigId);
        Commit();

        // [WHEN] Allow create is called
        asserterror MCPConfig.AllowCreate(ToolId, true);

        // [THEN] Error message is returned
        Assert.ExpectedError('Create, update and delete tools are not allowed for this MCP configuration.');

        // [GIVEN] Create, update and delete tools are allowed
        MCPConfig.AllowCreateUpdateDeleteTools(ConfigId, true);

        // [WHEN] Allow create is called
        MCPConfig.AllowCreate(ToolId, true);

        // [THEN] Allow create is set to true
        MCPConfigurationTool.GetBySystemId(ToolId);
        Assert.IsTrue(MCPConfigurationTool."Allow Create", 'Allow Create is not true');
    end;

    [Test]
    procedure TestCopyConfiguration()
    var
        SourceMCPConfiguration: Record "MCP Configuration";
        NewMCPConfiguration: Record "MCP Configuration";
        SourceMCPConfigurationTool: Record "MCP Configuration Tool";
        NewMCPConfigurationTool: Record "MCP Configuration Tool";
        SourceConfigId: Guid;
        SourceConfigToolId: Guid;
        NewConfigId: Guid;
    begin
        // [GIVEN] Source configuration and tool are created
        SourceConfigId := CreateMCPConfig(true, true, true, false);
        SourceConfigToolId := CreateMCPConfigTool(SourceConfigId);
        MCPConfig.EnablePageTools(SourceConfigId, true);

        // [WHEN] Configuration is copied
        SourceMCPConfiguration.GetBySystemId(SourceConfigId);
        SourceMCPConfigurationTool.GetBySystemId(SourceConfigToolId);
        NewConfigId := MCPConfig.CopyConfiguration(SourceConfigId, CopyStr('Copy of ' + SourceMCPConfiguration.Name, 1, 100), CopyStr('Copy of ' + SourceMCPConfiguration.Description, 1, 250));

        // [THEN] New configuration is created with the same properties and tools
        NewMCPConfiguration.GetBySystemId(NewConfigId);
        Assert.AreEqual(NewMCPConfiguration.Name, 'Copy of ' + SourceMCPConfiguration.Name, 'Name mismatch');
        Assert.AreEqual(NewMCPConfiguration.Description, 'Copy of ' + SourceMCPConfiguration.Description, 'Description mismatch');
        Assert.AreEqual(NewMCPConfiguration.Active, SourceMCPConfiguration.Active, 'Active is not true');
        Assert.AreEqual(NewMCPConfiguration.EnableDynamicToolMode, SourceMCPConfiguration.EnableDynamicToolMode, 'EnableDynamicToolMode is not true');
        Assert.AreEqual(NewMCPConfiguration.EnableAgents, SourceMCPConfiguration.EnableAgents, 'EnableAgents mismatch');
        Assert.IsTrue(NewMCPConfiguration.EnablePageTools, 'Page Tools should remain enabled in the copied configuration');
        Assert.AreEqual(NewMCPConfiguration.AllowProdChanges, SourceMCPConfiguration.AllowProdChanges, 'AllowProdChanges is not true');

        NewMCPConfigurationTool.SetRange(ID, NewConfigId);
        NewMCPConfigurationTool.FindFirst();
        Assert.AreEqual(NewMCPConfigurationTool."Object Id", SourceMCPConfigurationTool."Object Id", 'Object Id mismatch');
        Assert.AreEqual(NewMCPConfigurationTool."Object Type", SourceMCPConfigurationTool."Object Type", 'Object Type mismatch');
        Assert.AreEqual(NewMCPConfigurationTool."Allow Read", SourceMCPConfigurationTool."Allow Read", 'Allow Read mismatch');
        Assert.AreEqual(NewMCPConfigurationTool."Allow Create", SourceMCPConfigurationTool."Allow Create", 'Allow Create mismatch');
        Assert.AreEqual(NewMCPConfigurationTool."Allow Modify", SourceMCPConfigurationTool."Allow Modify", 'Allow Modify mismatch');
        Assert.AreEqual(NewMCPConfigurationTool."Allow Delete", SourceMCPConfigurationTool."Allow Delete", 'Allow Delete mismatch');
        Assert.AreEqual(NewMCPConfigurationTool."Allow Bound Actions", SourceMCPConfigurationTool."Allow Bound Actions", 'Allow Bound Actions mismatch');
        AssertConfigurationAgentCount(NewConfigId, 0);
    end;

    #endregion

    #region API Tools

    [Test]
    procedure TestEnableAPITools()
    var
        MCPConfiguration: Record "MCP Configuration";
        ConfigId: Guid;
    begin
        ConfigId := CreateMCPConfig(false, false, true, false);
        MCPConfig.EnableAPITools(ConfigId, true);
        MCPConfiguration.GetBySystemId(ConfigId);
        Assert.IsTrue(MCPConfiguration.EnableApiTools, 'API Tools should be enabled');
    end;

    [Test]
    procedure TestDisableAPITools()
    var
        MCPConfiguration: Record "MCP Configuration";
        ConfigId: Guid;
    begin
        ConfigId := CreateMCPConfig(false, false, true, false);
        MCPConfig.EnableAPITools(ConfigId, false);
        MCPConfiguration.GetBySystemId(ConfigId);
        Assert.IsFalse(MCPConfiguration.EnableApiTools, 'API Tools should be disabled');
    end;

    [Test]
    procedure TestDisableAPIToolsDisablesDynamicToolMode()
    var
        MCPConfiguration: Record "MCP Configuration";
        ConfigId: Guid;
    begin
        // [GIVEN] A configuration with API Tools, Dynamic Tool Mode, and Discover Read-Only Objects on
        ConfigId := CreateMCPConfig(false, true, true, true);
        MCPConfig.EnableAPITools(ConfigId, true);

        // [WHEN] API Tools is disabled
        MCPConfig.EnableAPITools(ConfigId, false);

        // [THEN] Dynamic Tool Mode and Discover Read-Only Objects cascade off with it
        MCPConfiguration.GetBySystemId(ConfigId);
        Assert.IsFalse(MCPConfiguration.EnableApiTools, 'API Tools should be disabled');
        Assert.IsFalse(MCPConfiguration.EnableDynamicToolMode, 'Dynamic Tool Mode should cascade off');
        Assert.IsFalse(MCPConfiguration.DiscoverReadOnlyObjects, 'Discover Read-Only Objects should cascade off');
    end;

    #endregion

    #region Data Query Tools

    [Test]
    procedure TestEnableDataQueryTools()
    var
        MCPConfiguration: Record "MCP Configuration";
        ConfigId: Guid;
    begin
        ConfigId := CreateMCPConfig(false, false, true, false);
        MCPConfig.EnableDataQueryTools(ConfigId, true);
        MCPConfiguration.GetBySystemId(ConfigId);
        Assert.IsTrue(MCPConfiguration.EnableAlQueryTools, 'Data Query Tools should be enabled');
    end;

    [Test]
    procedure TestDisableDataQueryTools()
    var
        MCPConfiguration: Record "MCP Configuration";
        ConfigId: Guid;
    begin
        ConfigId := CreateMCPConfig(false, false, true, false);
        MCPConfig.EnableDataQueryTools(ConfigId, false);
        MCPConfiguration.GetBySystemId(ConfigId);
        Assert.IsFalse(MCPConfiguration.EnableAlQueryTools, 'Data Query Tools should be disabled');
    end;

    #endregion

    #region Page Tools

    [Test]
    procedure TestEnablePageTools()
    var
        MCPConfiguration: Record "MCP Configuration";
        ConfigId: Guid;
    begin
        // [FEATURE] [MCP] [Page Tools]
        // [SCENARIO] Enabling Page Tools does not enable API Tools.
        // [GIVEN] A configuration with API Tools disabled
        ConfigId := CreateMCPConfig(false, false, true, false);
        MCPConfig.EnableAPITools(ConfigId, false);

        // [WHEN] Page Tools are enabled
        MCPConfig.EnablePageTools(ConfigId, true);

        // [THEN] Only the Page Tools setting is enabled
        MCPConfiguration.GetBySystemId(ConfigId);
        Assert.IsTrue(MCPConfiguration.EnablePageTools, 'Page Tools should be enabled');
        Assert.IsFalse(MCPConfiguration.EnableApiTools, 'Enabling Page Tools should not enable API Tools');
    end;

    [Test]
    procedure TestDisablePageTools()
    var
        MCPConfiguration: Record "MCP Configuration";
        ConfigId: Guid;
    begin
        // [FEATURE] [MCP] [Page Tools]
        // [SCENARIO] Page Tools can be disabled for a configuration.
        // [GIVEN] A configuration with Page Tools enabled
        ConfigId := CreateMCPConfig(false, false, true, false);
        MCPConfig.EnablePageTools(ConfigId, true);

        // [WHEN] Page Tools are disabled
        MCPConfig.EnablePageTools(ConfigId, false);

        // [THEN] The saved Page Tools setting is cleared
        MCPConfiguration.GetBySystemId(ConfigId);
        Assert.IsFalse(MCPConfiguration.EnablePageTools, 'Page Tools should be disabled');
    end;

    [Test]
    procedure TestEnablePageToolsForMissingConfiguration()
    begin
        // [FEATURE] [MCP] [Page Tools]
        // [SCENARIO] Enabling Page Tools for a missing configuration reports an error.
        // [GIVEN] A configuration ID that does not exist
        // [WHEN] Page Tools are enabled for that ID
        asserterror MCPConfig.EnablePageTools(CreateGuid(), true);

        // [THEN] The configuration-not-found error is returned
        Assert.ExpectedError('The MCP configuration was not found.');
    end;

    #endregion

    #region Agent Tools

    [Test]
    procedure TestEnableAgents()
    var
        MCPConfiguration: Record "MCP Configuration";
        ConfigId: Guid;
    begin
        ConfigId := CreateMCPConfig(false, false, true, false);

        MCPConfig.EnableAgents(ConfigId, true);

        MCPConfiguration.GetBySystemId(ConfigId);
        Assert.IsTrue(MCPConfiguration.EnableAgents, 'Agent Tools should be enabled');
    end;

    [Test]
    procedure TestDisableAgents()
    var
        MCPConfiguration: Record "MCP Configuration";
        ConfigId: Guid;
    begin
        ConfigId := CreateMCPConfig(false, false, true, false);
        MCPConfig.EnableAgents(ConfigId, true);

        MCPConfig.EnableAgents(ConfigId, false);

        MCPConfiguration.GetBySystemId(ConfigId);
        Assert.IsFalse(MCPConfiguration.EnableAgents, 'Agent Tools should be disabled');
    end;

    [Test]
    procedure TestEnableAgentsMissingConfigurationDoesNothing()
    var
        MCPConfiguration: Record "MCP Configuration";
        ConfigId: Guid;
    begin
        ConfigId := CreateMCPConfig(false, false, true, false);

        MCPConfig.EnableAgents(CreateGuid(), true);
        MCPConfig.EnableAgents(CreateGuid(), false);

        MCPConfiguration.GetBySystemId(ConfigId);
        Assert.IsFalse(MCPConfiguration.EnableAgents, 'Unrelated configuration was changed');
    end;

    [Test]
    procedure TestCopyConfigurationCopiesAgents()
    var
        MCPConfiguration: Record "MCP Configuration";
        MCPConfigurationAgent: Record "MCP Configuration Agent";
        SourceConfigId: Guid;
        NewConfigId: Guid;
        FirstAgentId: Guid;
        SecondAgentId: Guid;
    begin
        SourceConfigId := CreateMCPConfig(false, false, true, false);
        MCPConfig.EnableAgents(SourceConfigId, true);
        FirstAgentId := CreateGuid();
        SecondAgentId := CreateGuid();
        InsertConfigurationAgent(SourceConfigId, FirstAgentId, 'First agent');
        InsertConfigurationAgent(SourceConfigId, SecondAgentId, 'Second agent');

        NewConfigId := MCPConfig.CopyConfiguration(SourceConfigId, CopyStr(Format(CreateGuid()), 1, 100), 'Copied configuration');

        MCPConfiguration.GetBySystemId(NewConfigId);
        Assert.IsTrue(MCPConfiguration.EnableAgents, 'EnableAgents was not copied');
        AssertConfigurationAgentCount(NewConfigId, 2);
        MCPConfigurationAgent.Get(NewConfigId, FirstAgentId);
        MCPConfigurationAgent.TestField("Agent Name", 'First agent');
        MCPConfigurationAgent.Get(NewConfigId, SecondAgentId);
        MCPConfigurationAgent.TestField("Agent Name", 'Second agent');
        AssertConfigurationAgentCount(SourceConfigId, 2);
    end;

    [Test]
    procedure TestDeleteConfigurationRemovesOnlyOwnedAgents()
    var
        MCPConfiguration: Record "MCP Configuration";
        MCPConfigurationAgent: Record "MCP Configuration Agent";
        DeletedConfigId: Guid;
        OtherConfigId: Guid;
        SharedAgentId: Guid;
    begin
        DeletedConfigId := CreateMCPConfig(false, false, true, false);
        OtherConfigId := CreateMCPConfig(false, false, true, false);
        SharedAgentId := CreateGuid();
        InsertConfigurationAgent(DeletedConfigId, SharedAgentId, 'Deleted agent');
        InsertConfigurationAgent(DeletedConfigId, CreateGuid(), 'Second agent');
        InsertConfigurationAgent(OtherConfigId, SharedAgentId, 'Retained agent');

        MCPConfig.DeleteConfiguration(DeletedConfigId);

        Assert.IsFalse(MCPConfiguration.GetBySystemId(DeletedConfigId), 'Deleted configuration still exists');
        AssertConfigurationAgentCount(DeletedConfigId, 0);
        AssertConfigurationAgentCount(OtherConfigId, 1);
        MCPConfigurationAgent.Get(OtherConfigId, SharedAgentId);
        MCPConfigurationAgent.TestField("Agent Name", 'Retained agent');
    end;

    [Test]
    procedure TestDeleteConfigurationRecordRemovesAgents()
    var
        MCPConfiguration: Record "MCP Configuration";
        ConfigId: Guid;
    begin
        ConfigId := CreateMCPConfig(false, false, true, false);
        InsertConfigurationAgent(ConfigId, CreateGuid(), 'Configured agent');

        MCPConfiguration.GetBySystemId(ConfigId);
        MCPConfiguration.Delete(true);

        AssertConfigurationAgentCount(ConfigId, 0);
    end;

    [Test]
    procedure TestCreateAgentToolWithMissingAgent()
    var
        ConfigId: Guid;
    begin
        ConfigId := CreateMCPConfig(false, false, true, false);

        asserterror MCPConfig.CreateAgentTool(ConfigId, CreateGuid());

        Assert.ExpectedError('The selected agent no longer exists.');
        AssertConfigurationAgentCount(ConfigId, 0);
    end;

    [Test]
    procedure TestGetAgentToolId()
    var
        MCPConfigurationAgent: Record "MCP Configuration Agent";
        ConfigId: Guid;
        AgentId: Guid;
    begin
        ConfigId := CreateMCPConfig(false, false, true, false);
        AgentId := CreateGuid();
        InsertConfigurationAgent(ConfigId, AgentId, 'Configured agent');
        MCPConfigurationAgent.Get(ConfigId, AgentId);

        Assert.AreEqual(MCPConfigurationAgent.SystemId, MCPConfig.GetAgentToolId(ConfigId, AgentId), 'Agent tool ID mismatch');
        Assert.IsTrue(IsNullGuid(MCPConfig.GetAgentToolId(ConfigId, CreateGuid())), 'Missing agent tool should return an empty GUID');
    end;

    [Test]
    procedure TestDeleteAgentToolDeletesAgentTool()
    var
        MCPConfigurationAgent: Record "MCP Configuration Agent";
        ConfigId: Guid;
        AgentId: Guid;
    begin
        ConfigId := CreateMCPConfig(false, false, true, false);
        AgentId := CreateGuid();
        InsertConfigurationAgent(ConfigId, AgentId, 'Configured agent');
        MCPConfigurationAgent.Get(ConfigId, AgentId);

        MCPConfig.DeleteAgentTool(MCPConfigurationAgent.SystemId);

        AssertConfigurationAgentCount(ConfigId, 0);
    end;

    [Test]
    procedure TestDeleteAgentToolDoesNotDeleteAPIToolWithSameSystemId()
    var
        MCPConfigurationAgent: Record "MCP Configuration Agent";
        MCPConfigurationTool: Record "MCP Configuration Tool";
        ConfigId: Guid;
        SharedSystemId: Guid;
    begin
        ConfigId := CreateMCPConfig(false, false, true, false);
        SharedSystemId := CreateMCPConfigTool(ConfigId);
        MCPConfigurationAgent.ID := ConfigId;
        MCPConfigurationAgent."Agent ID" := CreateGuid();
        MCPConfigurationAgent."Agent Name" := 'Configured agent';
        MCPConfigurationAgent.SystemId := SharedSystemId;
        MCPConfigurationAgent.Insert(false, true);

        MCPConfig.DeleteAgentTool(SharedSystemId);

        Assert.IsFalse(MCPConfigurationAgent.GetBySystemId(SharedSystemId), 'Agent tool was not deleted');
        Assert.IsTrue(MCPConfigurationTool.GetBySystemId(SharedSystemId), 'API tool with the same SystemId was deleted');
    end;

    [Test]
    procedure TestSavedAgentSelectionFollowsAvailability()
    var
        MCPConfiguration: Record "MCP Configuration";
        MCPConfigurationAgent: Record "MCP Configuration Agent";
        MCPConfigCard: TestPage "MCP Config Card";
        MCPConfigList: TestPage "MCP Config List";
        AgentId: Guid;
        ConfigId: Guid;
        AgentToolsAvailable: Boolean;
    begin
        // [GIVEN] A saved Agent Tools opt-in with one agent that can no longer be resolved
        ConfigId := CreateMCPConfig(false, false, true, false);
        MCPConfig.EnableAPITools(ConfigId, false);
        MCPConfig.EnableDataQueryTools(ConfigId, false);
        MCPConfig.EnableAgents(ConfigId, true);
        AgentId := CreateGuid();
        InsertConfigurationAgent(ConfigId, AgentId, 'Configured agent');
        MCPConfiguration.GetBySystemId(ConfigId);
        AgentToolsAvailable := MCPConfigTestLibrary.AreAgentToolsAvailable();

        // [WHEN] The saved configuration is viewed in the list and on the card
        MCPConfigList.OpenView();
        MCPConfigList.GoToRecord(MCPConfiguration);
        Assert.AreEqual(AgentToolsAvailable, MCPConfigList.AgentTools.Visible(), 'Agent Tools column should follow platform availability');
        if AgentToolsAvailable then
            Assert.IsTrue(MCPConfigList.AgentTools.AsBoolean(), 'Agent Tools column should show the saved opt-in');
        MCPConfigList.Close();
        MCPConfigCard.OpenEdit();
        MCPConfigCard.GoToRecord(MCPConfiguration);

        // [THEN] Only effectively active agent tools are shown
        Assert.AreEqual(AgentToolsAvailable, MCPConfigCard.AgentList.Visible(), 'Available Agents should follow effective activation');
        if AgentToolsAvailable then begin
            Assert.IsTrue(MCPConfigCard.AgentList.First(), 'The configured agent is not listed');
            Assert.AreEqual('Configured agent', MCPConfigCard.AgentList."Agent Name".Value, 'Agent name mismatch');
            Assert.AreEqual('', MCPConfigCard.AgentList.Description.Value, 'An unresolved agent should have no description');
            AssertAgentSystemTools(MCPConfigCard);
        end else
            Assert.IsFalse(MCPConfigCard.SystemToolList.First(), 'Unavailable agent tools must not appear in Active System Tools');

        // [THEN] Availability never clears the opt-in or changes the saved selection
        MCPConfiguration.GetBySystemId(ConfigId);
        Assert.IsTrue(MCPConfiguration.EnableAgents, 'The saved Agent Tools opt-in was cleared');
        AssertConfigurationAgentCount(ConfigId, 1);
        MCPConfigurationAgent.Get(ConfigId, AgentId);
        MCPConfigurationAgent.TestField("Agent Name", 'Configured agent');
    end;

    #endregion

    #region Tools

    [Test]
    procedure TestCreateAPITool()
    var
        MCPConfigurationTool: Record "MCP Configuration Tool";
        ConfigId: Guid;
        ToolId: Guid;
    begin
        // [GIVEN] Configuration is created
        ConfigId := CreateMCPConfig(false, true, true, false);

        // [WHEN] Create API tool is called
        ToolId := MCPConfig.CreateAPITool(ConfigId, Page::"Mock API");

        // [THEN] API tool is created
        MCPConfigurationTool.GetBySystemId(ToolId);
        Assert.AreEqual(ConfigId, MCPConfigurationTool.ID, 'ConfigId mismatch');
        Assert.AreEqual(Page::"Mock API", MCPConfigurationTool."Object Id", 'PageId mismatch');
        Assert.AreEqual(MCPConfigurationTool."Object Type"::Page, MCPConfigurationTool."Object Type", 'Object Type mismatch');
        Assert.AreEqual(MCPConfigurationTool."Allow Read", true, 'Allow Read mismatch');
        Assert.AreEqual(MCPConfigurationTool."Allow Create", false, 'Allow Create mismatch');
        Assert.AreEqual(MCPConfigurationTool."Allow Modify", false, 'Allow Modify mismatch');
        Assert.AreEqual(MCPConfigurationTool."Allow Delete", false, 'Allow Delete mismatch');
        Assert.AreEqual(MCPConfigurationTool."Allow Bound Actions", false, 'Allow Bound Actions mismatch');
    end;

    [Test]
    procedure TestCreateInvalidAPITool()
    var
        ConfigId: Guid;
    begin
        // [GIVEN] Configuration is created
        ConfigId := CreateMCPConfig(false, false, true, false);

        // [WHEN] Create API tool is called with non API page
        asserterror MCPConfig.CreateAPITool(ConfigId, Page::"Mock Card");

        // [THEN] Error message is returned
        Assert.ExpectedError('Only API pages are supported.');
    end;

    [Test]
    procedure TestDeleteAPITool()
    var
        MCPConfigurationTool: Record "MCP Configuration Tool";
        ConfigId: Guid;
        APIToolId: Guid;
    begin
        ConfigId := CreateMCPConfig(false, false, true, false);
        APIToolId := CreateMCPConfigTool(ConfigId);

        MCPConfig.DeleteAPITool(APIToolId);

        Assert.IsFalse(MCPConfigurationTool.GetBySystemId(APIToolId), 'API tool was not deleted');
    end;

    [Test]
    procedure TestCreateAPIToolSetsAPIVersion()
    var
        MCPConfigurationTool: Record "MCP Configuration Tool";
        ConfigId: Guid;
        ToolId: Guid;
    begin
        // [GIVEN] Configuration is created
        ConfigId := CreateMCPConfig(false, true, true, false);

        // [WHEN] Create API tool is called with a multi-version API page
        ToolId := MCPConfig.CreateAPITool(ConfigId, Page::"Mock API Multi Version");

        // [THEN] API tool is created with the highest API version
        MCPConfigurationTool.GetBySystemId(ToolId);
        Assert.AreEqual('v2.0', MCPConfigurationTool."API Version", 'API Version should be the highest version');
    end;

    [Test]
    procedure TestGetHighestAPIVersionSingleVersion()
    var
        HighestVersion: Text[30];
    begin
        // [GIVEN] An API page with a single API version
        // [WHEN] GetHighestAPIVersion is called
        HighestVersion := MCPConfigTestLibrary.GetHighestAPIPageVersion(Page::"Mock API");

        // [THEN] The single version is returned
        Assert.AreEqual('v0.1', HighestVersion, 'Should return the single version');
    end;

    [Test]
    procedure TestGetHighestAPIVersionMultipleVersions()
    var
        HighestVersion: Text[30];
    begin
        // [GIVEN] An API page with multiple API versions (v1.0,v2.0,beta)
        // [WHEN] GetHighestAPIVersion is called
        HighestVersion := MCPConfigTestLibrary.GetHighestAPIPageVersion(Page::"Mock API Multi Version");

        // [THEN] The highest version is returned
        Assert.AreEqual('v2.0', HighestVersion, 'Should return v2.0 as highest version');
    end;

    [Test]
    procedure TestAllowRead()
    var
        MCPConfigurationTool: Record "MCP Configuration Tool";
        ToolId: Guid;
    begin
        // [GIVEN] Configuration tool is created
        ToolId := CreateMCPConfigTool(CreateMCPConfig(false, false, true, false));

        // [WHEN] Allow Read is set to false
        MCPConfig.AllowRead(ToolId, false);

        // [THEN] Allow Read is false
        MCPConfigurationTool.GetBySystemId(ToolId);
        Assert.IsFalse(MCPConfigurationTool."Allow Read", 'Allow Read is not false');
    end;

    [Test]
    procedure TestAllowCreate()
    var
        MCPConfigurationTool: Record "MCP Configuration Tool";
        ToolId: Guid;
    begin
        // [GIVEN] Configuration tool is created
        ToolId := CreateMCPConfigTool(CreateMCPConfig(false, false, true, false));

        // [WHEN] Allow Create is set to true
        MCPConfig.AllowCreate(ToolId, true);

        // [THEN] Allow Create is true
        MCPConfigurationTool.GetBySystemId(ToolId);
        Assert.IsTrue(MCPConfigurationTool."Allow Create", 'Allow Create is not true');
    end;

    [Test]
    procedure TestAllowModify()
    var
        MCPConfigurationTool: Record "MCP Configuration Tool";
        ToolId: Guid;
    begin
        // [GIVEN] Configuration tool is created
        ToolId := CreateMCPConfigTool(CreateMCPConfig(false, false, true, false));

        // [WHEN] Allow Modify is set to true
        MCPConfig.AllowModify(ToolId, true);

        // [THEN] Allow Modify is true
        MCPConfigurationTool.GetBySystemId(ToolId);
        Assert.IsTrue(MCPConfigurationTool."Allow Modify", 'Allow Modify is not true');
    end;

    [Test]
    procedure TestAllowDelete()
    var
        MCPConfigurationTool: Record "MCP Configuration Tool";
        ToolId: Guid;
    begin
        // [GIVEN] Configuration tool is created
        ToolId := CreateMCPConfigTool(CreateMCPConfig(false, false, true, false));

        // [WHEN] Allow Delete is set to true
        MCPConfig.AllowDelete(ToolId, true);

        // [THEN] Allow Delete is true
        MCPConfigurationTool.GetBySystemId(ToolId);
        Assert.IsTrue(MCPConfigurationTool."Allow Delete", 'Allow Delete is not true');
    end;

    [Test]
    procedure TestAllowActions()
    var
        MCPConfigurationTool: Record "MCP Configuration Tool";
        ToolId: Guid;
    begin
        // [GIVEN] Configuration tool is created
        ToolId := CreateMCPConfigTool(CreateMCPConfig(false, false, true, false));

        // [WHEN] Allow Actions is set to true
        MCPConfig.AllowActions(ToolId, true);

        // [THEN] Allow Bound Actions is true
        MCPConfigurationTool.GetBySystemId(ToolId);
        Assert.IsTrue(MCPConfigurationTool."Allow Bound Actions", 'Allow Bound Actions is not true');
    end;

    [Test]
    [HandlerFunctions('LookupAPIObjectsOKHandler')]
    procedure TestLookupAPIObjects()
    begin
        // [GIVEN] No preselected object
        // [WHEN] The unified API lookup (pages + queries) is opened and an object is selected
        // [THEN] A selection is returned
        Assert.IsTrue(MCPConfigTestLibrary.LookupAPIObjects(), 'The lookup did not return a selection');
    end;

    [Test]
    [HandlerFunctions('AddToolsByAPIGroupOKHandler')]
    procedure TestAddToolsByAPIGroup()
    var
        MCPConfigurationTool: Record "MCP Configuration Tool";
        ConfigId: Guid;
    begin
        // [GIVEN] Configuration is created
        ConfigId := CreateMCPConfig(false, false, true, false);

        // [WHEN] Tools are added by API group
        MCPConfigTestLibrary.AddToolsByAPIGroup(ConfigId);

        // [THEN] Page tool is added successfully
        MCPConfigurationTool.Get(ConfigId, MCPConfigurationTool."Object Type"::Page, Page::"Mock API");
        Assert.IsTrue(MCPConfigurationTool."Allow Read", 'Allow Read is not true');
        Assert.IsFalse(MCPConfigurationTool."Allow Create", 'Allow Create is not true');
        Assert.IsFalse(MCPConfigurationTool."Allow Modify", 'Allow Modify is not true');
        Assert.IsFalse(MCPConfigurationTool."Allow Delete", 'Allow Delete is not true');
        Assert.IsFalse(MCPConfigurationTool."Allow Bound Actions", 'Allow Bound Actions is not true');

        // [THEN] Query tool is added successfully
        MCPConfigurationTool.Get(ConfigId, MCPConfigurationTool."Object Type"::Query, Query::"Mock API Query");
        Assert.IsTrue(MCPConfigurationTool."Allow Read", 'Allow Read is not true for query');
    end;

    [Test]
    procedure TestAddStandardAPITools()
    var
        MCPConfigurationTool: Record "MCP Configuration Tool";
        ConfigId: Guid;
    begin
        // [GIVEN] Configuration is created
        ConfigId := CreateMCPConfig(false, false, true, false);

        // [WHEN] Standard API tools are added
        MCPConfigTestLibrary.AddStandardAPITools(ConfigId);

        // [THEN] Standard API page tools are added successfully
        MCPConfigurationTool.Get(ConfigId, MCPConfigurationTool."Object Type"::Page, Page::"Mock APIV2");
        Assert.IsTrue(MCPConfigurationTool."Allow Read", 'Allow Read is not true');
        Assert.IsFalse(MCPConfigurationTool."Allow Create", 'Allow Create is not true');
        Assert.IsFalse(MCPConfigurationTool."Allow Modify", 'Allow Modify is not true');
        Assert.IsFalse(MCPConfigurationTool."Allow Delete", 'Allow Delete is not true');
        Assert.IsFalse(MCPConfigurationTool."Allow Bound Actions", 'Allow Bound Actions is not true');

        // [THEN] Standard API query tools are added successfully
        MCPConfigurationTool.Get(ConfigId, MCPConfigurationTool."Object Type"::Query, Query::"Mock APIV2 Query");
        Assert.IsTrue(MCPConfigurationTool."Allow Read", 'Allow Read is not true for query');
    end;

    [Test]
    [HandlerFunctions('LookupAPIPublisherOKHandler')]
    procedure TestLookupAPIPublisher()
    var
        APIPublisher: Text;
        APIGroup: Text;
    begin
        // [GIVEN] No preselected API publisher and group

        // [WHEN] Lookup API publisher is called and a publisher group duo is selected
        MCPConfigTestLibrary.LookupAPIPublisher(APIPublisher, APIGroup);

        // [THEN] Correct API publisher and group are selected
        Assert.AreEqual('mock', APIPublisher, 'APIPublisher mismatch');
        Assert.AreEqual('mcp', APIGroup, 'APIGroup mismatch');
    end;

    [Test]
    [HandlerFunctions('LookupAPIPublisherOKHandler')]
    procedure TestLookupAPIGroup()
    var
        APIPublisher: Text;
        APIGroup: Text;
    begin
        // [GIVEN] API publisher is preselected
        APIPublisher := 'mock';

        // [WHEN] Lookup API publisher is called and a publisher group duo is selected
        MCPConfigTestLibrary.LookupAPIGroup(APIPublisher, APIGroup);

        // [THEN] Correct API publisher and group are selected
        Assert.AreEqual('mock', APIPublisher, 'APIPublisher mismatch');
        Assert.AreEqual('mcp', APIGroup, 'APIGroup mismatch');
    end;

    [Test]
    procedure TestDisableCreateUpdateDeleteToolsDisablesAllowCreate()
    var
        MCPConfigurationTool: Record "MCP Configuration Tool";
        ConfigId: Guid;
        ToolId: Guid;
    begin
        // [GIVEN] Configuration and tool is created
        ConfigId := CreateMCPConfig(false, false, true, false);
        ToolId := CreateMCPConfigTool(ConfigId);
        Commit();

        // [GIVEN] Create, update and delete tools are enabled
        MCPConfig.AllowCreate(ToolId, true);
        MCPConfig.AllowModify(ToolId, true);
        MCPConfig.AllowDelete(ToolId, true);
        MCPConfig.AllowActions(ToolId, true);

        // [WHEN] Disable create, update and delete tools is called
        MCPConfig.AllowCreateUpdateDeleteTools(ConfigId, false);

        // [THEN] Allow create, modify, delete and bound actions are set to false
        MCPConfigurationTool.GetBySystemId(ToolId);
        Assert.IsFalse(MCPConfigurationTool."Allow Create", 'Allow Create is not false');
        Assert.IsFalse(MCPConfigurationTool."Allow Modify", 'Allow Modify is not false');
        Assert.IsFalse(MCPConfigurationTool."Allow Delete", 'Allow Delete is not false');
        Assert.IsFalse(MCPConfigurationTool."Allow Bound Actions", 'Allow Bound Actions is not false');
    end;

    [Test]
    procedure TestCreateQueryAPITool()
    var
        MCPConfigurationTool: Record "MCP Configuration Tool";
        ConfigId: Guid;
        ToolId: Guid;
    begin
        // [GIVEN] Configuration is created
        ConfigId := CreateMCPConfig(false, true, true, false);

        // [WHEN] Create query API tool is called
        ToolId := MCPConfig.CreateQueryAPITool(ConfigId, Query::"Mock API Query");

        // [THEN] Query API tool is created with correct defaults
        MCPConfigurationTool.GetBySystemId(ToolId);
        Assert.AreEqual(ConfigId, MCPConfigurationTool.ID, 'ConfigId mismatch');
        Assert.AreEqual(Query::"Mock API Query", MCPConfigurationTool."Object Id", 'QueryId mismatch');
        Assert.AreEqual(MCPConfigurationTool."Object Type"::Query, MCPConfigurationTool."Object Type", 'Object Type mismatch');
        Assert.IsTrue(MCPConfigurationTool."Allow Read", 'Allow Read should be true');
        Assert.IsFalse(MCPConfigurationTool."Allow Create", 'Allow Create should be false');
        Assert.IsFalse(MCPConfigurationTool."Allow Modify", 'Allow Modify should be false');
        Assert.IsFalse(MCPConfigurationTool."Allow Delete", 'Allow Delete should be false');
        Assert.IsFalse(MCPConfigurationTool."Allow Bound Actions", 'Allow Bound Actions should be false');
        Assert.AreEqual('v1.0', MCPConfigurationTool."API Version", 'API Version mismatch');
    end;

    [Test]
    procedure TestCreateInvalidQueryAPITool()
    var
        ConfigId: Guid;
    begin
        // [GIVEN] Configuration is created
        ConfigId := CreateMCPConfig(false, false, true, false);

        // [WHEN] Create query API tool is called with a non-existent query
        asserterror MCPConfig.CreateQueryAPITool(ConfigId, -1);

        // [THEN] Error message is returned
        Assert.ExpectedError('Query not found.');
    end;

    [Test]
    procedure TestQueryToolDoesNotAllowCreate()
    var
        MCPConfigurationTool: Record "MCP Configuration Tool";
        ConfigId: Guid;
        ToolId: Guid;
    begin
        // [GIVEN] Configuration and query tool is created
        ConfigId := CreateMCPConfig(false, false, true, false);
        ToolId := CreateMCPQueryConfigTool(ConfigId);
        Commit();

        // [WHEN] AllowCreate is called on a query tool
        MCPConfig.AllowCreate(ToolId, true);

        // [THEN] Allow Create remains false (not applicable for query tools)
        MCPConfigurationTool.GetBySystemId(ToolId);
        Assert.IsFalse(MCPConfigurationTool."Allow Create", 'Allow Create should remain false for query tools');
    end;

    [Test]
    procedure TestQueryToolDoesNotAllowModify()
    var
        MCPConfigurationTool: Record "MCP Configuration Tool";
        ConfigId: Guid;
        ToolId: Guid;
    begin
        // [GIVEN] Configuration and query tool is created
        ConfigId := CreateMCPConfig(false, false, true, false);
        ToolId := CreateMCPQueryConfigTool(ConfigId);
        Commit();

        // [WHEN] AllowModify is called on a query tool
        MCPConfig.AllowModify(ToolId, true);

        // [THEN] Allow Modify remains false (not applicable for query tools)
        MCPConfigurationTool.GetBySystemId(ToolId);
        Assert.IsFalse(MCPConfigurationTool."Allow Modify", 'Allow Modify should remain false for query tools');
    end;

    [Test]
    procedure TestQueryToolDoesNotAllowDelete()
    var
        MCPConfigurationTool: Record "MCP Configuration Tool";
        ConfigId: Guid;
        ToolId: Guid;
    begin
        // [GIVEN] Configuration and query tool is created
        ConfigId := CreateMCPConfig(false, false, true, false);
        ToolId := CreateMCPQueryConfigTool(ConfigId);
        Commit();

        // [WHEN] AllowDelete is called on a query tool
        MCPConfig.AllowDelete(ToolId, true);

        // [THEN] Allow Delete remains false (not applicable for query tools)
        MCPConfigurationTool.GetBySystemId(ToolId);
        Assert.IsFalse(MCPConfigurationTool."Allow Delete", 'Allow Delete should remain false for query tools');
    end;

    [Test]
    procedure TestQueryToolDoesNotAllowActions()
    var
        MCPConfigurationTool: Record "MCP Configuration Tool";
        ConfigId: Guid;
        ToolId: Guid;
    begin
        // [GIVEN] Configuration and query tool is created
        ConfigId := CreateMCPConfig(false, false, true, false);
        ToolId := CreateMCPQueryConfigTool(ConfigId);
        Commit();

        // [WHEN] AllowActions is called on a query tool
        MCPConfig.AllowActions(ToolId, true);

        // [THEN] Allow Bound Actions remains false (not applicable for query tools)
        MCPConfigurationTool.GetBySystemId(ToolId);
        Assert.IsFalse(MCPConfigurationTool."Allow Bound Actions", 'Allow Bound Actions should remain false for query tools');
    end;

    [Test]
    procedure TestCodeunitToolDoesNotAllowRead()
    var
        MCPConfigurationTool: Record "MCP Configuration Tool";
        ConfigId: Guid;
        ToolId: Guid;
    begin
        // [GIVEN] Configuration and codeunit tool is created
        ConfigId := CreateMCPConfig(false, false, true, false);
        ToolId := CreateMCPCodeunitConfigTool(ConfigId);
        Commit();

        // [WHEN] AllowRead is called on a codeunit tool
        MCPConfig.AllowRead(ToolId, true);

        // [THEN] Allow Read remains false (not applicable for codeunit tools)
        MCPConfigurationTool.GetBySystemId(ToolId);
        Assert.IsFalse(MCPConfigurationTool."Allow Read", 'Allow Read should remain false for codeunit tools');
    end;

    [Test]
    procedure TestCodeunitToolDoesNotAllowCreate()
    var
        MCPConfigurationTool: Record "MCP Configuration Tool";
        ConfigId: Guid;
        ToolId: Guid;
    begin
        // [GIVEN] Configuration and codeunit tool is created
        ConfigId := CreateMCPConfig(false, false, true, false);
        ToolId := CreateMCPCodeunitConfigTool(ConfigId);
        Commit();

        // [WHEN] AllowCreate is called on a codeunit tool
        MCPConfig.AllowCreate(ToolId, true);

        // [THEN] Allow Create remains false (not applicable for codeunit tools)
        MCPConfigurationTool.GetBySystemId(ToolId);
        Assert.IsFalse(MCPConfigurationTool."Allow Create", 'Allow Create should remain false for codeunit tools');
    end;

    [Test]
    procedure TestCodeunitToolDoesNotAllowModify()
    var
        MCPConfigurationTool: Record "MCP Configuration Tool";
        ConfigId: Guid;
        ToolId: Guid;
    begin
        // [GIVEN] Configuration and codeunit tool is created
        ConfigId := CreateMCPConfig(false, false, true, false);
        ToolId := CreateMCPCodeunitConfigTool(ConfigId);
        Commit();

        // [WHEN] AllowModify is called on a codeunit tool
        MCPConfig.AllowModify(ToolId, true);

        // [THEN] Allow Modify remains false (not applicable for codeunit tools)
        MCPConfigurationTool.GetBySystemId(ToolId);
        Assert.IsFalse(MCPConfigurationTool."Allow Modify", 'Allow Modify should remain false for codeunit tools');
    end;

    [Test]
    procedure TestCodeunitToolDoesNotAllowDelete()
    var
        MCPConfigurationTool: Record "MCP Configuration Tool";
        ConfigId: Guid;
        ToolId: Guid;
    begin
        // [GIVEN] Configuration and codeunit tool is created
        ConfigId := CreateMCPConfig(false, false, true, false);
        ToolId := CreateMCPCodeunitConfigTool(ConfigId);
        Commit();

        // [WHEN] AllowDelete is called on a codeunit tool
        MCPConfig.AllowDelete(ToolId, true);

        // [THEN] Allow Delete remains false (not applicable for codeunit tools)
        MCPConfigurationTool.GetBySystemId(ToolId);
        Assert.IsFalse(MCPConfigurationTool."Allow Delete", 'Allow Delete should remain false for codeunit tools');
    end;

    [Test]
    procedure TestCodeunitToolAllowsActions()
    var
        MCPConfigurationTool: Record "MCP Configuration Tool";
        ConfigId: Guid;
        ToolId: Guid;
    begin
        // [GIVEN] Configuration and codeunit tool is created
        ConfigId := CreateMCPConfig(false, false, true, false);
        ToolId := CreateMCPCodeunitConfigTool(ConfigId);
        Commit();

        // [WHEN] AllowActions is called on a codeunit tool
        MCPConfig.AllowActions(ToolId, true);

        // [THEN] Allow Bound Actions is true (applicable for codeunit tools)
        MCPConfigurationTool.GetBySystemId(ToolId);
        Assert.IsTrue(MCPConfigurationTool."Allow Bound Actions", 'Allow Bound Actions should be true for codeunit tools');
    end;

    #endregion

    #region Warnings

    [Test]
    procedure TestEmptyConfigurationWarningRespectsReadOnlyDiscovery()
    var
        ConfigId: Guid;
    begin
        ConfigId := CreateMCPConfig(false, true, true, false);
        AssertEmptyConfigurationWarning(ConfigId, 1);

        MCPConfig.EnableDiscoverReadOnlyObjects(ConfigId, true);
        AssertEmptyConfigurationWarning(ConfigId, 0);

        MCPConfig.EnableDynamicToolMode(ConfigId, false);
        AssertEmptyConfigurationWarning(ConfigId, 1);
    end;

    [Test]
    procedure TestEmptyConfigurationWarningIgnoresDisabledAPITools()
    var
        ConfigId: Guid;
    begin
        ConfigId := CreateMCPConfig(false, false, true, false);
        CreateMCPConfigTool(ConfigId);
        MCPConfig.EnableAPITools(ConfigId, false);

        AssertEmptyConfigurationWarning(ConfigId, 1);
    end;

    [Test]
    procedure TestNoEmptyConfigurationWarningForConfiguredAPITools()
    var
        ConfigId: Guid;
        OtherConfigId: Guid;
        ToolId: Guid;
    begin
        ConfigId := CreateMCPConfig(false, false, false, false);
        OtherConfigId := CreateMCPConfig(false, false, false, false);
        CreateMCPConfigTool(OtherConfigId);
        AssertEmptyConfigurationWarning(ConfigId, 1);

        ToolId := CreateMCPConfigTool(ConfigId);
        MCPConfig.AllowRead(ToolId, false);
        AssertEmptyConfigurationWarning(ConfigId, 0);
    end;

    [Test]
    procedure TestEmptyConfigurationWarningRespectsDataQueryTools()
    var
        ConfigId: Guid;
    begin
        ConfigId := CreateMCPConfig(false, false, false, false);
        MCPConfig.EnableAPITools(ConfigId, false);
        AssertEmptyConfigurationWarning(ConfigId, 1);

        MCPConfig.EnableDataQueryTools(ConfigId, true);
        AssertEmptyConfigurationWarning(ConfigId, 0);

        MCPConfig.EnableDataQueryTools(ConfigId, false);
        AssertEmptyConfigurationWarning(ConfigId, 1);
    end;

    [Test]
    procedure TestNoEmptyConfigurationWarningForConfiguredAgents()
    var
        ConfigId: Guid;
        OtherConfigId: Guid;
        AgentId: Guid;
    begin
        ConfigId := CreateMCPConfig(false, false, false, false);
        MCPConfig.EnableAPITools(ConfigId, false);
        MCPConfig.EnableAgents(ConfigId, true);
        OtherConfigId := CreateMCPConfig(false, false, false, false);
        AgentId := CreateGuid();
        InsertConfigurationAgent(OtherConfigId, AgentId, 'Configured agent');
        AssertEmptyConfigurationWarning(ConfigId, 1);

        InsertConfigurationAgent(ConfigId, AgentId, 'Configured agent');
        AssertEmptyConfigurationWarning(ConfigId, 0);

        MCPConfig.EnableAgents(ConfigId, false);
        AssertEmptyConfigurationWarning(ConfigId, 1);
    end;

    [Test]
    procedure TestEmptyConfigurationWarningRespectsPageTools()
    var
        MCPConfiguration: Record "MCP Configuration";
        ConfigId: Guid;
    begin
        // [FEATURE] [MCP] [Page Tools]
        // [SCENARIO] Only available, enabled Page Tools suppress the empty-configuration warning.
        // [GIVEN] A configuration without any usable tools
        ConfigId := CreateMCPConfig(false, false, false, false);
        MCPConfig.EnableAPITools(ConfigId, false);

        // [WHEN] The Page Tools opt-in is saved
        MCPConfig.EnablePageTools(ConfigId, true);

        // [THEN] The warning follows availability without clearing the saved opt-in
        if MCPConfigTestLibrary.ArePageToolsAvailable() then
            AssertEmptyConfigurationWarning(ConfigId, 0)
        else
            AssertEmptyConfigurationWarning(ConfigId, 1);
        MCPConfiguration.GetBySystemId(ConfigId);
        Assert.IsTrue(MCPConfiguration.EnablePageTools, 'Checking warnings should preserve the Page Tools opt-in');
    end;

    [Test]
    procedure TestEmptyConfigurationWarningWhenPageToolsDisabled()
    var
        ConfigId: Guid;
    begin
        // [FEATURE] [MCP] [Page Tools]
        // [SCENARIO] Disabling the only tool family leaves an empty configuration.
        // [GIVEN] A configuration with only Page Tools enabled
        ConfigId := CreateMCPConfig(false, false, false, false);
        MCPConfig.EnableAPITools(ConfigId, false);
        MCPConfig.EnablePageTools(ConfigId, true);

        // [WHEN] Page Tools are disabled
        MCPConfig.EnablePageTools(ConfigId, false);

        // [THEN] The empty-configuration warning is present
        AssertEmptyConfigurationWarning(ConfigId, 1);
    end;

    [Test]
    procedure TestActivatePageOnlyConfigurationWithoutChatConsent()
    var
        MCPConfiguration: Record "MCP Configuration";
        PrivacyNotice: Codeunit "Privacy Notice";
        SystemPrivacyNoticeReg: Codeunit "System Privacy Notice Reg.";
        MCPConfigCard: TestPage "MCP Config Card";
        ConfigId: Guid;
    begin
        // [FEATURE] [MCP] [Page Tools]
        // [SCENARIO] Available Page Tools allow configuration activation without Chat consent.
        // [GIVEN] A page-only configuration with Azure OpenAI allowed but Chat and its notices disabled
        SetChatCapabilityStatus(Enum::"Copilot Status"::Inactive);
        PrivacyNotice.SetApprovalState(SystemPrivacyNoticeReg.GetMicrosoftCopilotID(), Enum::"Privacy Notice Approval State"::Disagreed);
        PrivacyNotice.SetApprovalState(SystemPrivacyNoticeReg.GetMicrosoftLearnID(), Enum::"Privacy Notice Approval State"::Disagreed);
        PrivacyNotice.SetApprovalState(AzureOpenAITxt, Enum::"Privacy Notice Approval State"::Agreed);
        ConfigId := CreateMCPConfig(false, false, false, false);
        MCPConfig.EnableAPITools(ConfigId, false);
        MCPConfig.EnablePageTools(ConfigId, true);
        if not MCPConfigTestLibrary.ArePageToolsAvailable() then begin
            // [THEN] Unavailable Page Tools leave the configuration empty
            AssertEmptyConfigurationWarning(ConfigId, 1);
            exit;
        end;
        MCPConfiguration.GetBySystemId(ConfigId);
        MCPConfigCard.OpenEdit();
        MCPConfigCard.GoToRecord(MCPConfiguration);

        // [WHEN] The configuration is activated from its card
        MCPConfigCard.Active.SetValue(true);
        MCPConfigCard.Close();

        // [THEN] The configuration is active without requiring Chat consent
        MCPConfiguration.GetBySystemId(ConfigId);
        Assert.IsTrue(MCPConfiguration.Active, 'A page-only configuration should activate without Chat activation or additional privacy notices.');
    end;

    [Test]
    procedure TestPageToolsWarnWhenAzureOpenAIDisagreed()
    var
        TempMCPConfigWarning: Record "MCP Config Warning";
        PrivacyNotice: Codeunit "Privacy Notice";
        ConfigId: Guid;
    begin
        // [FEATURE] [MCP] [Page Tools]
        // [SCENARIO] Page Tools warn only when Azure OpenAI access is explicitly disallowed.
        // [GIVEN] Page Tools are enabled and Azure OpenAI access is disallowed
        PrivacyNotice.SetApprovalState(AzureOpenAITxt, Enum::"Privacy Notice Approval State"::Disagreed);
        ConfigId := CreateMCPConfig(false, false, false, false);
        MCPConfig.EnablePageTools(ConfigId, true);

        // [WHEN] Configuration warnings are checked
        MCPConfig.FindWarningsForConfiguration(ConfigId, TempMCPConfigWarning);
        // [THEN] A prerequisite warning is present independently of tool availability
        TempMCPConfigWarning.SetRange("Warning Type", TempMCPConfigWarning."Warning Type"::"Prerequisite Not Met");
        Assert.RecordCount(TempMCPConfigWarning, 1);
    end;

    [Test]
    procedure TestPageToolsAllowAgreedAzureOpenAINotice()
    var
        TempMCPConfigWarning: Record "MCP Config Warning";
        PrivacyNotice: Codeunit "Privacy Notice";
        ConfigId: Guid;
    begin
        // [FEATURE] [MCP] [Page Tools]
        // [SCENARIO] Allowed Azure OpenAI access does not produce a Page Tools prerequisite warning.
        // [GIVEN] Page Tools are enabled and Azure OpenAI access is allowed
        PrivacyNotice.SetApprovalState(AzureOpenAITxt, Enum::"Privacy Notice Approval State"::Agreed);
        ConfigId := CreateMCPConfig(false, false, false, false);
        MCPConfig.EnablePageTools(ConfigId, true);

        // [WHEN] Configuration warnings are checked
        MCPConfig.FindWarningsForConfiguration(ConfigId, TempMCPConfigWarning);

        // [THEN] The prerequisite warning is absent
        TempMCPConfigWarning.SetRange("Warning Type", TempMCPConfigWarning."Warning Type"::"Prerequisite Not Met");
        Assert.RecordCount(TempMCPConfigWarning, 0);
    end;

    [Test]
    procedure TestPageToolsAllowUnsetAzureOpenAINotice()
    var
        TempMCPConfigWarning: Record "MCP Config Warning";
        PrivacyNotice: Codeunit "Privacy Notice";
        ConfigId: Guid;
    begin
        // [FEATURE] [MCP] [Page Tools]
        // [SCENARIO] An unset Azure OpenAI notice does not produce a Page Tools prerequisite warning.
        // [GIVEN] Page Tools are enabled and the Azure OpenAI notice is unset
        PrivacyNotice.SetApprovalState(AzureOpenAITxt, Enum::"Privacy Notice Approval State"::"Not set");
        ConfigId := CreateMCPConfig(false, false, false, false);
        MCPConfig.EnablePageTools(ConfigId, true);

        // [WHEN] Configuration warnings are checked
        MCPConfig.FindWarningsForConfiguration(ConfigId, TempMCPConfigWarning);
        // [THEN] No prerequisite warning is present
        TempMCPConfigWarning.SetRange("Warning Type", TempMCPConfigWarning."Warning Type"::"Prerequisite Not Met");
        Assert.RecordCount(TempMCPConfigWarning, 0);
    end;

    [Test]
    procedure TestPageToolsAllowMissingAzureOpenAINotice()
    var
        PrivacyNotice: Record "Privacy Notice";
        TempMCPConfigWarning: Record "MCP Config Warning";
        ConfigId: Guid;
    begin
        // [FEATURE] [MCP] [Page Tools]
        // [SCENARIO] A missing Azure OpenAI notice does not produce a Page Tools prerequisite warning.
        // [GIVEN] Page Tools are enabled and the Azure OpenAI notice does not exist
        if PrivacyNotice.Get(AzureOpenAITxt) then
            PrivacyNotice.Delete(true);
        ConfigId := CreateMCPConfig(false, false, false, false);
        MCPConfig.EnablePageTools(ConfigId, true);

        // [WHEN] Configuration warnings are checked
        MCPConfig.FindWarningsForConfiguration(ConfigId, TempMCPConfigWarning);
        // [THEN] No prerequisite warning is present
        TempMCPConfigWarning.SetRange("Warning Type", TempMCPConfigWarning."Warning Type"::"Prerequisite Not Met");
        Assert.RecordCount(TempMCPConfigWarning, 0);
    end;

    [Test]
    procedure TestDisabledPageToolsIgnoreAzureOpenAIDisagreement()
    var
        TempMCPConfigWarning: Record "MCP Config Warning";
        PrivacyNotice: Codeunit "Privacy Notice";
        ConfigId: Guid;
    begin
        // [FEATURE] [MCP] [Page Tools]
        // [SCENARIO] Disabled Page Tools do not warn about disallowed Azure OpenAI access.
        // [GIVEN] Page Tools are disabled and Azure OpenAI access is disallowed
        PrivacyNotice.SetApprovalState(AzureOpenAITxt, Enum::"Privacy Notice Approval State"::Disagreed);
        ConfigId := CreateMCPConfig(false, false, false, false);

        // [WHEN] Configuration warnings are checked
        MCPConfig.FindWarningsForConfiguration(ConfigId, TempMCPConfigWarning);
        // [THEN] No Page Tools prerequisite warning is present
        TempMCPConfigWarning.SetRange("Warning Type", TempMCPConfigWarning."Warning Type"::"Prerequisite Not Met");
        Assert.RecordCount(TempMCPConfigWarning, 0);
    end;

    [Test]
    procedure TestNoEmptyConfigurationWarningForSystemDefault()
    var
        MCPConfiguration: Record "MCP Configuration";
    begin
        EnsureSystemDefaultExists();
        MCPConfiguration.Get('');

        AssertEmptyConfigurationWarning(MCPConfiguration.SystemId, 0);
    end;

    [Test]
    [HandlerFunctions('EmptyConfigurationCardHandler')]
    procedure TestEmptyConfigurationRecommendedActionDoesNotGrantAccess()
    var
        MCPConfiguration: Record "MCP Configuration";
        TempMCPConfigWarning: Record "MCP Config Warning";
        ConfigId: Guid;
    begin
        ConfigId := CreateMCPConfig(false, true, false, false);
        MCPConfiguration.GetBySystemId(ConfigId);
        ExpectedConfigurationName := MCPConfiguration.Name;
        MCPConfig.FindWarningsForConfiguration(ConfigId, TempMCPConfigWarning);
#pragma warning disable AA0210
        TempMCPConfigWarning.SetRange("Warning Type", TempMCPConfigWarning."Warning Type"::"Empty Configuration");
#pragma warning restore AA0210
        TempMCPConfigWarning.FindFirst();

        MCPConfig.ApplyRecommendedAction(TempMCPConfigWarning);

        Assert.RecordCount(TempMCPConfigWarning, 1);
        AssertEmptyConfigurationWarning(ConfigId, 1);
    end;

    [Test]
    [HandlerFunctions('EmptyConfigurationWarningListHandler')]
    procedure TestValidateEmptyConfigurationShowsWarning()
    var
        MCPConfiguration: Record "MCP Configuration";
        MCPConfigCard: TestPage "MCP Config Card";
        ConfigId: Guid;
    begin
        ConfigId := CreateMCPConfig(false, true, true, false);
        MCPConfiguration.GetBySystemId(ConfigId);
        MCPConfigCard.OpenEdit();
        MCPConfigCard.GoToRecord(MCPConfiguration);

        MCPConfigCard.Validate.Invoke();

        MCPConfigCard.Close();
    end;

    [Test]
    [HandlerFunctions('SkipConfigurationWarningReview')]
    procedure TestActivateEmptyConfigurationCanSkipWarningReview()
    var
        MCPConfiguration: Record "MCP Configuration";
        MCPConfigCard: TestPage "MCP Config Card";
        ConfigId: Guid;
    begin
        ConfigId := CreateMCPConfig(false, true, true, false);
        MCPConfiguration.GetBySystemId(ConfigId);
        MCPConfigCard.OpenEdit();
        MCPConfigCard.GoToRecord(MCPConfiguration);

        MCPConfigCard.Active.SetValue(true);
        MCPConfigCard.Close();

        MCPConfiguration.GetBySystemId(ConfigId);
        Assert.IsTrue(MCPConfiguration.Active, 'An empty configuration can be activated after skipping warning review.');
    end;

    [Test]
    [HandlerFunctions('ReviewConfigurationWarnings,EmptyConfigurationWarningListHandler')]
    procedure TestActivateEmptyConfigurationCanReviewWarnings()
    var
        MCPConfiguration: Record "MCP Configuration";
        MCPConfigCard: TestPage "MCP Config Card";
        ConfigId: Guid;
    begin
        ConfigId := CreateMCPConfig(false, true, true, false);
        MCPConfiguration.GetBySystemId(ConfigId);
        MCPConfigCard.OpenEdit();
        MCPConfigCard.GoToRecord(MCPConfiguration);

        MCPConfigCard.Active.SetValue(true);
        MCPConfigCard.Close();

        MCPConfiguration.GetBySystemId(ConfigId);
        Assert.IsFalse(MCPConfiguration.Active, 'Reviewing warnings should leave the configuration inactive.');
    end;

    [Test]
    procedure TestFindMissingObjectWarningsForConfiguration()
    var
        MCPConfigurationTool: Record "MCP Configuration Tool";
        TempMCPConfigWarning: Record "MCP Config Warning";
        ConfigId: Guid;
        ToolId: Guid;
    begin
        // [GIVEN] Configuration and tool with non-existing object is created
        ConfigId := CreateMCPConfig(false, false, true, false);
        ToolId := CreateMCPConfigTool(ConfigId);
        MCPConfigurationTool.GetBySystemId(ToolId);
        MCPConfigurationTool.Rename(MCPConfigurationTool.ID, MCPConfigurationTool."Object Type", -1); // non-existing object
        Commit();

        // [WHEN] Find warnings for configuration is called
        MCPConfig.FindWarningsForConfiguration(ConfigId, TempMCPConfigWarning);

        // [THEN] Warning is created for the tool with non-existing object
#pragma warning disable AA0210
        TempMCPConfigWarning.SetRange("Warning Type", TempMCPConfigWarning."Warning Type"::"Missing Object");
#pragma warning restore AA0210
        TempMCPConfigWarning.SetRange("Tool Id", ToolId);
        Assert.RecordCount(TempMCPConfigWarning, 1);
    end;

    [Test]
    procedure TestApplyMissingObjectRecommendedAction()
    var
        MCPConfigurationTool: Record "MCP Configuration Tool";
        TempMCPConfigWarning: Record "MCP Config Warning";
        ConfigId: Guid;
        ToolId: Guid;
    begin
        // [GIVEN] Configuration and tool with non-existing object is created
        ConfigId := CreateMCPConfig(false, false, true, false);
        ToolId := CreateMCPConfigTool(ConfigId);
        MCPConfigurationTool.GetBySystemId(ToolId);
        MCPConfigurationTool.Rename(MCPConfigurationTool.ID, MCPConfigurationTool."Object Type", -1); // non-existing object
        Commit();

        // [WHEN] Find warnings for configuration is called
        MCPConfig.FindWarningsForConfiguration(ConfigId, TempMCPConfigWarning);

        // [WHEN] Apply recommended action is called
#pragma warning disable AA0210
        TempMCPConfigWarning.SetRange("Warning Type", TempMCPConfigWarning."Warning Type"::"Missing Object");
#pragma warning restore AA0210
        TempMCPConfigWarning.SetRange("Tool Id", ToolId);
        TempMCPConfigWarning.FindFirst();
        MCPConfig.ApplyRecommendedAction(TempMCPConfigWarning);

        // [THEN] Warning is resolved after applying the recommended action
#pragma warning disable AA0210
        TempMCPConfigWarning.SetRange("Warning Type", TempMCPConfigWarning."Warning Type"::"Missing Object");
#pragma warning restore AA0210
        TempMCPConfigWarning.SetRange("Tool Id", ToolId);
        Assert.RecordIsEmpty(TempMCPConfigWarning);

        // [THEN] Configuration tool is deleted
        MCPConfigurationTool.SetRange(SystemId, ToolId);
        Assert.RecordIsEmpty(MCPConfigurationTool);
    end;

    [Test]
    procedure TestFindMissingReadToolWarningsForConfiguration()
    var
        MCPConfigurationTool: Record "MCP Configuration Tool";
        TempMCPConfigWarning: Record "MCP Config Warning";
        ConfigId: Guid;
        ToolId: Guid;
    begin
        // [GIVEN] Configuration and tool with Allow Modify enabled but Allow Read disabled
        ConfigId := CreateMCPConfig(false, false, true, false);
        ToolId := CreateMCPConfigTool(ConfigId);
        MCPConfigurationTool.GetBySystemId(ToolId);
        MCPConfigurationTool."Allow Read" := false;
        MCPConfigurationTool."Allow Modify" := true;
        MCPConfigurationTool.Modify();
        Commit();

        // [WHEN] Find warnings for configuration is called
        MCPConfig.FindWarningsForConfiguration(ConfigId, TempMCPConfigWarning);

        // [THEN] Warning is created for the tool with missing read permission
#pragma warning disable AA0210
        TempMCPConfigWarning.SetRange("Warning Type", TempMCPConfigWarning."Warning Type"::"Missing Read Tool");
#pragma warning restore AA0210
        TempMCPConfigWarning.SetRange("Tool Id", ToolId);
        Assert.RecordCount(TempMCPConfigWarning, 1);
    end;

    [Test]
    procedure TestApplyMissingReadToolRecommendedAction()
    var
        MCPConfigurationTool: Record "MCP Configuration Tool";
        TempMCPConfigWarning: Record "MCP Config Warning";
        ConfigId: Guid;
        ToolId: Guid;
    begin
        // [GIVEN] Configuration and tool with Allow Modify enabled but Allow Read disabled
        ConfigId := CreateMCPConfig(false, false, true, false);
        ToolId := CreateMCPConfigTool(ConfigId);
        MCPConfigurationTool.GetBySystemId(ToolId);
        MCPConfigurationTool."Allow Read" := false;
        MCPConfigurationTool."Allow Modify" := true;
        MCPConfigurationTool.Modify();
        Commit();

        // [WHEN] Find warnings for configuration is called
        MCPConfig.FindWarningsForConfiguration(ConfigId, TempMCPConfigWarning);

        // [WHEN] Apply recommended action is called
#pragma warning disable AA0210
        TempMCPConfigWarning.SetRange("Warning Type", TempMCPConfigWarning."Warning Type"::"Missing Read Tool");
#pragma warning restore AA0210
        TempMCPConfigWarning.SetRange("Tool Id", ToolId);
        TempMCPConfigWarning.FindFirst();
        MCPConfig.ApplyRecommendedAction(TempMCPConfigWarning);

        // [THEN] Warning is resolved after applying the recommended action
#pragma warning disable AA0210
        TempMCPConfigWarning.SetRange("Warning Type", TempMCPConfigWarning."Warning Type"::"Missing Read Tool");
#pragma warning restore AA0210
        TempMCPConfigWarning.SetRange("Tool Id", ToolId);
        Assert.RecordIsEmpty(TempMCPConfigWarning);

        // [THEN] Configuration tool has Allow Read enabled
        MCPConfigurationTool.GetBySystemId(ToolId);
        Assert.IsTrue(MCPConfigurationTool."Allow Read", 'Allow Read should be true after applying recommended action');
    end;

    [Test]
    procedure TestNoMissingReadToolWarningWhenReadEnabled()
    var
        MCPConfigurationTool: Record "MCP Configuration Tool";
        TempMCPConfigWarning: Record "MCP Config Warning";
        ConfigId: Guid;
        ToolId: Guid;
    begin
        // [GIVEN] Configuration and tool with both Allow Modify and Allow Read enabled
        ConfigId := CreateMCPConfig(false, false, true, false);
        ToolId := CreateMCPConfigTool(ConfigId);
        MCPConfigurationTool.GetBySystemId(ToolId);
        MCPConfigurationTool."Allow Read" := true;
        MCPConfigurationTool."Allow Modify" := true;
        MCPConfigurationTool.Modify();
        Commit();

        // [WHEN] Find warnings for configuration is called
        MCPConfig.FindWarningsForConfiguration(ConfigId, TempMCPConfigWarning);

        // [THEN] No Missing Read Tool warning is created
        TempMCPConfigWarning.SetRange("Warning Type", TempMCPConfigWarning."Warning Type"::"Missing Read Tool");
        Assert.RecordIsEmpty(TempMCPConfigWarning);
    end;

    [Test]
    procedure TestNoMissingReadToolWarningWhenModifyDisabled()
    var
        MCPConfigurationTool: Record "MCP Configuration Tool";
        TempMCPConfigWarning: Record "MCP Config Warning";
        ConfigId: Guid;
        ToolId: Guid;
    begin
        // [GIVEN] Configuration and tool with Allow Modify disabled
        ConfigId := CreateMCPConfig(false, false, true, false);
        ToolId := CreateMCPConfigTool(ConfigId);
        MCPConfigurationTool.GetBySystemId(ToolId);
        MCPConfigurationTool."Allow Read" := false;
        MCPConfigurationTool."Allow Modify" := false;
        MCPConfigurationTool.Modify();
        Commit();

        // [WHEN] Find warnings for configuration is called
        MCPConfig.FindWarningsForConfiguration(ConfigId, TempMCPConfigWarning);

        // [THEN] No Missing Read Tool warning is created
        TempMCPConfigWarning.SetRange("Warning Type", TempMCPConfigWarning."Warning Type"::"Missing Read Tool");
        Assert.RecordIsEmpty(TempMCPConfigWarning);
    end;

    [Test]
    procedure TestFindMissingObjectWarningsForQueryTool()
    var
        MCPConfigurationTool: Record "MCP Configuration Tool";
        TempMCPConfigWarning: Record "MCP Config Warning";
        ConfigId: Guid;
        ToolId: Guid;
    begin
        // [GIVEN] Configuration and query tool with non-existing object is created
        ConfigId := CreateMCPConfig(false, false, true, false);
        ToolId := CreateMCPQueryConfigTool(ConfigId);
        MCPConfigurationTool.GetBySystemId(ToolId);
        MCPConfigurationTool.Rename(MCPConfigurationTool.ID, MCPConfigurationTool."Object Type", -1); // non-existing object
        Commit();

        // [WHEN] Find warnings for configuration is called
        MCPConfig.FindWarningsForConfiguration(ConfigId, TempMCPConfigWarning);

        // [THEN] Warning is created for the query tool with non-existing object
#pragma warning disable AA0210
        TempMCPConfigWarning.SetRange("Warning Type", TempMCPConfigWarning."Warning Type"::"Missing Object");
#pragma warning restore AA0210
        TempMCPConfigWarning.SetRange("Tool Id", ToolId);
        Assert.RecordCount(TempMCPConfigWarning, 1);
    end;

    #endregion

    #region Export/Import

    [Test]
    procedure TestExportConfiguration()
    var
        MCPConfiguration: Record "MCP Configuration";
        TempBlob: Codeunit "Temp Blob";
        OutStream: OutStream;
        InStream: InStream;
        ConfigId: Guid;
        JsonText: Text;
        ConfigJson: JsonObject;
        AgentJson: JsonObject;
        JsonToken: JsonToken;
        AgentToken: JsonToken;
        AgentsArray: JsonArray;
        AgentId: Guid;
    begin
        // [GIVEN] Configuration with API, data query, agent, and page tools enabled is created
        ConfigId := CreateMCPConfig(false, true, true, true);
        CreateMCPConfigTool(ConfigId);
        CreateMCPConfigTool(ConfigId);
        AgentId := CreateGuid();
        InsertConfigurationAgent(ConfigId, AgentId, 'Configured agent');
        MCPConfiguration.GetBySystemId(ConfigId);
        MCPConfiguration.EnableApiTools := true;
        MCPConfiguration.EnableAlQueryTools := true;
        MCPConfiguration.EnableAgents := true;
        MCPConfiguration.EnablePageTools := true;
        MCPConfiguration.Modify();

        // [WHEN] Export configuration is called
        TempBlob.CreateOutStream(OutStream, TextEncoding::UTF8);
        MCPConfig.ExportConfiguration(ConfigId, OutStream);

        // [THEN] JSON contains configuration data
        TempBlob.CreateInStream(InStream, TextEncoding::UTF8);
        InStream.ReadText(JsonText);
        Assert.IsTrue(ConfigJson.ReadFrom(JsonText), 'Invalid JSON exported');

        ConfigJson.Get('name', JsonToken);
        Assert.AreEqual(MCPConfiguration.Name, JsonToken.AsValue().AsText(), 'Name mismatch');

        ConfigJson.Get('enableDynamicToolMode', JsonToken);
        Assert.AreEqual(true, JsonToken.AsValue().AsBoolean(), 'EnableDynamicToolMode mismatch');

        ConfigJson.Get('enableApiTools', JsonToken);
        Assert.AreEqual(true, JsonToken.AsValue().AsBoolean(), 'EnableApiTools mismatch');

        ConfigJson.Get('enableAlQueryTools', JsonToken);
        Assert.AreEqual(true, JsonToken.AsValue().AsBoolean(), 'EnableAlQueryTools mismatch');

        ConfigJson.Get('enableAgents', JsonToken);
        Assert.AreEqual(true, JsonToken.AsValue().AsBoolean(), 'EnableAgents mismatch');

        ConfigJson.Get('enablePageTools', JsonToken);
        Assert.AreEqual(true, JsonToken.AsValue().AsBoolean(), 'EnablePageTools mismatch');

        ConfigJson.Get('tools', JsonToken);
        Assert.AreEqual(2, JsonToken.AsArray().Count(), 'Tools count mismatch');

        ConfigJson.Get('agents', JsonToken);
        AgentsArray := JsonToken.AsArray();
        Assert.AreEqual(1, AgentsArray.Count(), 'Agents count mismatch');
        AgentsArray.Get(0, AgentToken);
        AgentJson := AgentToken.AsObject();
        Assert.AreEqual(Format(AgentId, 0, 9), AgentJson.GetText('agentId'), 'Agent ID mismatch');
        Assert.IsFalse(AgentJson.Contains('agentName'), 'Agent name should not be exported');
        Assert.IsFalse(AgentJson.Contains('agentDescription'), 'Agent description should not be exported');
    end;

    [Test]
    procedure TestImportConfiguration()
    var
        MCPConfiguration: Record "MCP Configuration";
        MCPConfigurationTool: Record "MCP Configuration Tool";
        TempBlob: Codeunit "Temp Blob";
        OutStream: OutStream;
        InStream: InStream;
        SourceConfigId: Guid;
        ImportedConfigId: Guid;
        NewName: Text[100];
        NewDescription: Text[250];
    begin
        // [GIVEN] Configuration with API, data query, agent, and page tools enabled is created and exported
        SourceConfigId := CreateMCPConfig(false, true, true, true);
        CreateMCPConfigTool(SourceConfigId);
        CreateMCPConfigTool(SourceConfigId);
        MCPConfiguration.GetBySystemId(SourceConfigId);
        MCPConfiguration.EnableApiTools := true;
        MCPConfiguration.EnableAlQueryTools := true;
        MCPConfiguration.EnableAgents := true;
        MCPConfiguration.EnablePageTools := true;
        MCPConfiguration.Modify();

        TempBlob.CreateOutStream(OutStream, TextEncoding::UTF8);
        MCPConfig.ExportConfiguration(SourceConfigId, OutStream);

        // [WHEN] Import configuration is called with new name
        NewName := CopyStr(Format(CreateGuid()), 1, 100);
        NewDescription := 'Imported configuration';
        TempBlob.CreateInStream(InStream, TextEncoding::UTF8);
        ImportedConfigId := MCPConfig.ImportConfiguration(InStream, NewName, NewDescription);

        // [THEN] New configuration is created with imported settings
        MCPConfiguration.GetBySystemId(ImportedConfigId);
        Assert.AreEqual(NewName, MCPConfiguration.Name, 'Name mismatch');
        Assert.AreEqual(NewDescription, MCPConfiguration.Description, 'Description mismatch');
        Assert.IsFalse(MCPConfiguration.Active, 'Imported config should be inactive');
        Assert.IsTrue(MCPConfiguration.EnableDynamicToolMode, 'EnableDynamicToolMode mismatch');
        Assert.IsTrue(MCPConfiguration.DiscoverReadOnlyObjects, 'DiscoverReadOnlyObjects mismatch');
        Assert.IsTrue(MCPConfiguration.EnableApiTools, 'EnableApiTools mismatch');
        Assert.IsTrue(MCPConfiguration.EnableAlQueryTools, 'Data Query Tools should be enabled on import');
        Assert.IsTrue(MCPConfiguration.EnableAgents, 'EnableAgents mismatch');
        Assert.IsTrue(MCPConfiguration.EnablePageTools, 'Page Tools should remain enabled on import');

        // [THEN] Tools are imported with correct API version
        MCPConfigurationTool.SetRange(ID, ImportedConfigId);
        Assert.RecordCount(MCPConfigurationTool, 2);
        MCPConfigurationTool.FindFirst();
        Assert.AreEqual('v2.0', MCPConfigurationTool."API Version", 'API Version mismatch');
    end;

    [Test]
    procedure TestImportConfigurationWithNullBooleanFlags()
    var
        MCPConfiguration: Record "MCP Configuration";
        DefaultConfiguration: Record "MCP Configuration";
        TempBlob: Codeunit "Temp Blob";
        InStream: InStream;
        OutStream: OutStream;
        ImportedConfigId: Guid;
        NewName: Text[100];
    begin
        // [FEATURE] [MCP] [Configuration Import]
        // [SCENARIO] Null Boolean flags retain the same defaults as omitted flags.
        // [GIVEN] A configuration imported without any optional Boolean flags
        TempBlob.CreateOutStream(OutStream, TextEncoding::UTF8);
        OutStream.WriteText('{"name":"Imported configuration","tools":[]}');
        TempBlob.CreateInStream(InStream, TextEncoding::UTF8);
        NewName := CopyStr(Format(CreateGuid()), 1, MaxStrLen(NewName));
        ImportedConfigId := MCPConfig.ImportConfiguration(InStream, NewName, 'Default configuration');
        DefaultConfiguration.GetBySystemId(ImportedConfigId);

        // [WHEN] A configuration is imported with all optional Boolean flags set to null
        Clear(TempBlob);
        TempBlob.CreateOutStream(OutStream, TextEncoding::UTF8);
        OutStream.WriteText('{"name":"Imported configuration","enableDynamicToolMode":null,"discoverReadOnlyObjects":null,"allowProdChanges":null,"enableApiTools":null,"enableAlQueryTools":null,"enableAgents":null,"enablePageTools":null,"tools":[]}');
        TempBlob.CreateInStream(InStream, TextEncoding::UTF8);
        NewName := CopyStr(Format(CreateGuid()), 1, MaxStrLen(NewName));
        ImportedConfigId := MCPConfig.ImportConfiguration(InStream, NewName, 'Null flags configuration');

        // [THEN] Every flag matches the default from the configuration with omitted flags
        MCPConfiguration.GetBySystemId(ImportedConfigId);
        Assert.AreEqual(DefaultConfiguration.EnableDynamicToolMode, MCPConfiguration.EnableDynamicToolMode, 'Dynamic Tool Mode default mismatch');
        Assert.AreEqual(DefaultConfiguration.DiscoverReadOnlyObjects, MCPConfiguration.DiscoverReadOnlyObjects, 'Read-only discovery default mismatch');
        Assert.AreEqual(DefaultConfiguration.AllowProdChanges, MCPConfiguration.AllowProdChanges, 'Production changes default mismatch');
        Assert.AreEqual(DefaultConfiguration.EnableApiTools, MCPConfiguration.EnableApiTools, 'API Tools default mismatch');
        Assert.AreEqual(DefaultConfiguration.EnableAlQueryTools, MCPConfiguration.EnableAlQueryTools, 'Data Query Tools default mismatch');
        Assert.AreEqual(DefaultConfiguration.EnableAgents, MCPConfiguration.EnableAgents, 'Agent Tools default mismatch');
        Assert.AreEqual(DefaultConfiguration.EnablePageTools, MCPConfiguration.EnablePageTools, 'Page Tools default mismatch');
    end;

    [Test]
    procedure TestImportConfigurationWithMixedBooleanAndNullFlags()
    var
        MCPConfiguration: Record "MCP Configuration";
        DefaultConfiguration: Record "MCP Configuration";
        TempBlob: Codeunit "Temp Blob";
        InStream: InStream;
        OutStream: OutStream;
        ImportedConfigId: Guid;
        NewName: Text[100];
    begin
        // [FEATURE] [MCP] [Configuration Import]
        // [SCENARIO] Null flags retain defaults without changing explicit Boolean values.
        // [GIVEN] Configuration JSON with true, false, and null Boolean flags
        TempBlob.CreateOutStream(OutStream, TextEncoding::UTF8);
        OutStream.WriteText('{"name":"Imported configuration","enableDynamicToolMode":true,"discoverReadOnlyObjects":false,"allowProdChanges":true,"enableApiTools":false,"enableAlQueryTools":null,"enableAgents":true,"enablePageTools":null,"tools":[]}');
        TempBlob.CreateInStream(InStream, TextEncoding::UTF8);
        NewName := CopyStr(Format(CreateGuid()), 1, MaxStrLen(NewName));

        // [WHEN] The configuration is imported
        ImportedConfigId := MCPConfig.ImportConfiguration(InStream, NewName, 'Mixed flags configuration');

        // [THEN] Explicit values are preserved and null flags retain the platform table defaults
        MCPConfiguration.GetBySystemId(ImportedConfigId);
        Assert.IsTrue(MCPConfiguration.EnableDynamicToolMode, 'Dynamic Tool Mode should remain enabled');
        Assert.IsFalse(MCPConfiguration.DiscoverReadOnlyObjects, 'Read-only discovery should remain disabled');
        Assert.IsTrue(MCPConfiguration.AllowProdChanges, 'Production changes should remain allowed');
        Assert.IsFalse(MCPConfiguration.EnableApiTools, 'API Tools should remain disabled');
        Assert.AreEqual(DefaultConfiguration.EnableAlQueryTools, MCPConfiguration.EnableAlQueryTools, 'Null Data Query Tools should retain the platform table default');
        Assert.IsTrue(MCPConfiguration.EnableAgents, 'Agent Tools should remain enabled');
        Assert.AreEqual(DefaultConfiguration.EnablePageTools, MCPConfiguration.EnablePageTools, 'Null Page Tools should retain the platform table default');
    end;

    [Test]
    procedure TestImportConfigurationWithoutPageTools()
    var
        MCPConfiguration: Record "MCP Configuration";
        TempBlob: Codeunit "Temp Blob";
        InStream: InStream;
        OutStream: OutStream;
        ImportedConfigId: Guid;
        NewName: Text[100];
    begin
        // [FEATURE] [MCP] [Page Tools]
        // [SCENARIO] Importing a configuration without the Page Tools property leaves it disabled.
        // [GIVEN] Configuration JSON without the Page Tools property
        TempBlob.CreateOutStream(OutStream, TextEncoding::UTF8);
        OutStream.WriteText('{"name":"Imported configuration","tools":[]}');
        TempBlob.CreateInStream(InStream, TextEncoding::UTF8);
        NewName := CopyStr(Format(CreateGuid()), 1, MaxStrLen(NewName));

        // [WHEN] The configuration is imported
        ImportedConfigId := MCPConfig.ImportConfiguration(InStream, NewName, 'Imported configuration');

        // [THEN] Page Tools are disabled
        MCPConfiguration.GetBySystemId(ImportedConfigId);
        Assert.IsFalse(MCPConfiguration.EnablePageTools, 'Page Tools should be disabled when absent from imported JSON');
    end;

    [Test]
    procedure TestImportConfigurationSkipsMissingAgent()
    var
        MCPConfiguration: Record "MCP Configuration";
        TempBlob: Codeunit "Temp Blob";
        InStream: InStream;
        OutStream: OutStream;
        ImportedConfigId: Guid;
        MissingAgentId: Guid;
        NewName: Text[100];
    begin
        MissingAgentId := CreateGuid();
        TempBlob.CreateOutStream(OutStream, TextEncoding::UTF8);
        OutStream.WriteText(StrSubstNo(ConfigurationWithMissingAgentJsonTxt, Format(MissingAgentId, 0, 9)));
        TempBlob.CreateInStream(InStream, TextEncoding::UTF8);
        NewName := CopyStr(Format(CreateGuid()), 1, MaxStrLen(NewName));

        ImportedConfigId := MCPConfig.ImportConfiguration(InStream, NewName, 'Imported configuration');

        MCPConfiguration.GetBySystemId(ImportedConfigId);
        Assert.IsTrue(MCPConfiguration.EnableAgents, 'Agent Tools should remain enabled');
        AssertConfigurationAgentCount(ImportedConfigId, 0);
    end;

    [Test]
    procedure TestImportConfigurationWithDataQueryToolsDisabled()
    var
        MCPConfiguration: Record "MCP Configuration";
        TempBlob: Codeunit "Temp Blob";
        InStream: InStream;
        OutStream: OutStream;
        ImportedConfigId: Guid;
        NewName: Text[100];
    begin
        TempBlob.CreateOutStream(OutStream, TextEncoding::UTF8);
        OutStream.WriteText('{"name":"Imported configuration","enableAlQueryTools":false,"tools":[]}');
        TempBlob.CreateInStream(InStream, TextEncoding::UTF8);
        NewName := CopyStr(Format(CreateGuid()), 1, MaxStrLen(NewName));

        ImportedConfigId := MCPConfig.ImportConfiguration(InStream, NewName, 'Imported configuration');

        MCPConfiguration.GetBySystemId(ImportedConfigId);
        Assert.IsFalse(MCPConfiguration.EnableAlQueryTools, 'Data Query Tools should remain disabled on import');
    end;

    [Test]
    procedure TestImportConfigurationWithoutDataQueryTools()
    var
        MCPConfiguration: Record "MCP Configuration";
        TempBlob: Codeunit "Temp Blob";
        InStream: InStream;
        OutStream: OutStream;
        ImportedConfigId: Guid;
        NewName: Text[100];
    begin
        TempBlob.CreateOutStream(OutStream, TextEncoding::UTF8);
        OutStream.WriteText('{"name":"Imported configuration","tools":[]}');
        TempBlob.CreateInStream(InStream, TextEncoding::UTF8);
        NewName := CopyStr(Format(CreateGuid()), 1, MaxStrLen(NewName));

        ImportedConfigId := MCPConfig.ImportConfiguration(InStream, NewName, 'Imported configuration');

        MCPConfiguration.GetBySystemId(ImportedConfigId);
        Assert.IsFalse(MCPConfiguration.EnableAlQueryTools, 'Data Query Tools should remain disabled when not requested');
    end;

    #endregion

    #region Default Configuration

    [Test]
    procedure TestDefaultConfiguration()
    var
        MCPConfiguration: Record "MCP Configuration";
    begin
        // [GIVEN] Default configuration is created during setup

        // [WHEN] Get default configuration is called
        MCPConfiguration.Get();

        // [THEN] Default configuration is active, dynamic tool mode and access to all read-only objects are enabled
        Assert.IsTrue(MCPConfiguration.Active, 'Default configuration is not active');
        Assert.IsTrue(MCPConfiguration.EnableDynamicToolMode, 'Dynamic tool mode is not enabled');
        Assert.IsTrue(MCPConfiguration.DiscoverReadOnlyObjects, 'Access to all read-only objects is not enabled');
        Assert.IsFalse(MCPConfiguration.EnableAgents, 'Agent Tools should not be enabled by default');
    end;

    [Test]
    procedure TestDeleteDefaultConfiguration()
    begin
        // [GIVEN] Default configuration is created during setup

        // [WHEN] Delete default configuration is called
        asserterror MCPConfig.DeleteConfiguration(MCPConfig.GetConfigurationIdByName(''));

        // [THEN] Error message is returned
        Assert.ExpectedError('The default configuration cannot be deleted.');
    end;

    [Test]
    procedure TestDisableFeaturesOnDefaultConfiguration()
    var
        ConfigId: Guid;
    begin
        // [GIVEN] Default configuration is created during setup
        ConfigId := MCPConfig.GetConfigurationIdByName('');

        // [WHEN] Disable access to all read-only objects is called
        asserterror MCPConfig.EnableDiscoverReadOnlyObjects(ConfigId, false);

        // [THEN] Error message is returned
        Assert.ExpectedError('Access to all read-only objects cannot be disabled for the default configuration.');

        // [WHEN] Disable dynamic tool mode is called
        asserterror MCPConfig.EnableDynamicToolMode(ConfigId, false);

        // [THEN] Error message is returned
        Assert.ExpectedError('Dynamic tool mode cannot be disabled for the default configuration.');

        // [WHEN] Deactivate configuration is called
        asserterror MCPConfig.ActivateConfiguration(ConfigId, false);

        // [THEN] Error message is returned
        Assert.ExpectedError('The default configuration cannot be deactivated.');

        // [WHEN] Create API tool is called
        asserterror MCPConfig.CreateAPITool(ConfigId, Page::"Mock API");

        // [THEN] Error message is returned
        Assert.ExpectedError('Tools cannot be added to the default configuration.');
    end;

    [Test]
    procedure TestDefaultConfigurationPage()
    var
        MCPConfiguration: Record "MCP Configuration";
        MCPConfigCard: TestPage "MCP Config Card";
    begin
        // [GIVEN] Default configuration is created during setup
        MCPConfiguration.Get('');

        // [WHEN] Default configuration page is opened
        MCPConfigCard.OpenEdit();
        MCPConfigCard.GoToRecord(MCPConfiguration);

        // [THEN] All fields are not editable and tool list is not visible
        Assert.IsFalse(MCPConfigCard.Name.Editable(), 'Name field is editable');
        Assert.IsFalse(MCPConfigCard.Description.Editable(), 'Description field is editable');
        Assert.IsFalse(MCPConfigCard.Active.Editable(), 'Active field is editable');
        Assert.IsFalse(MCPConfigCard.ToolList.Visible(), 'ToolList is visible');
    end;

    [Test]
    procedure TestSetAsDefaultConfiguration()
    var
        MCPConfiguration: Record "MCP Configuration";
        SystemDefault: Record "MCP Configuration";
        ConfigId: Guid;
    begin
        // [GIVEN] An active configuration
        EnsureSystemDefaultExists();
        ConfigId := CreateMCPConfig(true, false, false, false);

        // [WHEN] Set as default is called
        MCPConfig.SetAsDefaultConfiguration(ConfigId);

        // [THEN] Configuration is marked as default
        MCPConfiguration.GetBySystemId(ConfigId);
        Assert.IsTrue(MCPConfiguration.Default, 'Configuration should be marked as default');

        // [THEN] System default is no longer marked as default
        SystemDefault.Get('');
        Assert.IsFalse(SystemDefault.Default, 'System default should not be marked as default');
    end;

    [Test]
    procedure TestSetAsDefaultConfigurationFromCard()
    var
        MCPConfiguration: Record "MCP Configuration";
        MCPConfigCard: TestPage "MCP Config Card";
        ConfigId: Guid;
    begin
        // [GIVEN] An active configuration is open on the card
        EnsureSystemDefaultExists();
        ConfigId := CreateMCPConfig(true, false, false, false);
        MCPConfiguration.GetBySystemId(ConfigId);
        MCPConfigCard.OpenEdit();
        MCPConfigCard.GoToRecord(MCPConfiguration);

        // [WHEN] Set as Default is invoked
        MCPConfigCard.SetAsDefault.Invoke();

        // [THEN] Configuration is marked as default
        MCPConfiguration.GetBySystemId(ConfigId);
        Assert.IsTrue(MCPConfiguration.Default, 'Configuration should be marked as default');
    end;

    [Test]
    procedure TestClearDefaultConfiguration()
    var
        MCPConfiguration: Record "MCP Configuration";
        SystemDefault: Record "MCP Configuration";
        ConfigId: Guid;
    begin
        // [GIVEN] A configuration that has been set as default
        EnsureSystemDefaultExists();
        ConfigId := CreateMCPConfig(true, false, false, false);
        MCPConfig.SetAsDefaultConfiguration(ConfigId);

        // [WHEN] Clear default is called
        MCPConfig.ClearDefaultConfiguration();

        // [THEN] Configuration is no longer marked as default
        MCPConfiguration.GetBySystemId(ConfigId);
        Assert.IsFalse(MCPConfiguration.Default, 'Configuration should not be marked as default');

        // [THEN] System default is re-marked as default
        SystemDefault.Get('');
        Assert.IsTrue(SystemDefault.Default, 'System default should be re-marked as default');
    end;

    [Test]
    procedure TestClearDefaultConfigurationFromCard()
    var
        MCPConfiguration: Record "MCP Configuration";
        SystemDefault: Record "MCP Configuration";
        MCPConfigCard: TestPage "MCP Config Card";
        ConfigId: Guid;
    begin
        // [GIVEN] A designated default configuration is open on the card
        EnsureSystemDefaultExists();
        ConfigId := CreateMCPConfig(true, false, false, false);
        MCPConfig.SetAsDefaultConfiguration(ConfigId);
        MCPConfiguration.GetBySystemId(ConfigId);
        MCPConfigCard.OpenEdit();
        MCPConfigCard.GoToRecord(MCPConfiguration);

        // [WHEN] Clear Default is invoked
        MCPConfigCard.ClearDefault.Invoke();

        // [THEN] The system default is restored
        MCPConfiguration.GetBySystemId(ConfigId);
        Assert.IsFalse(MCPConfiguration.Default, 'Configuration should not be marked as default');
        SystemDefault.Get('');
        Assert.IsTrue(SystemDefault.Default, 'System default should be re-marked as default');
    end;

    [Test]
    procedure TestOnlyOneDefaultConfiguration()
    var
        MCPConfiguration1: Record "MCP Configuration";
        MCPConfiguration2: Record "MCP Configuration";
        ConfigId1: Guid;
        ConfigId2: Guid;
    begin
        // [GIVEN] Two active configurations
        EnsureSystemDefaultExists();
        ConfigId1 := CreateMCPConfig(true, true, true, true);
        ConfigId2 := CreateMCPConfig(true, false, false, false);

        // [WHEN] First is set as default, then second
        MCPConfig.SetAsDefaultConfiguration(ConfigId1);
        MCPConfig.SetAsDefaultConfiguration(ConfigId2);

        // [THEN] Only the second configuration is marked as default
        MCPConfiguration1.GetBySystemId(ConfigId1);
        MCPConfiguration2.GetBySystemId(ConfigId2);
        Assert.IsFalse(MCPConfiguration1.Default, 'First config should no longer be default');
        Assert.IsTrue(MCPConfiguration2.Default, 'Second config should be default');
    end;

    [Test]
    procedure TestCopyConfigurationDoesNotCopyDefault()
    var
        MCPConfiguration: Record "MCP Configuration";
        ConfigId: Guid;
        CopiedConfigId: Guid;
    begin
        // [GIVEN] A default configuration
        EnsureSystemDefaultExists();
        ConfigId := CreateMCPConfig(true, true, true, true);
        MCPConfig.SetAsDefaultConfiguration(ConfigId);

        // [WHEN] Configuration is copied
        CopiedConfigId := MCPConfig.CopyConfiguration(ConfigId, CopyStr(Format(CreateGuid()), 1, 100), 'Copied');

        // [THEN] Copied configuration is not marked as default
        MCPConfiguration.GetBySystemId(CopiedConfigId);
        Assert.IsFalse(MCPConfiguration.Default, 'Copied config should not be default');
    end;

    [Test]
    procedure TestCannotSetInactiveConfigurationAsDefault()
    var
        ConfigId: Guid;
    begin
        // [GIVEN] An inactive configuration
        EnsureSystemDefaultExists();
        ConfigId := CreateMCPConfig(false, false, true, false);

        // [WHEN] Set as default is called
        asserterror MCPConfig.SetAsDefaultConfiguration(ConfigId);

        // [THEN] Error is raised
        Assert.ExpectedError('Only active configurations can be set as the default.');
    end;

    [Test]
    procedure TestCannotDeactivateDesignatedDefault()
    var
        ConfigId: Guid;
    begin
        // [GIVEN] A configuration set as default
        EnsureSystemDefaultExists();
        ConfigId := CreateMCPConfig(true, true, true, true);
        MCPConfig.SetAsDefaultConfiguration(ConfigId);

        // [WHEN] Deactivate is called
        asserterror MCPConfig.ActivateConfiguration(ConfigId, false);

        // [THEN] Error is raised
        Assert.ExpectedError('The designated default configuration cannot be deactivated.');
    end;

    [Test]
    procedure TestDeleteDesignatedDefaultRestoresSystemDefault()
    var
        SystemDefault: Record "MCP Configuration";
        ConfigId: Guid;
    begin
        // [GIVEN] A configuration set as default
        EnsureSystemDefaultExists();
        ConfigId := CreateMCPConfig(true, false, false, false);
        MCPConfig.SetAsDefaultConfiguration(ConfigId);

        // [WHEN] The designated default is deleted
        MCPConfig.DeleteConfiguration(ConfigId);

        // [THEN] System default is re-marked as default
        SystemDefault.Get('');
        Assert.IsTrue(SystemDefault.Default, 'System default should be re-marked as default');
    end;

    #endregion

    #region Server Features

    [Test]
    procedure TestConfigurationListShowsPageTools()
    var
        MCPConfiguration: Record "MCP Configuration";
        MCPConfigList: TestPage "MCP Config List";
        ConfigId: Guid;
        OtherConfigId: Guid;
    begin
        // [FEATURE] [MCP] [Page Tools]
        // [SCENARIO] The configuration list shows saved Page Tools settings only when available.
        // [GIVEN] Two configurations with different Page Tools opt-ins
        ConfigId := CreateMCPConfig(false, false, false, false);
        OtherConfigId := CreateMCPConfig(false, false, false, false);
        MCPConfig.EnablePageTools(ConfigId, true);
        // [WHEN] The configuration list is opened
        MCPConfigList.OpenView();
        // [THEN] Column visibility follows availability and visible values reflect each opt-in
        Assert.AreEqual(MCPConfigTestLibrary.ArePageToolsAvailable(), MCPConfigList.PageTools.Visible(), 'Page Tools column visibility should match availability');

        MCPConfiguration.GetBySystemId(ConfigId);
        MCPConfigList.GoToRecord(MCPConfiguration);
        if MCPConfigList.PageTools.Visible() then
            MCPConfigList.PageTools.AssertEquals(true);

        MCPConfiguration.GetBySystemId(OtherConfigId);
        MCPConfigList.GoToRecord(MCPConfiguration);
        if MCPConfigList.PageTools.Visible() then
            MCPConfigList.PageTools.AssertEquals(false);
        MCPConfigList.Close();

        MCPConfiguration.GetBySystemId(ConfigId);
        Assert.IsTrue(MCPConfiguration.EnablePageTools, 'Opening the list should preserve the Page Tools setting');
    end;

    [Test]
    procedure TestServerFeaturesListShowsAvailableFeatures()
    var
        MCPConfiguration: Record "MCP Configuration";
        MCPConfigCard: TestPage "MCP Config Card";
        ConfigId: Guid;
    begin
        // [GIVEN] A non-default configuration
        ConfigId := CreateMCPConfig(false, false, true, false);
        MCPConfiguration.GetBySystemId(ConfigId);

        // [WHEN] The configuration card is opened
        MCPConfigCard.OpenEdit();
        MCPConfigCard.GoToRecord(MCPConfiguration);

        // [THEN] The Server Features list shows only available features in enum order
        Assert.IsTrue(MCPConfigCard.ServerFeatureList.First(), 'Server Features list is empty');
        Assert.AreEqual('API Tools', MCPConfigCard.ServerFeatureList.Feature.Value, 'Unexpected first feature');
        Assert.IsTrue(MCPConfigCard.ServerFeatureList.Next(), 'Dynamic Tool Mode row is missing');
        Assert.AreEqual('Dynamic Tool Mode', MCPConfigCard.ServerFeatureList.Feature.Value, 'Unexpected second feature');
        Assert.IsTrue(MCPConfigCard.ServerFeatureList.Next(), 'Data Query Tools row is missing');
        Assert.AreEqual('Data Query Tools (Preview)', MCPConfigCard.ServerFeatureList.Feature.Value, 'Unexpected third feature');
        if MCPConfigTestLibrary.AreAgentToolsAvailable() then begin
            Assert.IsTrue(MCPConfigCard.ServerFeatureList.Next(), 'Agent Tools row is missing');
            Assert.AreEqual('Agent Tools (Preview)', MCPConfigCard.ServerFeatureList.Feature.Value, 'Unexpected fourth feature');
        end;
        Assert.AreEqual(MCPConfigTestLibrary.ArePageToolsAvailable(), MCPConfigCard.ServerFeatureList.Next(), 'Page Tools row visibility should match availability');
        if MCPConfigTestLibrary.ArePageToolsAvailable() then begin
            Assert.AreEqual('Page Tools (Preview)', MCPConfigCard.ServerFeatureList.Feature.Value, 'Unexpected Page Tools feature');
            Assert.IsFalse(MCPConfigCard.ServerFeatureList.Next(), 'Unexpected extra feature rows');
        end;
    end;

    [Test]
    procedure TestConfigureEnabledOnlyForDynamicToolMode()
    var
        MCPConfiguration: Record "MCP Configuration";
        MCPConfigCard: TestPage "MCP Config Card";
        ConfigId: Guid;
    begin
        // [GIVEN] A non-default configuration with Dynamic Tool Mode active (so its row is configurable + active)
        ConfigId := CreateMCPConfig(false, true, true, false);
        MCPConfiguration.GetBySystemId(ConfigId);

        // [WHEN] The configuration card is opened
        MCPConfigCard.OpenEdit();
        MCPConfigCard.GoToRecord(MCPConfiguration);

        // [THEN] Configure is enabled only on Dynamic Tool Mode (the one feature with settings).
        // NOTE: API Tools / Data Query are also inactive here (mock), which on its own disables Configure;
        // Dynamic Tool Mode isolates the Configurable (HasSettings) gate since it is active.
        MCPConfigCard.ServerFeatureList.First(); // API Tools
        Assert.IsFalse(MCPConfigCard.ServerFeatureList.Configure.Enabled(), 'Configure should be disabled for API Tools');
        MCPConfigCard.ServerFeatureList.Next(); // Dynamic Tool Mode
        Assert.IsTrue(MCPConfigCard.ServerFeatureList.Configure.Enabled(), 'Configure should be enabled for Dynamic Tool Mode');
        MCPConfigCard.ServerFeatureList.Next(); // Data Query Tools
        Assert.IsFalse(MCPConfigCard.ServerFeatureList.Configure.Enabled(), 'Configure should be disabled for Data Query Tools');
        if MCPConfigTestLibrary.AreAgentToolsAvailable() then begin
            Assert.IsTrue(MCPConfigCard.ServerFeatureList.Next(), 'Agent Tools row is missing');
            Assert.IsFalse(MCPConfigCard.ServerFeatureList.Configure.Enabled(), 'Configure should be disabled for Agent Tools');
        end;
        if MCPConfigTestLibrary.ArePageToolsAvailable() then begin
            Assert.IsTrue(MCPConfigCard.ServerFeatureList.Next(), 'Page Tools row is missing');
            Assert.IsFalse(MCPConfigCard.ServerFeatureList.Configure.Enabled(), 'Configure should be disabled for Page Tools');
        end;
    end;

    [Test]
    procedure TestActivateDynamicToolModeFromServerFeatures()
    var
        MCPConfiguration: Record "MCP Configuration";
        MCPConfigCard: TestPage "MCP Config Card";
        ConfigId: Guid;
    begin
        // [GIVEN] A non-default configuration with API Tools enabled (Dynamic Tool Mode requires it) and
        // Dynamic Tool Mode off
        ConfigId := CreateMCPConfig(false, false, true, false);
        MCPConfig.EnableAPITools(ConfigId, true);
        MCPConfiguration.GetBySystemId(ConfigId);
        MCPConfigCard.OpenEdit();
        MCPConfigCard.GoToRecord(MCPConfiguration);

        // [WHEN] Activate is invoked on the Dynamic Tool Mode row
        MCPConfigCard.ServerFeatureList.First(); // API Tools
        MCPConfigCard.ServerFeatureList.Next(); // Dynamic Tool Mode
        Assert.AreEqual('Dynamic Tool Mode', MCPConfigCard.ServerFeatureList.Feature.Value, 'Not positioned on the Dynamic Tool Mode row');
        MCPConfigCard.ServerFeatureList.Activate.Invoke();

        // [THEN] The row turns Active and the configuration field is set
        Assert.AreEqual('Active', MCPConfigCard.ServerFeatureList.Status.Value, 'Dynamic Tool Mode row is not Active');
        MCPConfiguration.GetBySystemId(ConfigId);
        Assert.IsTrue(MCPConfiguration.EnableDynamicToolMode, 'EnableDynamicToolMode was not set');
    end;

    [Test]
    procedure TestActivateDataQueryToolsFromServerFeatures()
    var
        MCPConfiguration: Record "MCP Configuration";
        MCPConfigCard: TestPage "MCP Config Card";
        ConfigId: Guid;
    begin
        ConfigId := CreateMCPConfig(false, false, true, false);
        MCPConfig.EnableDataQueryTools(ConfigId, false);
        MCPConfiguration.GetBySystemId(ConfigId);
        MCPConfigCard.OpenEdit();
        MCPConfigCard.GoToRecord(MCPConfiguration);
        MCPConfigCard.ServerFeatureList.First(); // API Tools
        MCPConfigCard.ServerFeatureList.Next(); // Dynamic Tool Mode
        MCPConfigCard.ServerFeatureList.Next(); // Data Query Tools
        Assert.AreEqual('Data Query Tools (Preview)', MCPConfigCard.ServerFeatureList.Feature.Value, 'Not positioned on the Data Query Tools row');

        MCPConfigCard.ServerFeatureList.Activate.Invoke();

        MCPConfiguration.GetBySystemId(ConfigId);
        Assert.IsTrue(MCPConfiguration.EnableAlQueryTools, 'Data Query Tools was not enabled');
    end;

    [Test]
    procedure TestActivateAgentToolsFromServerFeatures()
    var
        MCPConfiguration: Record "MCP Configuration";
        MCPConfigCard: TestPage "MCP Config Card";
        ConfigId: Guid;
    begin
        ConfigId := CreateMCPConfig(false, false, true, false);
        MCPConfig.EnableAPITools(ConfigId, false);
        MCPConfig.EnableDataQueryTools(ConfigId, false);
        MCPConfiguration.GetBySystemId(ConfigId);
        MCPConfigCard.OpenEdit();
        MCPConfigCard.GoToRecord(MCPConfiguration);
        Assert.IsFalse(MCPConfigCard.AgentList.Visible(), 'Available Agents must be hidden without an opt-in');
        Assert.IsFalse(MCPConfigCard.SystemToolList.First(), 'Agent system tools must not appear without an opt-in');
        if not MCPConfigTestLibrary.AreAgentToolsAvailable() then begin
            Commit();
            // Invoke the same feature action that an already-open row would dispatch.
            asserterror MCPConfigTestLibrary.ActivateAgentToolsFeature(ConfigId);
            Assert.ExpectedError('Agent tools are no longer available in this environment. Reopen the configuration');
            MCPConfiguration.GetBySystemId(ConfigId);
            Assert.IsFalse(MCPConfiguration.EnableAgents, 'Rejected activation must not opt in the configuration');
            exit;
        end;

        GoToAgentToolsFeature(MCPConfigCard);
        MCPConfigCard.ServerFeatureList.Activate.Invoke();

        Assert.AreEqual('Active', MCPConfigCard.ServerFeatureList.Status.Value, 'Agent Tools row is not Active');
        Assert.IsTrue(MCPConfigCard.AgentList.Visible(), 'Available Agents should be visible');
        MCPConfiguration.GetBySystemId(ConfigId);
        Assert.IsTrue(MCPConfiguration.EnableAgents, 'EnableAgents was not set');
        AssertConfigurationAgentCount(ConfigId, 0);
        AssertAgentSystemTools(MCPConfigCard);
    end;

    [Test]
    procedure TestTogglePageToolsFromServerFeatures()
    var
        MCPConfiguration: Record "MCP Configuration";
        MCPConfigCard: TestPage "MCP Config Card";
        ConfigId: Guid;
    begin
        // [FEATURE] [MCP] [Page Tools]
        // [SCENARIO] The Server Features page toggles available Page Tools and rejects unavailable activation.
        // [GIVEN] A configuration with all tool families disabled
        ConfigId := CreateMCPConfig(false, false, true, false);
        MCPConfig.EnableAPITools(ConfigId, false);
        MCPConfig.EnableDataQueryTools(ConfigId, false);
        MCPConfig.EnableAgents(ConfigId, false);
        Assert.IsFalse(MCPConfigTestLibrary.IsPageToolsFeatureActive(ConfigId), 'Page Tools should not be active without an opt-in');
        MCPConfiguration.GetBySystemId(ConfigId);
        // [WHEN] The configuration card is opened
        MCPConfigCard.OpenEdit();
        MCPConfigCard.GoToRecord(MCPConfiguration);
        if not MCPConfigTestLibrary.ArePageToolsAvailable() then begin
            // [THEN] No Page Tools row is shown
            Assert.IsTrue(MCPConfigCard.ServerFeatureList.Last(), 'Server Features list is empty');
            if MCPConfigTestLibrary.AreAgentToolsAvailable() then
                Assert.AreEqual('Agent Tools (Preview)', MCPConfigCard.ServerFeatureList.Feature.Value, 'Page Tools should not be shown when unavailable')
            else
                Assert.AreEqual('Data Query Tools (Preview)', MCPConfigCard.ServerFeatureList.Feature.Value, 'Page Tools should not be shown when unavailable');
            MCPConfigCard.Close();
            Commit();
            // [WHEN] A stale action dispatches Page Tools activation
            asserterror MCPConfigTestLibrary.SetPageToolsFeatureActive(ConfigId, true);
            // [THEN] Activation is rejected without changing the opt-in
            Assert.ExpectedError('Page tools are no longer available in this environment. Reopen the configuration');
            MCPConfiguration.GetBySystemId(ConfigId);
            Assert.IsFalse(MCPConfiguration.EnablePageTools, 'Rejected activation must not opt in the configuration');
            exit;
        end;
        // [THEN] Available Page Tools are shown as inactive
        Assert.IsTrue(MCPConfigCard.ServerFeatureList.Last(), 'Page Tools row is missing');
        Assert.AreEqual('Page Tools (Preview)', MCPConfigCard.ServerFeatureList.Feature.Value, 'Not positioned on the Page Tools row');
        Assert.AreEqual('Inactive', MCPConfigCard.ServerFeatureList.Status.Value, 'Page Tools should initially be inactive');
        Assert.IsFalse(MCPConfigCard.SystemToolList.First(), 'No system tools should be active');

        // [WHEN] Page Tools are activated
        MCPConfigCard.ServerFeatureList.Activate.Invoke();

        // [THEN] The opt-in and active tools reflect activation
        MCPConfigCard.ServerFeatureList.Last();
        Assert.AreEqual('Active', MCPConfigCard.ServerFeatureList.Status.Value, 'Page Tools row is not Active');
        Assert.IsFalse(MCPConfigCard.ServerFeatureList.Configure.Enabled(), 'Page Tools should not expose settings');
        MCPConfiguration.GetBySystemId(ConfigId);
        Assert.IsTrue(MCPConfiguration.EnablePageTools, 'EnablePageTools was not set');
        AssertPageSystemTools(MCPConfigCard);

        // [WHEN] Page Tools are deactivated
        MCPConfigCard.ServerFeatureList.Deactivate.Invoke();

        // [THEN] The opt-in is cleared and page tools are removed
        MCPConfigCard.ServerFeatureList.Last();
        Assert.AreEqual('Inactive', MCPConfigCard.ServerFeatureList.Status.Value, 'Page Tools row is not Inactive');
        MCPConfiguration.GetBySystemId(ConfigId);
        Assert.IsFalse(MCPConfiguration.EnablePageTools, 'EnablePageTools was not cleared');
        Assert.IsFalse(MCPConfigCard.SystemToolList.First(), 'Page system tools should be removed after deactivation');
    end;

    [Test]
    procedure TestPageSystemToolsMatchAvailability()
    var
        MCPConfiguration: Record "MCP Configuration";
        MCPConfigCard: TestPage "MCP Config Card";
        ConfigId: Guid;
    begin
        // [FEATURE] [MCP] [Page Tools]
        // [SCENARIO] Saved Page Tools opt-ins expose tools only when available and can always be cleared.
        // [GIVEN] A configuration with only Page Tools enabled
        ConfigId := CreateMCPConfig(false, false, true, false);
        MCPConfig.EnableAPITools(ConfigId, false);
        MCPConfig.EnableDataQueryTools(ConfigId, false);
        MCPConfig.EnableAgents(ConfigId, false);
        MCPConfig.EnablePageTools(ConfigId, true);
        Assert.AreEqual(MCPConfigTestLibrary.ArePageToolsAvailable(), MCPConfigTestLibrary.IsPageToolsFeatureActive(ConfigId), 'Effective Page Tools activation should match availability for a saved opt-in');
        MCPConfiguration.GetBySystemId(ConfigId);
        // [WHEN] The configuration card is opened
        MCPConfigCard.OpenView();
        MCPConfigCard.GoToRecord(MCPConfiguration);

        // [THEN] Tool visibility follows availability while the saved opt-in is preserved
        if MCPConfigTestLibrary.ArePageToolsAvailable() then
            AssertPageSystemTools(MCPConfigCard)
        else
            Assert.IsFalse(MCPConfigCard.SystemToolList.First(), 'Page system tools should not be shown when unavailable');
        MCPConfigCard.Close();

        MCPConfiguration.GetBySystemId(ConfigId);
        Assert.IsTrue(MCPConfiguration.EnablePageTools, 'Opening the card should preserve the Page Tools setting');

        // [WHEN] Page Tools are deactivated through the feature
        MCPConfigTestLibrary.SetPageToolsFeatureActive(ConfigId, false);

        // [THEN] The opt-in is cleared regardless of availability
        MCPConfiguration.GetBySystemId(ConfigId);
        Assert.IsFalse(MCPConfiguration.EnablePageTools, 'Page Tools deactivation should clear the saved opt-in regardless of availability');
        Assert.IsFalse(MCPConfigTestLibrary.IsPageToolsFeatureActive(ConfigId), 'Page Tools should not be active after deactivation');
    end;

    [Test]
    procedure TestServerFeaturesListHiddenOnDefaultConfiguration()
    var
        MCPConfiguration: Record "MCP Configuration";
        MCPConfigCard: TestPage "MCP Config Card";
    begin
        // [GIVEN] The default configuration
        MCPConfiguration.Get('');

        // [WHEN] The configuration card is opened
        MCPConfigCard.OpenEdit();
        MCPConfigCard.GoToRecord(MCPConfiguration);

        // [THEN] The Server Features list is not shown
        Assert.IsFalse(MCPConfigCard.ServerFeatureList.Visible(), 'Server Features list should be hidden on the default configuration');
    end;

    #endregion

    #region Connection String

    [Test]
    procedure TestConnectionStringOnPremDoesNotContainTenantIdOrEnvironmentName()
    var
        ConfigName: Text[100];
        ConnectionString: Text;
    begin
        // [GIVEN] A configuration name (test environment runs as on-prem)
        ConfigName := CopyStr(Format(CreateGuid()), 1, 100);

        // [WHEN] Connection string is generated
        ConnectionString := MCPConfigTestLibrary.GenerateConnectionString(ConfigName);

        // [THEN] Connection string contains the configuration name and company
        Assert.IsTrue(ConnectionString.Contains('"ConfigurationName": "' + ConfigName + '"'), 'ConfigurationName not found in connection string');
        Assert.IsTrue(ConnectionString.Contains('"Company": "' + CompanyName() + '"'), 'Company not found in connection string');

        // [THEN] Connection string does not contain TenantId or EnvironmentName headers
        Assert.IsFalse(ConnectionString.Contains('"TenantId"'), 'TenantId should not be present in on-prem connection string');
        Assert.IsFalse(ConnectionString.Contains('"EnvironmentName"'), 'EnvironmentName should not be present in on-prem connection string');

        // [THEN] Connection string URL contains /mcp suffix
        Assert.IsTrue(ConnectionString.Contains('/mcp'), 'On-prem URL should contain /mcp suffix');
    end;

    [Test]
    procedure TestConnectionStringWithAsciiConfigNameIsNotEncoded()
    var
        ConfigName: Text[100];
        ConnectionString: Text;
    begin
        // [GIVEN] A pure-ASCII configuration name
        ConfigName := CopyStr('ascii-' + Format(CreateGuid()), 1, 100);

        // [WHEN] Connection string is generated
        ConnectionString := MCPConfigTestLibrary.GenerateConnectionString(ConfigName);

        // [THEN] Configuration name is emitted verbatim, with no base64 wrapper anywhere
        Assert.IsTrue(ConnectionString.Contains('"ConfigurationName": "' + ConfigName + '"'), 'ASCII ConfigurationName should be emitted verbatim');
        Assert.IsFalse(ConnectionString.Contains('=?base64?'), 'ASCII connection string must not contain a base64 wrapper');
    end;

    [Test]
    procedure TestConnectionStringWithNonAsciiConfigNameIsBase64Encoded()
    var
        Base64Convert: Codeunit "Base64 Convert";
        ConfigName: Text[100];
        ConnectionString: Text;
        ExpectedEncodedValue: Text;
    begin
        // [GIVEN] A configuration name containing non-ASCII characters
        ConfigName := CopyStr('München-Ñoño-' + Format(CreateGuid()), 1, 100);

        // [WHEN] Connection string is generated
        ConnectionString := MCPConfigTestLibrary.GenerateConnectionString(ConfigName);

        // [THEN] ConfigurationName is wrapped as "=?base64?<utf8-base64>?="
        ExpectedEncodedValue := '=?base64?' + Base64Convert.ToBase64(ConfigName, TextEncoding::UTF8) + '?=';
        Assert.IsTrue(ConnectionString.Contains('"ConfigurationName": "' + ExpectedEncodedValue + '"'), 'Non-ASCII ConfigurationName should be base64-encoded per MCP spec');

        // [THEN] The raw non-ASCII value is not emitted as a header value
        Assert.IsFalse(ConnectionString.Contains('"ConfigurationName": "' + ConfigName + '"'), 'Raw non-ASCII ConfigurationName must not be emitted');
    end;

    [Test]
    procedure TestEncodeForMCPHeaderIfNonAsciiHelper()
    var
        Base64Convert: Codeunit "Base64 Convert";
        AsciiValue: Text;
        NonAsciiValue: Text;
    begin
        // [GIVEN] ASCII and non-ASCII inputs
        AsciiValue := 'CRONUS-Test-Company';
        NonAsciiValue := 'München GmbH';

        // [THEN] ASCII input is returned unchanged
        Assert.AreEqual(AsciiValue, MCPConfigTestLibrary.EncodeForMCPHeaderIfNonAscii(AsciiValue), 'ASCII value should be returned unchanged');

        // [THEN] Non-ASCII input is wrapped as "=?base64?<utf8-base64>?="
        Assert.AreEqual('=?base64?' + Base64Convert.ToBase64(NonAsciiValue, TextEncoding::UTF8) + '?=', MCPConfigTestLibrary.EncodeForMCPHeaderIfNonAscii(NonAsciiValue), 'Non-ASCII value should be base64-encoded per MCP spec');

        // [THEN] Empty input is returned unchanged (no non-ASCII chars)
        Assert.AreEqual('', MCPConfigTestLibrary.EncodeForMCPHeaderIfNonAscii(''), 'Empty value should be returned unchanged');
    end;

    #endregion

    #region Helpers

    local procedure SetChatCapabilityStatus(Status: Enum "Copilot Status")
    var
        AllObjWithCaption: Record AllObjWithCaption;
        CopilotTestLibrary: Codeunit "Copilot Test Library";
    begin
        AllObjWithCaption.Get(AllObjWithCaption."Object Type"::Codeunit, Codeunit::"Copilot Capability");
        CopilotTestLibrary.RegisterCopilotCapabilityWithAppId(Enum::"Copilot Capability"::Chat, AllObjWithCaption."App ID");
        CopilotTestLibrary.SetCopilotStatus(Enum::"Copilot Capability"::Chat, AllObjWithCaption."App ID", Status);
    end;

    local procedure CreateClientMapping(ConfigId: Guid; Pattern: Text[250]): Integer
    var
        Mapping: Record "MCP Client Config. Mapping";
    begin
        Mapping."Configuration ID" := ConfigId;
        Mapping.Pattern := Pattern;
        Mapping.Insert(true);
        exit(Mapping."Entry No.");
    end;

    local procedure AssertEmptyConfigurationWarning(ConfigId: Guid; ExpectedCount: Integer)
    var
        TempMCPConfigWarning: Record "MCP Config Warning";
    begin
        MCPConfig.FindWarningsForConfiguration(ConfigId, TempMCPConfigWarning);
#pragma warning disable AA0210
        TempMCPConfigWarning.SetRange("Warning Type", TempMCPConfigWarning."Warning Type"::"Empty Configuration");
#pragma warning restore AA0210
        TempMCPConfigWarning.SetRange("Config Id", ConfigId);
        Assert.RecordCount(TempMCPConfigWarning, ExpectedCount);
    end;

    local procedure CreateMCPConfig(Active: Boolean; DynamicToolMode: Boolean; AllowCreateUpdateDeleteTools: Boolean; DiscoverReadOnlyObjects: Boolean): Guid
    var
        MCPConfiguration: Record "MCP Configuration";
    begin
        MCPConfiguration.Name := CopyStr(Format(CreateGuid()), 1, 100);
        MCPConfiguration.Description := CopyStr(Any.AlphabeticText(100), 1, 100);
        MCPConfiguration.Active := Active;
        MCPConfiguration.EnableDynamicToolMode := DynamicToolMode;
        MCPConfiguration.AllowProdChanges := AllowCreateUpdateDeleteTools;
        MCPConfiguration.DiscoverReadOnlyObjects := DiscoverReadOnlyObjects;
        MCPConfiguration.Insert();
        exit(MCPConfiguration.SystemId);
    end;

    local procedure CreateMCPConfigTool(ConfigId: Guid): Guid
    var
        MCPConfigurationTool: Record "MCP Configuration Tool";
    begin
        MCPConfigurationTool.ID := ConfigId;
        MCPConfigurationTool."Object Id" := Any.IntegerInRange(1, 100);
        MCPConfigurationTool."Object Type" := MCPConfigurationTool."Object Type"::Page;
        MCPConfigurationTool."Allow Read" := true;
        MCPConfigurationTool."Allow Create" := false;
        MCPConfigurationTool."Allow Modify" := false;
        MCPConfigurationTool."Allow Delete" := false;
        MCPConfigurationTool."Allow Bound Actions" := false;
        MCPConfigurationTool."API Version" := 'v2.0';
        MCPConfigurationTool.Insert();
        exit(MCPConfigurationTool.SystemId);
    end;

    local procedure CreateMCPQueryConfigTool(ConfigId: Guid): Guid
    var
        MCPConfigurationTool: Record "MCP Configuration Tool";
    begin
        MCPConfigurationTool.ID := ConfigId;
        MCPConfigurationTool."Object Id" := Any.IntegerInRange(1, 100);
        MCPConfigurationTool."Object Type" := MCPConfigurationTool."Object Type"::Query;
        MCPConfigurationTool."Allow Read" := true;
        MCPConfigurationTool."Allow Create" := false;
        MCPConfigurationTool."Allow Modify" := false;
        MCPConfigurationTool."Allow Delete" := false;
        MCPConfigurationTool."Allow Bound Actions" := false;
        MCPConfigurationTool.Insert();
        exit(MCPConfigurationTool.SystemId);
    end;

    local procedure CreateMCPCodeunitConfigTool(ConfigId: Guid): Guid
    var
        MCPConfigurationTool: Record "MCP Configuration Tool";
    begin
        MCPConfigurationTool.ID := ConfigId;
        MCPConfigurationTool."Object Id" := Any.IntegerInRange(1, 100);
        MCPConfigurationTool."Object Type" := MCPConfigurationTool."Object Type"::Codeunit;
        MCPConfigurationTool."Allow Read" := false;
        MCPConfigurationTool."Allow Create" := false;
        MCPConfigurationTool."Allow Modify" := false;
        MCPConfigurationTool."Allow Delete" := false;
        MCPConfigurationTool."Allow Bound Actions" := false;
        MCPConfigurationTool.Insert();
        exit(MCPConfigurationTool.SystemId);
    end;

    local procedure InsertConfigurationAgent(ConfigId: Guid; AgentId: Guid; AgentName: Text[80])
    var
        MCPConfigurationAgent: Record "MCP Configuration Agent";
    begin
        MCPConfigurationAgent.ID := ConfigId;
        MCPConfigurationAgent."Agent ID" := AgentId;
        MCPConfigurationAgent."Agent Name" := AgentName;
        MCPConfigurationAgent.Insert();
    end;

    local procedure AssertConfigurationAgentCount(ConfigId: Guid; ExpectedCount: Integer)
    var
        MCPConfigurationAgent: Record "MCP Configuration Agent";
    begin
        MCPConfigurationAgent.SetRange(ID, ConfigId);
        Assert.AreEqual(ExpectedCount, MCPConfigurationAgent.Count(), 'Unexpected configured agent count');
    end;

    local procedure GoToAgentToolsFeature(var MCPConfigCard: TestPage "MCP Config Card")
    begin
        Assert.IsTrue(MCPConfigCard.ServerFeatureList.First(), 'Server Features list is empty');
        while MCPConfigCard.ServerFeatureList.Feature.Value <> 'Agent Tools (Preview)' do
            if not MCPConfigCard.ServerFeatureList.Next() then
                Error('Agent Tools row is missing.');
    end;

    local procedure AssertAgentSystemTools(var MCPConfigCard: TestPage "MCP Config Card")
    var
        ExpectedSystemTools: Dictionary of [Text, Text];
        ToolName: Text;
        ToolCount: Integer;
    begin
        MCPConfigTestLibrary.GetAgentSystemTools(ExpectedSystemTools);
        if MCPConfigCard.SystemToolList.First() then
            repeat
                ToolCount += 1;
                ToolName := MCPConfigCard.SystemToolList."Tool Name".Value;
                Assert.IsTrue(ExpectedSystemTools.ContainsKey(ToolName), 'Unexpected active system tool: ' + ToolName);
                Assert.AreEqual(ExpectedSystemTools.Get(ToolName), MCPConfigCard.SystemToolList."Tool Description".Value, 'Agent system tool description mismatch');
            until not MCPConfigCard.SystemToolList.Next();

        Assert.AreEqual(ExpectedSystemTools.Count(), ToolCount, 'Unexpected Active System Tools count');
    end;

    local procedure AssertPageSystemTools(var MCPConfigCard: TestPage "MCP Config Card")
    var
        ExpectedSystemTools: Dictionary of [Text, Text];
        ToolName: Text;
        ToolCount: Integer;
    begin
        MCPConfigTestLibrary.GetPageSystemTools(ExpectedSystemTools);
        if MCPConfigCard.SystemToolList.First() then
            repeat
                ToolCount += 1;
                ToolName := MCPConfigCard.SystemToolList."Tool Name".Value;
                Assert.IsTrue(ExpectedSystemTools.ContainsKey(ToolName), 'Unexpected active system tool: ' + ToolName);
                Assert.AreEqual(ExpectedSystemTools.Get(ToolName), MCPConfigCard.SystemToolList."Tool Description".Value, 'Page system tool description mismatch');
            until not MCPConfigCard.SystemToolList.Next();

        Assert.AreEqual(ExpectedSystemTools.Count(), ToolCount, 'Unexpected Active System Tools count');
    end;

    local procedure EnsureSystemDefaultExists()
    var
        MCPConfiguration: Record "MCP Configuration";
    begin
        if MCPConfiguration.Get('') then
            exit;
        MCPConfiguration.Name := '';
        MCPConfiguration.Description := 'Default MCP configuration';
        MCPConfiguration.Active := true;
        MCPConfiguration.EnableDynamicToolMode := true;
        MCPConfiguration.DiscoverReadOnlyObjects := true;
        MCPConfiguration.AllowProdChanges := true;
        MCPConfiguration.Default := true;
        MCPConfiguration.Insert();
    end;

    #endregion

    #region Handlers

    [ModalPageHandler]
    procedure CreateScopedClientMapping(var MappingEditor: TestPage "MCP Client Mapping Editor")
    begin
        MappingEditor.Name.AssertEquals(ExpectedConfigurationName);
        Assert.IsFalse(MappingEditor.Mappings.First(), 'The editor must hide mappings for other configurations.');
        MappingEditor.Mappings.New();
        MappingEditor.Mappings.Pattern.SetValue('New scoped client');
        MappingEditor.OK().Invoke();
    end;

    [ModalPageHandler]
    procedure UpdateScopedClientMapping(var MappingEditor: TestPage "MCP Client Mapping Editor")
    begin
        MappingEditor.Name.AssertEquals(ExpectedConfigurationName);
        Assert.IsTrue(MappingEditor.Mappings.First(), 'The editor must show the selected configuration mapping.');
        MappingEditor.Mappings.Pattern.AssertEquals('Selected client');
        Assert.IsFalse(MappingEditor.Mappings.GoToKey(ExpectedOtherMappingEntryNo), 'The editor must hide mappings for other configurations.');
        MappingEditor.Mappings.First();
        MappingEditor.Mappings.Pattern.SetValue('Updated scoped client');
        MappingEditor.OK().Invoke();
    end;

    [ModalPageHandler]
    procedure DeleteScopedClientMapping(var MappingEditor: TestPage "MCP Client Mapping Editor")
    begin
        MappingEditor.Name.AssertEquals(ExpectedConfigurationName);
        Assert.IsTrue(MappingEditor.Mappings.First(), 'The editor must show the selected configuration mapping.');
        MappingEditor.Mappings.Pattern.AssertEquals('Selected client');
        MappingEditor.Mappings.RemoveMapping.Invoke();
        Assert.IsFalse(MappingEditor.Mappings.First(), 'The editor must not expose another configuration after deletion.');
        MappingEditor.OK().Invoke();
    end;

    [ConfirmHandler]
    procedure ConfirmRemoveClientMapping(Question: Text[1024]; var Reply: Boolean)
    begin
        Assert.AreEqual('Remove the client mapping for Selected client?', Question, 'Only the selected client mapping may be removed.');
        Reply := true;
    end;

    [PageHandler]
    procedure EmptyConfigurationCardHandler(var MCPConfigCard: TestPage "MCP Config Card")
    begin
        MCPConfigCard.Name.AssertEquals(ExpectedConfigurationName);
    end;

    [PageHandler]
    procedure EmptyConfigurationWarningListHandler(var MCPConfigWarningList: TestPage "MCP Config Warning List")
    begin
        MCPConfigWarningList."Warning Message".AssertEquals('This configuration does not expose any usable tools.');
    end;

    [ConfirmHandler]
    procedure SkipConfigurationWarningReview(Question: Text[1024]; var Reply: Boolean)
    begin
        Assert.AreEqual('The configuration is invalid and may not work as expected. Do you want to review warnings before activating?', Question, 'Unexpected confirmation.');
        Reply := false;
    end;

    [ConfirmHandler]
    procedure ReviewConfigurationWarnings(Question: Text[1024]; var Reply: Boolean)
    begin
        Assert.AreEqual('The configuration is invalid and may not work as expected. Do you want to review warnings before activating?', Question, 'Unexpected confirmation.');
        Reply := true;
    end;


    [ModalPageHandler]
    procedure LookupAPIObjectsOKHandler(var MCPAPIObjectLookup: TestPage "MCP API Object Lookup")
    begin
        MCPAPIObjectLookup.First();
        MCPAPIObjectLookup.OK().Invoke();
    end;

    [ModalPageHandler]
    procedure LookupAPIPublisherOKHandler(var MCPAPIPublisherLookup: TestPage "MCP API Publisher Lookup")
    begin
        MCPAPIPublisherLookup.GoToKey('mock', 'mcp');
        MCPAPIPublisherLookup.OK().Invoke();
    end;

    [ModalPageHandler]
    procedure AddToolsByAPIGroupOKHandler(var MCPToolsByAPIGroup: TestPage "MCP Tools By API Group")
    begin
        MCPToolsByAPIGroup.APIPublisher.SetValue('mock');
        MCPToolsByAPIGroup.APIGroup.SetValue('mcp');
        MCPToolsByAPIGroup.OK().Invoke();
    end;

    #endregion

    #region Client Mappings

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    [HandlerFunctions('CreateScopedClientMapping')]
    procedure TestCardCreatesMappingForSelectedConfiguration()
    var
        Configuration: Record "MCP Configuration";
        Mapping: Record "MCP Client Config. Mapping";
        ConfigurationCard: TestPage "MCP Config Card";
        OtherConfigId: Guid;
        OtherMappingEntryNo: Integer;
    begin
        // [GIVEN] A configuration without mappings and another configuration with a mapping
        Configuration.GetBySystemId(CreateMCPConfig(true, false, false, false));
        OtherConfigId := CreateMCPConfig(true, false, false, false);
        OtherMappingEntryNo := CreateClientMapping(OtherConfigId, 'Other client');
        ExpectedConfigurationName := Configuration.Name;

        // [WHEN] A mapping is created from the selected configuration card
        ConfigurationCard.OpenEdit();
        ConfigurationCard.GoToRecord(Configuration);
        ConfigurationCard.ManageClientMappings.Invoke();
        ConfigurationCard.Close();

        // [THEN] The new mapping belongs to the selected configuration and the other mapping is unchanged
        Mapping.SetRange("Configuration ID", Configuration.SystemId);
        Assert.RecordCount(Mapping, 1);
        Mapping.FindFirst();
        Mapping.TestField(Pattern, 'New scoped client');
        Mapping.Get(OtherMappingEntryNo);
        Mapping.TestField("Configuration ID", OtherConfigId);
        Mapping.TestField(Pattern, 'Other client');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    [HandlerFunctions('UpdateScopedClientMapping')]
    procedure TestListEditsMappingForSelectedConfiguration()
    var
        Configuration: Record "MCP Configuration";
        Mapping: Record "MCP Client Config. Mapping";
        ConfigurationList: TestPage "MCP Config List";
        OtherConfigId: Guid;
        MappingEntryNo: Integer;
        OtherMappingEntryNo: Integer;
    begin
        // [GIVEN] Two configurations with their own client mappings
        Configuration.GetBySystemId(CreateMCPConfig(true, false, false, false));
        OtherConfigId := CreateMCPConfig(true, false, false, false);
        MappingEntryNo := CreateClientMapping(Configuration.SystemId, 'Selected client');
        OtherMappingEntryNo := CreateClientMapping(OtherConfigId, 'Other client');
        ExpectedConfigurationName := Configuration.Name;
        ExpectedOtherMappingEntryNo := OtherMappingEntryNo;

        // [WHEN] The selected configuration's mapping is edited from the configuration list
        ConfigurationList.OpenView();
        ConfigurationList.GoToRecord(Configuration);
        ConfigurationList.ManageClientMappings.Invoke();
        ConfigurationList.Close();

        // [THEN] Only the selected configuration's mapping is updated
        Mapping.SetRange("Configuration ID", Configuration.SystemId);
        Assert.RecordCount(Mapping, 1);
        Mapping.Get(MappingEntryNo);
        Mapping.TestField("Configuration ID", Configuration.SystemId);
        Mapping.TestField(Pattern, 'Updated scoped client');
        Mapping.SetRange("Configuration ID", OtherConfigId);
        Assert.RecordCount(Mapping, 1);
        Mapping.Get(OtherMappingEntryNo);
        Mapping.TestField("Configuration ID", OtherConfigId);
        Mapping.TestField(Pattern, 'Other client');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    [HandlerFunctions('DeleteScopedClientMapping,ConfirmRemoveClientMapping')]
    procedure TestListDeletesOnlySelectedConfigurationMapping()
    var
        Configuration: Record "MCP Configuration";
        Mapping: Record "MCP Client Config. Mapping";
        ConfigurationList: TestPage "MCP Config List";
        OtherConfigId: Guid;
        MappingEntryNo: Integer;
        OtherMappingEntryNo: Integer;
    begin
        // [GIVEN] Two configurations with their own client mappings
        Configuration.GetBySystemId(CreateMCPConfig(true, false, false, false));
        OtherConfigId := CreateMCPConfig(true, false, false, false);
        MappingEntryNo := CreateClientMapping(Configuration.SystemId, 'Selected client');
        OtherMappingEntryNo := CreateClientMapping(OtherConfigId, 'Other client');
        ExpectedConfigurationName := Configuration.Name;

        // [WHEN] The selected configuration's mapping is removed from the configuration list
        ConfigurationList.OpenView();
        ConfigurationList.GoToRecord(Configuration);
        ConfigurationList.ManageClientMappings.Invoke();
        ConfigurationList.Close();

        // [THEN] The selected mapping is removed and the other configuration's mapping is unchanged
        Assert.IsFalse(Mapping.Get(MappingEntryNo), 'The selected client mapping must be deleted.');
        Mapping.Get(OtherMappingEntryNo);
        Mapping.TestField("Configuration ID", OtherConfigId);
        Mapping.TestField(Pattern, 'Other client');
    end;

    #endregion

    #region Copilot Configuration

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure TestCopilotProvisioningCreatesOnlyPageTools()
    var
        Configuration: Record "MCP Configuration";
        DefaultConfiguration: Record "MCP Configuration";
        Mapping: Record "MCP Client Config. Mapping";
        ConfigurationCount: Integer;
        OtherMappingEntryNo: Integer;
    begin
        // [FEATURE] [MCP] [Copilot]
        // [SCENARIO] Provisioning creates a Page Tools-only configuration without changing the designated default.
        // [GIVEN] No Copilot route, an unrelated mapping, and a designated default
        InitializeCopilotTest();
        OtherMappingEntryNo := CreateCopilotTestMapping(CreateMCPConfig(false, false, false, false), 'unrelated-client');
        EnsureSystemDefaultExists();
        DefaultConfiguration.GetBySystemId(CreateMCPConfig(true, false, false, false));
        MCPConfig.SetAsDefaultConfiguration(DefaultConfiguration.SystemId);
        ConfigurationCount := Configuration.Count();

        // [WHEN] Copilot is provisioned in SaaS
        CreateCopilotConfigurationInSaaS();

        // [THEN] One new configuration exposes only Page Tools and unrelated routing is preserved
        GetCopilotTestMapping(Mapping);
        Configuration.GetBySystemId(Mapping."Configuration ID");
        AssertPageToolsOnlyCopilotConfiguration(Configuration);
        Assert.AreEqual(ConfigurationCount + 1, Configuration.Count(), 'Provisioning must create one configuration');
        DefaultConfiguration.GetBySystemId(DefaultConfiguration.SystemId);
        DefaultConfiguration.TestField(Default, true);
        Mapping.Get(OtherMappingEntryNo);
        Mapping.TestField(Pattern, 'unrelated-client');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure TestCopilotProvisioningIsIdempotent()
    var
        Configuration: Record "MCP Configuration";
        Mapping: Record "MCP Client Config. Mapping";
        ConfigId: Guid;
        ConfigurationModifiedAt: DateTime;
        MappingModifiedAt: DateTime;
        ConfigurationCount: Integer;
        MappingEntryNo: Integer;
    begin
        // [FEATURE] [MCP] [Copilot]
        // [SCENARIO] Repeated provisioning reuses a dedicated active target without modifying it.
        // [GIVEN] A provisioned Copilot configuration
        InitializeCopilotTest();
        CreateCopilotConfigurationInSaaS();
        GetCopilotTestMapping(Mapping);
        ConfigId := Mapping."Configuration ID";
        MappingEntryNo := Mapping."Entry No.";
        MappingModifiedAt := Mapping.SystemModifiedAt;
        Configuration.GetBySystemId(ConfigId);
        ConfigurationModifiedAt := Configuration.SystemModifiedAt;
        ConfigurationCount := Configuration.Count();

        // [WHEN] Provisioning runs again
        CreateCopilotConfigurationInSaaS();

        // [THEN] Neither the configuration nor its mapping is replaced or modified
        GetCopilotTestMapping(Mapping);
        Mapping.TestField("Entry No.", MappingEntryNo);
        Mapping.TestField("Configuration ID", ConfigId);
        Assert.AreEqual(MappingModifiedAt, Mapping.SystemModifiedAt, 'The mapping must not be modified');
        Configuration.GetBySystemId(ConfigId);
        Assert.AreEqual(ConfigurationModifiedAt, Configuration.SystemModifiedAt, 'The configuration must not be modified');
        Assert.AreEqual(ConfigurationCount, Configuration.Count(), 'Repeat provisioning must not create another configuration');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure TestCopilotProvisioningReactivatesDedicatedConfiguration()
    var
        Configuration: Record "MCP Configuration";
        Tool: Record "MCP Configuration Tool";
        Mapping: Record "MCP Client Config. Mapping";
        ConfigId: Guid;
        OtherConfigId: Guid;
        OtherMappingEntryNo: Integer;
        ToolId: Guid;
    begin
        // [FEATURE] [MCP] [Copilot]
        // [SCENARIO] An inactive dedicated target is reactivated without changing its tools or mapping.
        // [GIVEN] An inactive mapped configuration with custom selections and an unrelated route elsewhere
        ConfigId := CreateCopilotTestConfiguration(false);
        MCPConfig.EnablePageTools(ConfigId, false);
        MCPConfig.EnableAPITools(ConfigId, true);
        MCPConfig.EnableDynamicToolMode(ConfigId, true);
        MCPConfig.EnableDiscoverReadOnlyObjects(ConfigId, true);
        MCPConfig.EnableDataQueryTools(ConfigId, true);
        MCPConfig.EnableAgents(ConfigId, true);
        ToolId := MCPConfig.CreateAPITool(ConfigId, Page::"Mock API", false);
        OtherConfigId := CreateMCPConfig(false, false, false, false);
        OtherMappingEntryNo := CreateClientMapping(OtherConfigId, 'COPILOT-COWORK-SPECIAL');
        GetCopilotTestMapping(Mapping);
        Mapping.Validate(Pattern, 'COPILOT-COWORK');
        Mapping.Modify(true);

        // [WHEN] Copilot is provisioned in SaaS
        CreateCopilotConfigurationInSaaS();

        // [THEN] The same configuration is reactivated with its selections and tools preserved
        Configuration.GetBySystemId(ConfigId);
        Configuration.TestField(Active, true);
        Configuration.TestField(Description, 'Preserved description');
        Configuration.TestField(EnablePageTools, false);
        Configuration.TestField(EnableApiTools, true);
        Configuration.TestField(EnableDynamicToolMode, true);
        Configuration.TestField(DiscoverReadOnlyObjects, true);
        Configuration.TestField(EnableAlQueryTools, true);
        Configuration.TestField(EnableAgents, true);
        Tool.GetBySystemId(ToolId);
        AssertCopilotMapping(ConfigId);
        Mapping.Get(OtherMappingEntryNo);
        Mapping.TestField("Configuration ID", OtherConfigId);
        Mapping.TestField(Pattern, 'COPILOT-COWORK-SPECIAL');
        GetCopilotTestMapping(Mapping);
        Mapping.TestField(Pattern, 'COPILOT-COWORK');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure TestCopilotProvisioningReusesRenamedConfiguration()
    var
        Configuration: Record "MCP Configuration";
        RenamedConfiguration: Record "MCP Configuration";
        OriginalConfigId: Guid;
        ConfigurationCount: Integer;
        RenamedName: Text[100];
    begin
        // [FEATURE] [MCP] [Copilot]
        // [SCENARIO] Renaming a mapped configuration does not change its Copilot role.
        // [GIVEN] An inactive mapped configuration renamed by an administrator
        OriginalConfigId := CreateCopilotTestConfiguration(false);
        MCPConfig.EnablePageTools(OriginalConfigId, false);
        RenamedConfiguration.GetBySystemId(OriginalConfigId);
        RenamedName := CopyStr('Renamed ' + Format(CreateGuid()), 1, MaxStrLen(RenamedName));
        RenamedConfiguration.Rename(RenamedName);
        ConfigurationCount := Configuration.Count();

        // [WHEN] Copilot is provisioned in SaaS
        CreateCopilotConfigurationInSaaS();

        // [THEN] The renamed configuration is reused without replacing its selections
        Configuration.GetBySystemId(OriginalConfigId);
        Configuration.TestField(Name, RenamedName);
        Configuration.TestField(Active, true);
        Configuration.TestField(EnablePageTools, false);
        Assert.AreEqual(ConfigurationCount, Configuration.Count(), 'Renaming must not cause another configuration to be created');
        AssertCopilotMapping(OriginalConfigId);
        Assert.IsTrue(MCPConfigTestLibrary.IsCopilotConfiguration(Configuration), 'The renamed mapped configuration must retain its Copilot role');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure TestCopilotProvisioningPreservesActiveSharedConfiguration()
    var
        Configuration: Record "MCP Configuration";
        Mapping: Record "MCP Client Config. Mapping";
        ConfigId: Guid;
        ModifiedAt: DateTime;
        MappingModifiedAt: DateTime;
        ConfigurationCount: Integer;
        MappingEntryNo: Integer;
        OtherMappingEntryNo: Integer;
    begin
        // [FEATURE] [MCP] [Copilot]
        // [SCENARIO] An active shared target is reused even when Page Tools are disabled.
        // [GIVEN] An active mapped configuration shared with another client
        ConfigId := CreateCopilotTestConfiguration(true);
        MCPConfig.EnablePageTools(ConfigId, false);
        OtherMappingEntryNo := CreateClientMapping(ConfigId, 'other-client');
        Configuration.GetBySystemId(ConfigId);
        ModifiedAt := Configuration.SystemModifiedAt;
        ConfigurationCount := Configuration.Count();
        GetCopilotTestMapping(Mapping);
        MappingEntryNo := Mapping."Entry No.";
        MappingModifiedAt := Mapping.SystemModifiedAt;

        // [WHEN] Copilot is provisioned in SaaS
        CreateCopilotConfigurationInSaaS();

        // [THEN] The configuration, its tools, and both routes are left unchanged
        Configuration.GetBySystemId(ConfigId);
        Configuration.TestField(Active, true);
        Configuration.TestField(EnablePageTools, false);
        Assert.AreEqual(ModifiedAt, Configuration.SystemModifiedAt, 'An active shared target must not be modified');
        Assert.AreEqual(ConfigurationCount, Configuration.Count(), 'An active shared target must not be replaced');
        GetCopilotTestMapping(Mapping);
        Mapping.TestField("Entry No.", MappingEntryNo);
        Mapping.TestField("Configuration ID", ConfigId);
        Assert.AreEqual(MappingModifiedAt, Mapping.SystemModifiedAt, 'The Copilot mapping must not be modified');
        Mapping.Get(OtherMappingEntryNo);
        Mapping.TestField("Configuration ID", ConfigId);
        Mapping.TestField(Pattern, 'other-client');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure TestCopilotProvisioningIsolatesInactiveSharedConfiguration()
    var
        OriginalConfiguration: Record "MCP Configuration";
        NewConfiguration: Record "MCP Configuration";
        Mapping: Record "MCP Client Config. Mapping";
        Tool: Record "MCP Configuration Tool";
        ConfigId: Guid;
        ToolId: Guid;
        ModifiedAt: DateTime;
        ConfigurationCount: Integer;
        CopilotMappingEntryNo: Integer;
        OtherMappingEntryNo: Integer;
    begin
        // [FEATURE] [MCP] [Copilot]
        // [SCENARIO] An inactive shared target stays inactive while Copilot gets an isolated Page Tools-only target.
        // [GIVEN] An inactive target with custom tools, a Copilot route, and another client's route
        ConfigId := CreateCopilotTestConfiguration(false);
        MCPConfig.EnablePageTools(ConfigId, false);
        MCPConfig.EnableAPITools(ConfigId, true);
        ToolId := MCPConfig.CreateAPITool(ConfigId, Page::"Mock API", false);
        OtherMappingEntryNo := CreateClientMapping(ConfigId, 'other-client');
        OriginalConfiguration.GetBySystemId(ConfigId);
        ModifiedAt := OriginalConfiguration.SystemModifiedAt;
        ConfigurationCount := NewConfiguration.Count();
        GetCopilotTestMapping(Mapping);
        CopilotMappingEntryNo := Mapping."Entry No.";

        // [WHEN] Copilot is provisioned in SaaS
        CreateCopilotConfigurationInSaaS();

        // [THEN] Only the Copilot route moves to one fresh configuration
        GetCopilotTestMapping(Mapping);
        Mapping.TestField("Entry No.", CopilotMappingEntryNo);
        Assert.AreNotEqual(ConfigId, Mapping."Configuration ID", 'Copilot must move away from the inactive shared target');
        NewConfiguration.GetBySystemId(Mapping."Configuration ID");
        AssertPageToolsOnlyCopilotConfiguration(NewConfiguration);
        Assert.AreEqual(ConfigurationCount + 1, NewConfiguration.Count(), 'Isolation must create exactly one configuration');
        OriginalConfiguration.GetBySystemId(ConfigId);
        OriginalConfiguration.TestField(Active, false);
        OriginalConfiguration.TestField(EnablePageTools, false);
        OriginalConfiguration.TestField(EnableApiTools, true);
        OriginalConfiguration.TestField(Description, 'Preserved description');
        Assert.AreEqual(ModifiedAt, OriginalConfiguration.SystemModifiedAt, 'The original configuration must not be modified');
        Tool.GetBySystemId(ToolId);
        Tool.TestField(ID, ConfigId);
        Mapping.Get(OtherMappingEntryNo);
        Mapping.TestField("Configuration ID", ConfigId);
        Mapping.TestField(Pattern, 'other-client');
        Assert.IsFalse(MCPConfigTestLibrary.IsCopilotConfiguration(OriginalConfiguration), 'The original target must lose its Copilot role after the route moves');
        Assert.IsTrue(MCPConfigTestLibrary.IsCopilotConfiguration(NewConfiguration), 'The new target must have the Copilot role');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure TestCopilotProvisioningReusesIsolatedConfiguration()
    var
        Configuration: Record "MCP Configuration";
        OriginalConfiguration: Record "MCP Configuration";
        Mapping: Record "MCP Client Config. Mapping";
        OriginalConfigId: Guid;
        ConfigId: Guid;
        ConfigurationModifiedAt: DateTime;
        MappingModifiedAt: DateTime;
        ConfigurationCount: Integer;
        MappingEntryNo: Integer;
        OtherMappingEntryNo: Integer;
    begin
        // [FEATURE] [MCP] [Copilot]
        // [SCENARIO] Provisioning converges after moving Copilot away from an inactive shared target.
        // [GIVEN] Copilot has already been moved to an isolated active target
        OriginalConfigId := CreateCopilotTestConfiguration(false);
        OtherMappingEntryNo := CreateClientMapping(OriginalConfigId, 'other-client');
        CreateCopilotConfigurationInSaaS();
        GetCopilotTestMapping(Mapping);
        ConfigId := Mapping."Configuration ID";
        MappingEntryNo := Mapping."Entry No.";
        MappingModifiedAt := Mapping.SystemModifiedAt;
        Configuration.GetBySystemId(ConfigId);
        ConfigurationModifiedAt := Configuration.SystemModifiedAt;
        ConfigurationCount := Configuration.Count();

        // [WHEN] Provisioning runs again
        CreateCopilotConfigurationInSaaS();

        // [THEN] The selected target and route are unchanged and the original remains inactive
        GetCopilotTestMapping(Mapping);
        Mapping.TestField("Entry No.", MappingEntryNo);
        Mapping.TestField("Configuration ID", ConfigId);
        Assert.AreEqual(MappingModifiedAt, Mapping.SystemModifiedAt, 'The isolated route must not be modified');
        Configuration.GetBySystemId(ConfigId);
        Assert.AreEqual(ConfigurationModifiedAt, Configuration.SystemModifiedAt, 'The isolated target must not be modified');
        Assert.AreEqual(ConfigurationCount, Configuration.Count(), 'Repeated isolation must not create further configurations');
        OriginalConfiguration.GetBySystemId(OriginalConfigId);
        OriginalConfiguration.TestField(Active, false);
        Mapping.Get(OtherMappingEntryNo);
        Mapping.TestField("Configuration ID", OriginalConfigId);
        Mapping.TestField(Pattern, 'other-client');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure TestCopilotProvisioningUsesFirstAvailableName()
    var
        FirstConfiguration: Record "MCP Configuration";
        SecondConfiguration: Record "MCP Configuration";
        FourthConfiguration: Record "MCP Configuration";
        NewConfiguration: Record "MCP Configuration";
        Mapping: Record "MCP Client Config. Mapping";
        FirstModifiedAt: DateTime;
        SecondModifiedAt: DateTime;
        FourthModifiedAt: DateTime;
    begin
        // [FEATURE] [MCP] [Copilot]
        // [SCENARIO] Existing names are skipped without adopting or changing their configurations.
        // [GIVEN] Copilot, Copilot 2, and Copilot 4 exist without a Copilot route, while Copilot 3 is free
        InitializeCopilotTest();
        FirstConfiguration.GetBySystemId(CreateUnmappedCopilotTestConfiguration('Copilot'));
        SecondConfiguration.GetBySystemId(CreateUnmappedCopilotTestConfiguration('Copilot 2'));
        FourthConfiguration.GetBySystemId(CreateUnmappedCopilotTestConfiguration('Copilot 4'));
        if NewConfiguration.Get('Copilot 3') then
            NewConfiguration.Rename(CopyStr(Format(CreateGuid()), 1, MaxStrLen(NewConfiguration.Name)));
        FirstModifiedAt := FirstConfiguration.SystemModifiedAt;
        SecondModifiedAt := SecondConfiguration.SystemModifiedAt;
        FourthModifiedAt := FourthConfiguration.SystemModifiedAt;

        // [WHEN] Copilot is provisioned in SaaS
        CreateCopilotConfigurationInSaaS();

        // [THEN] Copilot 3 is created and all colliding configurations stay unchanged
        GetCopilotTestMapping(Mapping);
        NewConfiguration.GetBySystemId(Mapping."Configuration ID");
        NewConfiguration.TestField(Name, 'Copilot 3');
        AssertPageToolsOnlyCopilotConfiguration(NewConfiguration);
        Assert.IsTrue(MCPConfigTestLibrary.IsCopilotConfiguration(NewConfiguration), 'The suffixed mapped configuration must have the Copilot role');
        FirstConfiguration.GetBySystemId(FirstConfiguration.SystemId);
        SecondConfiguration.GetBySystemId(SecondConfiguration.SystemId);
        FourthConfiguration.GetBySystemId(FourthConfiguration.SystemId);
        Assert.AreEqual(FirstModifiedAt, FirstConfiguration.SystemModifiedAt, 'The existing Copilot configuration must not be adopted or modified');
        Assert.AreEqual(SecondModifiedAt, SecondConfiguration.SystemModifiedAt, 'Copilot 2 must not be adopted or modified');
        Assert.AreEqual(FourthModifiedAt, FourthConfiguration.SystemModifiedAt, 'Copilot 4 must not be adopted or modified');
        Assert.IsFalse(MCPConfigTestLibrary.IsCopilotConfiguration(FirstConfiguration), 'The name Copilot alone must not grant the Copilot role');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure TestCopilotProvisioningIgnoresOtherRoutes()
    var
        Configuration: Record "MCP Configuration";
        Mapping: Record "MCP Client Config. Mapping";
        OtherConfigId: Guid;
        ExactMappingEntryNo: Integer;
        LongerMappingEntryNo: Integer;
    begin
        // [FEATURE] [MCP] [Copilot]
        // [SCENARIO] Another operator or a longer pattern does not identify the canonical Copilot route.
        // [GIVEN] An exact-match route and a longer prefix route on another configuration
        InitializeCopilotTest();
        OtherConfigId := CreateMCPConfig(false, false, false, false);
        ExactMappingEntryNo := CreateClientMapping(OtherConfigId, 'COPILOT-COWORK');
        LongerMappingEntryNo := CreateCopilotTestMapping(OtherConfigId, 'COPILOT-COWORK-SPECIAL');

        // [WHEN] Copilot is provisioned in SaaS
        CreateCopilotConfigurationInSaaS();

        // [THEN] A separate canonical route is created and both existing routes remain unchanged
        GetCopilotTestMapping(Mapping);
        Assert.AreNotEqual(OtherConfigId, Mapping."Configuration ID", 'Noncanonical routes must not select the target');
        Assert.IsTrue(MCPConfigTestLibrary.IsProtectedCopilotClientMapping(Mapping), 'The canonical route must be recognized');
        Mapping.Get(ExactMappingEntryNo);
        Mapping.TestField("Configuration ID", OtherConfigId);
        Mapping.TestField("Match Operator", Mapping."Match Operator"::Exact);
        Mapping.TestField(Pattern, 'COPILOT-COWORK');
        Assert.IsFalse(MCPConfigTestLibrary.IsProtectedCopilotClientMapping(Mapping), 'An exact-match operator must not identify the canonical route');
        Mapping.Get(LongerMappingEntryNo);
        Mapping.TestField("Configuration ID", OtherConfigId);
        Mapping.TestField(Pattern, 'COPILOT-COWORK-SPECIAL');
        Assert.IsFalse(MCPConfigTestLibrary.IsProtectedCopilotClientMapping(Mapping), 'A longer prefix must not identify the canonical route');
        Configuration.GetBySystemId(OtherConfigId);
        Configuration.TestField(Active, false);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure TestCopilotProvisioningInCurrentEnvironment()
    var
        Configuration: Record "MCP Configuration";
        Mapping: Record "MCP Client Config. Mapping";
        EnvironmentInformation: Codeunit "Environment Information";
        ConfigurationCount: Integer;
    begin
        // [FEATURE] [MCP] [Copilot]
        // [SCENARIO] Provisioning is a no-op outside SaaS infrastructure.
        // [GIVEN] No Copilot route in the current environment
        InitializeCopilotTest();
        ConfigurationCount := Configuration.Count();

        // [WHEN] Copilot provisioning runs
        MCPConfigTestLibrary.CreateOrUpdateCopilotConfiguration();

        // [THEN] A configuration and canonical route are created only in SaaS
        Mapping.SetRange("Identifier Type", Mapping."Identifier Type"::UserAgent);
        Mapping.SetRange("Match Operator", Mapping."Match Operator"::StartsWith);
        Mapping.SetFilter(Pattern, '@COPILOT-COWORK');
        if not EnvironmentInformation.IsSaaSInfrastructure() then begin
            Assert.RecordCount(Mapping, 0);
            Assert.AreEqual(ConfigurationCount, Configuration.Count(), 'No configuration must be created outside SaaS infrastructure');
            exit;
        end;

        GetCopilotTestMapping(Mapping);
        Configuration.GetBySystemId(Mapping."Configuration ID");
        Configuration.TestField(Active, true);
        Assert.AreEqual(ConfigurationCount + 1, Configuration.Count(), 'SaaS provisioning must create one configuration');
        AssertCopilotMapping(Configuration.SystemId);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure TestCopilotExistingConfigurationInCurrentEnvironment()
    var
        Configuration: Record "MCP Configuration";
        EnvironmentInformation: Codeunit "Environment Information";
        ConfigId: Guid;
    begin
        // [FEATURE] [MCP] [Copilot]
        // [SCENARIO] An existing dedicated target is reactivated only in SaaS infrastructure.
        // [GIVEN] An inactive mapped configuration in the current environment
        ConfigId := CreateCopilotTestConfiguration(false);

        // [WHEN] Copilot provisioning runs
        MCPConfigTestLibrary.CreateOrUpdateCopilotConfiguration();

        // [THEN] Reactivation follows the environment and the existing route is preserved
        Configuration.GetBySystemId(ConfigId);
        Configuration.TestField(Active, EnvironmentInformation.IsSaaSInfrastructure());
        AssertCopilotMapping(ConfigId);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure TestUnmappedCopilotConfigurationDeactivationDoesNotWarn()
    var
        Configuration: Record "MCP Configuration";
        ConfigurationCard: TestPage "MCP Config Card";
        ConfigId: Guid;
    begin
        // [FEATURE] [MCP] [Copilot]
        // [SCENARIO] A configuration merely named Copilot does not receive a Copilot deactivation warning.
        // [GIVEN] An active configuration named Copilot without a canonical client mapping
        InitializeCopilotTest();
        ConfigId := CreateUnmappedCopilotTestConfiguration('Copilot');
        MCPConfig.ActivateConfiguration(ConfigId, true);
        Configuration.GetBySystemId(ConfigId);
        ConfigurationCard.OpenEdit();
        ConfigurationCard.GoToRecord(Configuration);

        // [WHEN] The configuration is deactivated
        ConfigurationCard.Active.SetValue(false);
        ConfigurationCard.Close();

        // [THEN] Deactivation succeeds without a confirmation handler
        Configuration.GetBySystemId(ConfigId);
        Configuration.TestField(Active, false);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    [HandlerFunctions('ConfirmCopilotChange')]
    procedure TestCopilotDeactivationAccepted()
    begin
        VerifyCopilotDeactivation(true);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    [HandlerFunctions('ConfirmCopilotChange')]
    procedure TestCopilotDeactivationDeclined()
    begin
        VerifyCopilotDeactivation(false);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure TestNewConfigurationNameOnCard()
    var
        Configuration: Record "MCP Configuration";
        ConfigurationCard: TestPage "MCP Config Card";
        ConfigurationName: Text[100];
    begin
        ConfigurationName := CopyStr(Format(CreateGuid()), 1, MaxStrLen(ConfigurationName));
        ConfigurationCard.OpenNew();
        ConfigurationCard.Name.SetValue(ConfigurationName);
        ConfigurationCard.Close();

        Configuration.Get(ConfigurationName);
        Assert.IsFalse(IsNullGuid(Configuration.SystemId), 'Naming a new configuration must insert it');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    [HandlerFunctions('EditCopilotClientMapping,ConfirmCopilotChange')]
    procedure TestCopilotMappingEditAccepted()
    begin
        VerifyCopilotMappingChange(false, true);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    [HandlerFunctions('EditCopilotClientMapping,ConfirmCopilotChange')]
    procedure TestCopilotMappingEditDeclined()
    begin
        VerifyCopilotMappingChange(false, false);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    [HandlerFunctions('EditCopilotClientMapping,ConfirmCopilotChange')]
    procedure TestCopilotMappingRemovalAccepted()
    begin
        VerifyCopilotMappingChange(true, true);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    [HandlerFunctions('EditCopilotClientMapping,ConfirmCopilotChange')]
    procedure TestCopilotMappingRemovalDeclined()
    begin
        VerifyCopilotMappingChange(true, false);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure TestCopilotDeactivationWithoutGui()
    var
        Configuration: Record "MCP Configuration";
        ConfirmTestLibrary: Codeunit "Confirm Test Library";
        ConfigurationCard: TestPage "MCP Config Card";
    begin
        // [FEATURE] [MCP] [Copilot]
        // [SCENARIO] Copilot deactivation proceeds without a confirmation when GUI is unavailable.
        // [GIVEN] An active mapped configuration and a confirmation handler with GUI disabled
        Configuration.GetBySystemId(CreateCopilotTestConfiguration(true));
        ConfirmTestLibrary.SetGuiAllowed(false);
        BindSubscription(ConfirmTestLibrary);

        ConfigurationCard.OpenEdit();
        ConfigurationCard.GoToRecord(Configuration);

        // [WHEN] The mapped configuration is deactivated
        ConfigurationCard.Active.SetValue(false);
        ConfigurationCard.Close();

        UnbindSubscription(ConfirmTestLibrary);

        // [THEN] The same mapped configuration is inactive
        Configuration.GetBySystemId(Configuration.SystemId);
        Configuration.TestField(Active, false);
    end;

    local procedure VerifyCopilotDeactivation(Accept: Boolean)
    var
        Configuration: Record "MCP Configuration";
        ConfigurationCard: TestPage "MCP Config Card";
    begin
        Configuration.GetBySystemId(CreateCopilotTestConfiguration(true));
        CopilotConfirmationResponse := Accept;
        CopilotConfirmationCount := 0;
        ConfigurationCard.OpenEdit();
        ConfigurationCard.GoToRecord(Configuration);
        ConfigurationCard.Active.SetValue(false);
        ConfigurationCard.Close();

        Configuration.GetBySystemId(Configuration.SystemId);
        Configuration.TestField(Active, not Accept);
        AssertCopilotConfirmation();
    end;

    local procedure VerifyCopilotMappingChange(Remove: Boolean; Accept: Boolean)
    var
        Configuration: Record "MCP Configuration";
        Mapping: Record "MCP Client Config. Mapping";
        ConfigurationCard: TestPage "MCP Config Card";
        MappingEntryNo: Integer;
    begin
        Configuration.GetBySystemId(CreateCopilotTestConfiguration(true));
        GetCopilotTestMapping(Mapping);
        MappingEntryNo := Mapping."Entry No.";
        CopilotMappingRemove := Remove;
        CopilotConfirmationResponse := Accept;
        CopilotConfirmationCount := 0;
        ConfigurationCard.OpenEdit();
        ConfigurationCard.GoToRecord(Configuration);
        ConfigurationCard.ManageClientMappings.Invoke();
        ConfigurationCard.Close();

        if Remove and Accept then
            Assert.IsFalse(Mapping.Get(MappingEntryNo), 'The accepted removal must delete the mapping')
        else begin
            Mapping.Get(MappingEntryNo);
            if Accept then
                Mapping.TestField(Pattern, 'CHANGED-COPILOT')
            else
                Mapping.TestField(Pattern, 'COPILOT-COWORK');
        end;
        AssertCopilotConfirmation();
    end;

    local procedure CreateCopilotTestConfiguration(Active: Boolean): Guid
    var
        ConfigId: Guid;
    begin
        InitializeCopilotTest();
        ConfigId := MCPConfig.CreateConfiguration(CopyStr('Test Copilot ' + Format(CreateGuid()), 1, 100), 'Preserved description');
        MCPConfig.EnableAPITools(ConfigId, false);
        MCPConfig.EnablePageTools(ConfigId, true);
        MCPConfig.ActivateConfiguration(ConfigId, Active);
        CreateCopilotTestMapping(ConfigId, 'COPILOT-COWORK');
        exit(ConfigId);
    end;

    local procedure InitializeCopilotTest()
    var
        Mapping: Record "MCP Client Config. Mapping";
        EnvironmentInfoTestLibrary: Codeunit "Environment Info Test Library";
    begin
        EnvironmentInfoTestLibrary.SetTestabilitySoftwareAsAService(false);
        Mapping.SetRange("Identifier Type", Mapping."Identifier Type"::UserAgent);
        Mapping.SetRange("Match Operator", Mapping."Match Operator"::StartsWith);
        Mapping.SetFilter(Pattern, '@COPILOT-COWORK');
        Mapping.DeleteAll(true);
    end;

    local procedure CreateUnmappedCopilotTestConfiguration(Name: Text[100]): Guid
    var
        Configuration: Record "MCP Configuration";
    begin
        if Configuration.Get(Name) then
            Configuration.Rename(CopyStr(Format(CreateGuid()), 1, MaxStrLen(Configuration.Name)));
        exit(MCPConfig.CreateConfiguration(Name, 'Preserved description'));
    end;

    local procedure CreateCopilotTestMapping(ConfigId: Guid; Pattern: Text[250]): Integer
    var
        Mapping: Record "MCP Client Config. Mapping";
    begin
        Mapping."Configuration ID" := ConfigId;
        Mapping."Identifier Type" := Mapping."Identifier Type"::UserAgent;
        Mapping."Match Operator" := Mapping."Match Operator"::StartsWith;
        Mapping.Pattern := Pattern;
        Mapping.Insert(true);
        exit(Mapping."Entry No.");
    end;

    local procedure CreateCopilotConfigurationInSaaS()
    var
        EnvironmentInfoTestLibrary: Codeunit "Environment Info Test Library";
    begin
        EnvironmentInfoTestLibrary.SetTestabilitySoftwareAsAService(true);
        MCPConfigTestLibrary.CreateOrUpdateCopilotConfiguration();
        EnvironmentInfoTestLibrary.SetTestabilitySoftwareAsAService(false);
    end;

    local procedure AssertCopilotMapping(ConfigId: Guid)
    var
        Mapping: Record "MCP Client Config. Mapping";
    begin
        GetCopilotTestMapping(Mapping);
        Mapping.TestField("Configuration ID", ConfigId);
    end;

    local procedure GetCopilotTestMapping(var Mapping: Record "MCP Client Config. Mapping")
    begin
        Mapping.Reset();
        Mapping.SetRange("Identifier Type", Mapping."Identifier Type"::UserAgent);
        Mapping.SetRange("Match Operator", Mapping."Match Operator"::StartsWith);
        Mapping.SetFilter(Pattern, '@COPILOT-COWORK');
        Assert.RecordCount(Mapping, 1);
        Mapping.FindFirst();
    end;

    local procedure AssertPageToolsOnlyCopilotConfiguration(Configuration: Record "MCP Configuration")
    begin
        Configuration.TestField(Active, true);
        Configuration.TestField(Default, false);
        Configuration.TestField(EnablePageTools, true);
        Configuration.TestField(EnableApiTools, false);
        Configuration.TestField(EnableDynamicToolMode, false);
        Configuration.TestField(DiscoverReadOnlyObjects, false);
        Configuration.TestField(EnableAlQueryTools, false);
        Configuration.TestField(EnableAgents, false);
    end;

    [ConfirmHandler]
    procedure ConfirmCopilotChange(Question: Text[1024]; var Reply: Boolean)
    begin
        CopilotConfirmationQuestion := Question;
        CopilotConfirmationCount += 1;
        Reply := CopilotConfirmationResponse;
    end;

    local procedure AssertCopilotConfirmation()
    begin
        Assert.IsTrue(CopilotConfirmationCount > 0, 'The operation must show a Copilot warning');
        Assert.IsTrue(CopilotConfirmationQuestion.Contains('Copilot Settings'), 'The warning must direct users to Copilot Settings');
        Assert.IsTrue(CopilotConfirmationQuestion.EndsWith('Do you want to continue?'), 'The warning must ask whether to continue');
    end;

    [ModalPageHandler]
    procedure EditCopilotClientMapping(var MappingEditor: TestPage "MCP Client Mapping Editor")
    begin
        MappingEditor.Mappings.First();
        if CopilotMappingRemove then
            MappingEditor.Mappings.RemoveMapping.Invoke()
        else
            MappingEditor.Mappings.Pattern.SetValue('CHANGED-COPILOT');
    end;

    #endregion

    #region Capability

    [Test]
    procedure TestMCPCapabilityIsRegisteredAfterInstall()
    var
        CopilotCapability: Codeunit "Copilot Capability";
        CopilotTestLibrary: Codeunit "Copilot Test Library";
    begin
        // [GIVEN] The MCP Server capability is registered under the MCP app id
        CopilotTestLibrary.RegisterCopilotCapabilityWithAppId(Enum::"Copilot Capability"::"MCP Server", GetMCPAppId());

        // [THEN] The MCP Server capability is registered against the MCP app id
        Assert.IsTrue(
            CopilotCapability.IsCapabilityRegistered(Enum::"Copilot Capability"::"MCP Server", GetMCPAppId()),
            'Expected MCP Server capability to be registered after install.');
    end;

    [Test]
    procedure TestMCPCapabilityIsActiveByDefault()
    var
        CopilotCapability: Codeunit "Copilot Capability";
        CopilotTestLibrary: Codeunit "Copilot Test Library";
    begin
        // [GIVEN] The MCP Server capability is registered under the MCP app id
        CopilotTestLibrary.RegisterCopilotCapabilityWithAppId(Enum::"Copilot Capability"::"MCP Server", GetMCPAppId());

        // [THEN] The MCP Server capability is Active by default so the feature works out of the box
        Assert.IsTrue(
            CopilotCapability.IsCapabilityActive(Enum::"Copilot Capability"::"MCP Server", GetMCPAppId()),
            'Expected MCP Server capability to be Active by default after install.');
    end;

    local procedure GetMCPAppId(): Guid
    begin
        // App id of the MCP module (src/System Application/App/MCP/app.json).
        exit('5767db24-c02e-46e8-9132-44de8be7fc57');
    end;

    #endregion
}