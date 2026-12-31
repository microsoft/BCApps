// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace System.Test.MCP;

using System.AI;
using System.Environment;
using System.MCP;
using System.Privacy;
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
        MCPConfigTestHelper: Codeunit "MCP Config Test Helper";
        MCPConfigTestLibrary: Codeunit "MCP Config Test Library";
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
        ConfigId := MCPConfigTestHelper.CreateMCPConfig(false, false, true, false);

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
        ConfigId := MCPConfigTestHelper.CreateMCPConfig(true, false, true, false);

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
        ConfigId := MCPConfigTestHelper.CreateMCPConfig(false, false, true, false);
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
        ConfigId := MCPConfigTestHelper.CreateMCPConfig(false, true, true, false);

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
        ConfigId := MCPConfigTestHelper.CreateMCPConfig(false, true, true, true);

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
        ConfigId := MCPConfigTestHelper.CreateMCPConfig(false, true, false, false);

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
        ConfigId := MCPConfigTestHelper.CreateMCPConfig(false, true, false, true);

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
        ConfigId := MCPConfigTestHelper.CreateMCPConfig(false, false, false, false);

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
        ConfigId := MCPConfigTestHelper.CreateMCPConfig(false, false, false, false);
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
        SourceConfigId := MCPConfigTestHelper.CreateMCPConfig(true, true, true, false);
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
        MCPConfigTestHelper.AssertConfigurationAgentCount(NewConfigId, 0);
    end;

    #endregion

    #region API Tools

    [Test]
    procedure TestEnableAPITools()
    var
        MCPConfiguration: Record "MCP Configuration";
        ConfigId: Guid;
    begin
        ConfigId := MCPConfigTestHelper.CreateMCPConfig(false, false, true, false);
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
        ConfigId := MCPConfigTestHelper.CreateMCPConfig(false, false, true, false);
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
        ConfigId := MCPConfigTestHelper.CreateMCPConfig(false, true, true, true);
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
        ConfigId := MCPConfigTestHelper.CreateMCPConfig(false, false, true, false);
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
        ConfigId := MCPConfigTestHelper.CreateMCPConfig(false, false, true, false);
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
        ConfigId := MCPConfigTestHelper.CreateMCPConfig(false, false, true, false);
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
        ConfigId := MCPConfigTestHelper.CreateMCPConfig(false, false, true, false);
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

    [Test]
    procedure TestRejectPageToolsActivationWhenUnavailable()
    var
        MCPConfiguration: Record "MCP Configuration";
        ConfigId: Guid;
    begin
        // [FEATURE] [MCP] [Page Tools]
        // [SCENARIO] A stale activation request cannot enable unavailable Page Tools.
        // [GIVEN] Unavailable Page Tools and a configuration with all tool families disabled
        if MCPConfigTestLibrary.ArePageToolsAvailable() then
            exit;
        ConfigId := MCPConfigTestHelper.CreateMCPConfig(false, false, true, false);
        MCPConfig.EnableAPITools(ConfigId, false);
        MCPConfig.EnableDataQueryTools(ConfigId, false);
        MCPConfig.EnableAgents(ConfigId, false);
        Assert.IsFalse(MCPConfigTestLibrary.IsPageToolsFeatureActive(ConfigId), 'Page Tools should not be active without an opt-in');
        Commit();

        // [WHEN] A stale action dispatches Page Tools activation
        asserterror MCPConfigTestLibrary.SetPageToolsFeatureActive(ConfigId, true);

        // [THEN] Activation is rejected without changing the opt-in
        Assert.ExpectedError('Page tools are no longer available in this environment. Reopen the configuration');
        MCPConfiguration.GetBySystemId(ConfigId);
        Assert.IsFalse(MCPConfiguration.EnablePageTools, 'Rejected activation must not opt in the configuration');
    end;

    [Test]
    procedure TestDeactivatePageToolsFeatureRegardlessOfAvailability()
    var
        MCPConfiguration: Record "MCP Configuration";
        ConfigId: Guid;
    begin
        // [FEATURE] [MCP] [Page Tools]
        // [SCENARIO] The Page Tools feature can always clear a saved opt-in.
        // [GIVEN] A configuration with only Page Tools enabled, regardless of availability
        ConfigId := MCPConfigTestHelper.CreateMCPConfig(false, false, true, false);
        MCPConfig.EnableAPITools(ConfigId, false);
        MCPConfig.EnableDataQueryTools(ConfigId, false);
        MCPConfig.EnableAgents(ConfigId, false);
        MCPConfig.EnablePageTools(ConfigId, true);
        Assert.AreEqual(MCPConfigTestLibrary.ArePageToolsAvailable(), MCPConfigTestLibrary.IsPageToolsFeatureActive(ConfigId), 'Effective Page Tools activation should match availability for a saved opt-in');

        // [WHEN] Page Tools are deactivated through the feature
        MCPConfigTestLibrary.SetPageToolsFeatureActive(ConfigId, false);

        // [THEN] The opt-in is cleared regardless of availability
        MCPConfiguration.GetBySystemId(ConfigId);
        Assert.IsFalse(MCPConfiguration.EnablePageTools, 'Page Tools deactivation should clear the saved opt-in regardless of availability');
        Assert.IsFalse(MCPConfigTestLibrary.IsPageToolsFeatureActive(ConfigId), 'Page Tools should not be active after deactivation');
    end;

    #endregion

    #region Agent Tools

    [Test]
    procedure TestEnableAgents()
    var
        MCPConfiguration: Record "MCP Configuration";
        ConfigId: Guid;
    begin
        ConfigId := MCPConfigTestHelper.CreateMCPConfig(false, false, true, false);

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
        ConfigId := MCPConfigTestHelper.CreateMCPConfig(false, false, true, false);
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
        ConfigId := MCPConfigTestHelper.CreateMCPConfig(false, false, true, false);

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
        SourceConfigId := MCPConfigTestHelper.CreateMCPConfig(false, false, true, false);
        MCPConfig.EnableAgents(SourceConfigId, true);
        FirstAgentId := CreateGuid();
        SecondAgentId := CreateGuid();
        MCPConfigTestHelper.InsertConfigurationAgent(SourceConfigId, FirstAgentId, 'First agent');
        MCPConfigTestHelper.InsertConfigurationAgent(SourceConfigId, SecondAgentId, 'Second agent');

        NewConfigId := MCPConfig.CopyConfiguration(SourceConfigId, CopyStr(Format(CreateGuid()), 1, 100), 'Copied configuration');

        MCPConfiguration.GetBySystemId(NewConfigId);
        Assert.IsTrue(MCPConfiguration.EnableAgents, 'EnableAgents was not copied');
        MCPConfigTestHelper.AssertConfigurationAgentCount(NewConfigId, 2);
        MCPConfigurationAgent.Get(NewConfigId, FirstAgentId);
        MCPConfigurationAgent.TestField("Agent Name", 'First agent');
        MCPConfigurationAgent.Get(NewConfigId, SecondAgentId);
        MCPConfigurationAgent.TestField("Agent Name", 'Second agent');
        MCPConfigTestHelper.AssertConfigurationAgentCount(SourceConfigId, 2);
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
        DeletedConfigId := MCPConfigTestHelper.CreateMCPConfig(false, false, true, false);
        OtherConfigId := MCPConfigTestHelper.CreateMCPConfig(false, false, true, false);
        SharedAgentId := CreateGuid();
        MCPConfigTestHelper.InsertConfigurationAgent(DeletedConfigId, SharedAgentId, 'Deleted agent');
        MCPConfigTestHelper.InsertConfigurationAgent(DeletedConfigId, CreateGuid(), 'Second agent');
        MCPConfigTestHelper.InsertConfigurationAgent(OtherConfigId, SharedAgentId, 'Retained agent');

        MCPConfig.DeleteConfiguration(DeletedConfigId);

        Assert.IsFalse(MCPConfiguration.GetBySystemId(DeletedConfigId), 'Deleted configuration still exists');
        MCPConfigTestHelper.AssertConfigurationAgentCount(DeletedConfigId, 0);
        MCPConfigTestHelper.AssertConfigurationAgentCount(OtherConfigId, 1);
        MCPConfigurationAgent.Get(OtherConfigId, SharedAgentId);
        MCPConfigurationAgent.TestField("Agent Name", 'Retained agent');
    end;

    [Test]
    procedure TestDeleteConfigurationRecordRemovesAgents()
    var
        MCPConfiguration: Record "MCP Configuration";
        ConfigId: Guid;
    begin
        ConfigId := MCPConfigTestHelper.CreateMCPConfig(false, false, true, false);
        MCPConfigTestHelper.InsertConfigurationAgent(ConfigId, CreateGuid(), 'Configured agent');

        MCPConfiguration.GetBySystemId(ConfigId);
        MCPConfiguration.Delete(true);

        MCPConfigTestHelper.AssertConfigurationAgentCount(ConfigId, 0);
    end;

    [Test]
    procedure TestCreateAgentToolWithMissingAgent()
    var
        ConfigId: Guid;
    begin
        ConfigId := MCPConfigTestHelper.CreateMCPConfig(false, false, true, false);

        asserterror MCPConfig.CreateAgentTool(ConfigId, CreateGuid());

        Assert.ExpectedError('The selected agent no longer exists.');
        MCPConfigTestHelper.AssertConfigurationAgentCount(ConfigId, 0);
    end;

    [Test]
    procedure TestGetAgentToolId()
    var
        MCPConfigurationAgent: Record "MCP Configuration Agent";
        ConfigId: Guid;
        AgentId: Guid;
    begin
        ConfigId := MCPConfigTestHelper.CreateMCPConfig(false, false, true, false);
        AgentId := CreateGuid();
        MCPConfigTestHelper.InsertConfigurationAgent(ConfigId, AgentId, 'Configured agent');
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
        ConfigId := MCPConfigTestHelper.CreateMCPConfig(false, false, true, false);
        AgentId := CreateGuid();
        MCPConfigTestHelper.InsertConfigurationAgent(ConfigId, AgentId, 'Configured agent');
        MCPConfigurationAgent.Get(ConfigId, AgentId);

        MCPConfig.DeleteAgentTool(MCPConfigurationAgent.SystemId);

        MCPConfigTestHelper.AssertConfigurationAgentCount(ConfigId, 0);
    end;

    [Test]
    procedure TestDeleteAgentToolDoesNotDeleteAPIToolWithSameSystemId()
    var
        MCPConfigurationAgent: Record "MCP Configuration Agent";
        MCPConfigurationTool: Record "MCP Configuration Tool";
        ConfigId: Guid;
        SharedSystemId: Guid;
    begin
        ConfigId := MCPConfigTestHelper.CreateMCPConfig(false, false, true, false);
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
        ConfigId := MCPConfigTestHelper.CreateMCPConfig(false, true, true, false);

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
        ConfigId := MCPConfigTestHelper.CreateMCPConfig(false, false, true, false);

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
        ConfigId := MCPConfigTestHelper.CreateMCPConfig(false, false, true, false);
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
        ConfigId := MCPConfigTestHelper.CreateMCPConfig(false, true, true, false);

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
        ToolId := CreateMCPConfigTool(MCPConfigTestHelper.CreateMCPConfig(false, false, true, false));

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
        ToolId := CreateMCPConfigTool(MCPConfigTestHelper.CreateMCPConfig(false, false, true, false));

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
        ToolId := CreateMCPConfigTool(MCPConfigTestHelper.CreateMCPConfig(false, false, true, false));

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
        ToolId := CreateMCPConfigTool(MCPConfigTestHelper.CreateMCPConfig(false, false, true, false));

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
        ToolId := CreateMCPConfigTool(MCPConfigTestHelper.CreateMCPConfig(false, false, true, false));

        // [WHEN] Allow Actions is set to true
        MCPConfig.AllowActions(ToolId, true);

        // [THEN] Allow Bound Actions is true
        MCPConfigurationTool.GetBySystemId(ToolId);
        Assert.IsTrue(MCPConfigurationTool."Allow Bound Actions", 'Allow Bound Actions is not true');
    end;

    [Test]
    procedure TestAddStandardAPITools()
    var
        MCPConfigurationTool: Record "MCP Configuration Tool";
        ConfigId: Guid;
    begin
        // [GIVEN] Configuration is created
        ConfigId := MCPConfigTestHelper.CreateMCPConfig(false, false, true, false);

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
    procedure TestDisableCreateUpdateDeleteToolsDisablesAllowCreate()
    var
        MCPConfigurationTool: Record "MCP Configuration Tool";
        ConfigId: Guid;
        ToolId: Guid;
    begin
        // [GIVEN] Configuration and tool is created
        ConfigId := MCPConfigTestHelper.CreateMCPConfig(false, false, true, false);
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
        ConfigId := MCPConfigTestHelper.CreateMCPConfig(false, true, true, false);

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
        ConfigId := MCPConfigTestHelper.CreateMCPConfig(false, false, true, false);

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
        ConfigId := MCPConfigTestHelper.CreateMCPConfig(false, false, true, false);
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
        ConfigId := MCPConfigTestHelper.CreateMCPConfig(false, false, true, false);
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
        ConfigId := MCPConfigTestHelper.CreateMCPConfig(false, false, true, false);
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
        ConfigId := MCPConfigTestHelper.CreateMCPConfig(false, false, true, false);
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
        ConfigId := MCPConfigTestHelper.CreateMCPConfig(false, false, true, false);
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
        ConfigId := MCPConfigTestHelper.CreateMCPConfig(false, false, true, false);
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
        ConfigId := MCPConfigTestHelper.CreateMCPConfig(false, false, true, false);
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
        ConfigId := MCPConfigTestHelper.CreateMCPConfig(false, false, true, false);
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
        ConfigId := MCPConfigTestHelper.CreateMCPConfig(false, false, true, false);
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
        ConfigId := MCPConfigTestHelper.CreateMCPConfig(false, true, true, false);
        MCPConfigTestHelper.AssertEmptyConfigurationWarning(ConfigId, 1);

        MCPConfig.EnableDiscoverReadOnlyObjects(ConfigId, true);
        MCPConfigTestHelper.AssertEmptyConfigurationWarning(ConfigId, 0);

        MCPConfig.EnableDynamicToolMode(ConfigId, false);
        MCPConfigTestHelper.AssertEmptyConfigurationWarning(ConfigId, 1);
    end;

    [Test]
    procedure TestEmptyConfigurationWarningIgnoresDisabledAPITools()
    var
        ConfigId: Guid;
    begin
        ConfigId := MCPConfigTestHelper.CreateMCPConfig(false, false, true, false);
        CreateMCPConfigTool(ConfigId);
        MCPConfig.EnableAPITools(ConfigId, false);

        MCPConfigTestHelper.AssertEmptyConfigurationWarning(ConfigId, 1);
    end;

    [Test]
    procedure TestNoEmptyConfigurationWarningForConfiguredAPITools()
    var
        ConfigId: Guid;
        OtherConfigId: Guid;
        ToolId: Guid;
    begin
        ConfigId := MCPConfigTestHelper.CreateMCPConfig(false, false, false, false);
        OtherConfigId := MCPConfigTestHelper.CreateMCPConfig(false, false, false, false);
        CreateMCPConfigTool(OtherConfigId);
        MCPConfigTestHelper.AssertEmptyConfigurationWarning(ConfigId, 1);

        ToolId := CreateMCPConfigTool(ConfigId);
        MCPConfig.AllowRead(ToolId, false);
        MCPConfigTestHelper.AssertEmptyConfigurationWarning(ConfigId, 0);
    end;

    [Test]
    procedure TestEmptyConfigurationWarningRespectsDataQueryTools()
    var
        ConfigId: Guid;
    begin
        ConfigId := MCPConfigTestHelper.CreateMCPConfig(false, false, false, false);
        MCPConfig.EnableAPITools(ConfigId, false);
        MCPConfigTestHelper.AssertEmptyConfigurationWarning(ConfigId, 1);

        MCPConfig.EnableDataQueryTools(ConfigId, true);
        MCPConfigTestHelper.AssertEmptyConfigurationWarning(ConfigId, 0);

        MCPConfig.EnableDataQueryTools(ConfigId, false);
        MCPConfigTestHelper.AssertEmptyConfigurationWarning(ConfigId, 1);
    end;

    [Test]
    procedure TestNoEmptyConfigurationWarningForConfiguredAgents()
    var
        ConfigId: Guid;
        OtherConfigId: Guid;
        AgentId: Guid;
    begin
        ConfigId := MCPConfigTestHelper.CreateMCPConfig(false, false, false, false);
        MCPConfig.EnableAPITools(ConfigId, false);
        MCPConfig.EnableAgents(ConfigId, true);
        OtherConfigId := MCPConfigTestHelper.CreateMCPConfig(false, false, false, false);
        AgentId := CreateGuid();
        MCPConfigTestHelper.InsertConfigurationAgent(OtherConfigId, AgentId, 'Configured agent');
        MCPConfigTestHelper.AssertEmptyConfigurationWarning(ConfigId, 1);

        MCPConfigTestHelper.InsertConfigurationAgent(ConfigId, AgentId, 'Configured agent');
        MCPConfigTestHelper.AssertEmptyConfigurationWarning(ConfigId, 0);

        MCPConfig.EnableAgents(ConfigId, false);
        MCPConfigTestHelper.AssertEmptyConfigurationWarning(ConfigId, 1);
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
        ConfigId := MCPConfigTestHelper.CreateMCPConfig(false, false, false, false);
        MCPConfig.EnableAPITools(ConfigId, false);

        // [WHEN] The Page Tools opt-in is saved
        MCPConfig.EnablePageTools(ConfigId, true);

        // [THEN] The warning follows availability without clearing the saved opt-in
        if MCPConfigTestLibrary.ArePageToolsAvailable() then
            MCPConfigTestHelper.AssertEmptyConfigurationWarning(ConfigId, 0)
        else
            MCPConfigTestHelper.AssertEmptyConfigurationWarning(ConfigId, 1);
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
        ConfigId := MCPConfigTestHelper.CreateMCPConfig(false, false, false, false);
        MCPConfig.EnableAPITools(ConfigId, false);
        MCPConfig.EnablePageTools(ConfigId, true);

        // [WHEN] Page Tools are disabled
        MCPConfig.EnablePageTools(ConfigId, false);

        // [THEN] The empty-configuration warning is present
        MCPConfigTestHelper.AssertEmptyConfigurationWarning(ConfigId, 1);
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
        ConfigId := MCPConfigTestHelper.CreateMCPConfig(false, false, false, false);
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
        ConfigId := MCPConfigTestHelper.CreateMCPConfig(false, false, false, false);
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
        ConfigId := MCPConfigTestHelper.CreateMCPConfig(false, false, false, false);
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
        ConfigId := MCPConfigTestHelper.CreateMCPConfig(false, false, false, false);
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
        ConfigId := MCPConfigTestHelper.CreateMCPConfig(false, false, false, false);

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
        MCPConfigTestHelper.EnsureSystemDefaultExists();
        MCPConfiguration.Get('');

        MCPConfigTestHelper.AssertEmptyConfigurationWarning(MCPConfiguration.SystemId, 0);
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
        ConfigId := MCPConfigTestHelper.CreateMCPConfig(false, false, true, false);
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
        ConfigId := MCPConfigTestHelper.CreateMCPConfig(false, false, true, false);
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
        ConfigId := MCPConfigTestHelper.CreateMCPConfig(false, false, true, false);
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
        ConfigId := MCPConfigTestHelper.CreateMCPConfig(false, false, true, false);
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
        ConfigId := MCPConfigTestHelper.CreateMCPConfig(false, false, true, false);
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
        ConfigId := MCPConfigTestHelper.CreateMCPConfig(false, false, true, false);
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
        ConfigId := MCPConfigTestHelper.CreateMCPConfig(false, false, true, false);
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
        ConfigId := MCPConfigTestHelper.CreateMCPConfig(false, true, true, true);
        CreateMCPConfigTool(ConfigId);
        CreateMCPConfigTool(ConfigId);
        AgentId := CreateGuid();
        MCPConfigTestHelper.InsertConfigurationAgent(ConfigId, AgentId, 'Configured agent');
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
        SourceConfigId := MCPConfigTestHelper.CreateMCPConfig(false, true, true, true);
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
        MCPConfigTestHelper.AssertConfigurationAgentCount(ImportedConfigId, 0);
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
    procedure TestSetAsDefaultConfiguration()
    var
        MCPConfiguration: Record "MCP Configuration";
        SystemDefault: Record "MCP Configuration";
        ConfigId: Guid;
    begin
        // [GIVEN] An active configuration
        MCPConfigTestHelper.EnsureSystemDefaultExists();
        ConfigId := MCPConfigTestHelper.CreateMCPConfig(true, false, false, false);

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
    procedure TestClearDefaultConfiguration()
    var
        MCPConfiguration: Record "MCP Configuration";
        SystemDefault: Record "MCP Configuration";
        ConfigId: Guid;
    begin
        // [GIVEN] A configuration that has been set as default
        MCPConfigTestHelper.EnsureSystemDefaultExists();
        ConfigId := MCPConfigTestHelper.CreateMCPConfig(true, false, false, false);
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
    procedure TestOnlyOneDefaultConfiguration()
    var
        MCPConfiguration1: Record "MCP Configuration";
        MCPConfiguration2: Record "MCP Configuration";
        ConfigId1: Guid;
        ConfigId2: Guid;
    begin
        // [GIVEN] Two active configurations
        MCPConfigTestHelper.EnsureSystemDefaultExists();
        ConfigId1 := MCPConfigTestHelper.CreateMCPConfig(true, true, true, true);
        ConfigId2 := MCPConfigTestHelper.CreateMCPConfig(true, false, false, false);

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
        MCPConfigTestHelper.EnsureSystemDefaultExists();
        ConfigId := MCPConfigTestHelper.CreateMCPConfig(true, true, true, true);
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
        MCPConfigTestHelper.EnsureSystemDefaultExists();
        ConfigId := MCPConfigTestHelper.CreateMCPConfig(false, false, true, false);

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
        MCPConfigTestHelper.EnsureSystemDefaultExists();
        ConfigId := MCPConfigTestHelper.CreateMCPConfig(true, true, true, true);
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
        MCPConfigTestHelper.EnsureSystemDefaultExists();
        ConfigId := MCPConfigTestHelper.CreateMCPConfig(true, false, false, false);
        MCPConfig.SetAsDefaultConfiguration(ConfigId);

        // [WHEN] The designated default is deleted
        MCPConfig.DeleteConfiguration(ConfigId);

        // [THEN] System default is re-marked as default
        SystemDefault.Get('');
        Assert.IsTrue(SystemDefault.Default, 'System default should be re-marked as default');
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
        MCPConfigTestHelper.InitializeCopilotTest();
        OtherMappingEntryNo := MCPConfigTestHelper.CreateCopilotTestMapping(MCPConfigTestHelper.CreateMCPConfig(false, false, false, false), 'unrelated-client');
        MCPConfigTestHelper.EnsureSystemDefaultExists();
        DefaultConfiguration.GetBySystemId(MCPConfigTestHelper.CreateMCPConfig(true, false, false, false));
        MCPConfig.SetAsDefaultConfiguration(DefaultConfiguration.SystemId);
        ConfigurationCount := Configuration.Count();

        // [WHEN] Copilot is provisioned in SaaS
        CreateCopilotConfigurationInSaaS();

        // [THEN] One new configuration exposes only Page Tools and unrelated routing is preserved
        MCPConfigTestHelper.GetCopilotTestMapping(Mapping);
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
        MCPConfigTestHelper.InitializeCopilotTest();
        CreateCopilotConfigurationInSaaS();
        MCPConfigTestHelper.GetCopilotTestMapping(Mapping);
        ConfigId := Mapping."Configuration ID";
        MappingEntryNo := Mapping."Entry No.";
        MappingModifiedAt := Mapping.SystemModifiedAt;
        Configuration.GetBySystemId(ConfigId);
        ConfigurationModifiedAt := Configuration.SystemModifiedAt;
        ConfigurationCount := Configuration.Count();

        // [WHEN] Provisioning runs again
        CreateCopilotConfigurationInSaaS();

        // [THEN] Neither the configuration nor its mapping is replaced or modified
        MCPConfigTestHelper.GetCopilotTestMapping(Mapping);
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
        ConfigId := MCPConfigTestHelper.CreateCopilotTestConfiguration(false);
        MCPConfig.EnablePageTools(ConfigId, false);
        MCPConfig.EnableAPITools(ConfigId, true);
        MCPConfig.EnableDynamicToolMode(ConfigId, true);
        MCPConfig.EnableDiscoverReadOnlyObjects(ConfigId, true);
        MCPConfig.EnableDataQueryTools(ConfigId, true);
        MCPConfig.EnableAgents(ConfigId, true);
        ToolId := MCPConfig.CreateAPITool(ConfigId, Page::"Mock API", false);
        OtherConfigId := MCPConfigTestHelper.CreateMCPConfig(false, false, false, false);
        OtherMappingEntryNo := MCPConfigTestHelper.CreateClientMapping(OtherConfigId, 'COPILOT-COWORK-SPECIAL');
        MCPConfigTestHelper.GetCopilotTestMapping(Mapping);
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
        MCPConfigTestHelper.GetCopilotTestMapping(Mapping);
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
        OriginalConfigId := MCPConfigTestHelper.CreateCopilotTestConfiguration(false);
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
        ConfigId := MCPConfigTestHelper.CreateCopilotTestConfiguration(true);
        MCPConfig.EnablePageTools(ConfigId, false);
        OtherMappingEntryNo := MCPConfigTestHelper.CreateClientMapping(ConfigId, 'other-client');
        Configuration.GetBySystemId(ConfigId);
        ModifiedAt := Configuration.SystemModifiedAt;
        ConfigurationCount := Configuration.Count();
        MCPConfigTestHelper.GetCopilotTestMapping(Mapping);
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
        MCPConfigTestHelper.GetCopilotTestMapping(Mapping);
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
        ConfigId := MCPConfigTestHelper.CreateCopilotTestConfiguration(false);
        MCPConfig.EnablePageTools(ConfigId, false);
        MCPConfig.EnableAPITools(ConfigId, true);
        ToolId := MCPConfig.CreateAPITool(ConfigId, Page::"Mock API", false);
        OtherMappingEntryNo := MCPConfigTestHelper.CreateClientMapping(ConfigId, 'other-client');
        OriginalConfiguration.GetBySystemId(ConfigId);
        ModifiedAt := OriginalConfiguration.SystemModifiedAt;
        ConfigurationCount := NewConfiguration.Count();
        MCPConfigTestHelper.GetCopilotTestMapping(Mapping);
        CopilotMappingEntryNo := Mapping."Entry No.";

        // [WHEN] Copilot is provisioned in SaaS
        CreateCopilotConfigurationInSaaS();

        // [THEN] Only the Copilot route moves to one fresh configuration
        MCPConfigTestHelper.GetCopilotTestMapping(Mapping);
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
        OriginalConfigId := MCPConfigTestHelper.CreateCopilotTestConfiguration(false);
        OtherMappingEntryNo := MCPConfigTestHelper.CreateClientMapping(OriginalConfigId, 'other-client');
        CreateCopilotConfigurationInSaaS();
        MCPConfigTestHelper.GetCopilotTestMapping(Mapping);
        ConfigId := Mapping."Configuration ID";
        MappingEntryNo := Mapping."Entry No.";
        MappingModifiedAt := Mapping.SystemModifiedAt;
        Configuration.GetBySystemId(ConfigId);
        ConfigurationModifiedAt := Configuration.SystemModifiedAt;
        ConfigurationCount := Configuration.Count();

        // [WHEN] Provisioning runs again
        CreateCopilotConfigurationInSaaS();

        // [THEN] The selected target and route are unchanged and the original remains inactive
        MCPConfigTestHelper.GetCopilotTestMapping(Mapping);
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
        MCPConfigTestHelper.InitializeCopilotTest();
        FirstConfiguration.GetBySystemId(MCPConfigTestHelper.CreateUnmappedCopilotTestConfiguration('Copilot'));
        SecondConfiguration.GetBySystemId(MCPConfigTestHelper.CreateUnmappedCopilotTestConfiguration('Copilot 2'));
        FourthConfiguration.GetBySystemId(MCPConfigTestHelper.CreateUnmappedCopilotTestConfiguration('Copilot 4'));
        if NewConfiguration.Get('Copilot 3') then
            NewConfiguration.Rename(CopyStr(Format(CreateGuid()), 1, MaxStrLen(NewConfiguration.Name)));
        FirstModifiedAt := FirstConfiguration.SystemModifiedAt;
        SecondModifiedAt := SecondConfiguration.SystemModifiedAt;
        FourthModifiedAt := FourthConfiguration.SystemModifiedAt;

        // [WHEN] Copilot is provisioned in SaaS
        CreateCopilotConfigurationInSaaS();

        // [THEN] Copilot 3 is created and all colliding configurations stay unchanged
        MCPConfigTestHelper.GetCopilotTestMapping(Mapping);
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
        MCPConfigTestHelper.InitializeCopilotTest();
        OtherConfigId := MCPConfigTestHelper.CreateMCPConfig(false, false, false, false);
        ExactMappingEntryNo := MCPConfigTestHelper.CreateClientMapping(OtherConfigId, 'COPILOT-COWORK');
        LongerMappingEntryNo := MCPConfigTestHelper.CreateCopilotTestMapping(OtherConfigId, 'COPILOT-COWORK-SPECIAL');

        // [WHEN] Copilot is provisioned in SaaS
        CreateCopilotConfigurationInSaaS();

        // [THEN] A separate canonical route is created and both existing routes remain unchanged
        MCPConfigTestHelper.GetCopilotTestMapping(Mapping);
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
        MCPConfigTestHelper.InitializeCopilotTest();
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

        MCPConfigTestHelper.GetCopilotTestMapping(Mapping);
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
        ConfigId := MCPConfigTestHelper.CreateCopilotTestConfiguration(false);

        // [WHEN] Copilot provisioning runs
        MCPConfigTestLibrary.CreateOrUpdateCopilotConfiguration();

        // [THEN] Reactivation follows the environment and the existing route is preserved
        Configuration.GetBySystemId(ConfigId);
        Configuration.TestField(Active, EnvironmentInformation.IsSaaSInfrastructure());
        AssertCopilotMapping(ConfigId);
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
        MCPConfigTestHelper.GetCopilotTestMapping(Mapping);
        Mapping.TestField("Configuration ID", ConfigId);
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
