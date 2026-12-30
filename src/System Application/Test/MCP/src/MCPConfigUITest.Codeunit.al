// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace System.Test.MCP;

using System.AI;
using System.MCP;
using System.Privacy;
using System.Reflection;
using System.TestLibraries.AI;
using System.TestLibraries.MCP;
using System.TestLibraries.Utilities;

codeunit 130137 "MCP Config UI Test"
{
    Subtype = Test;
    TestPermissions = Disabled;

    var
        Assert: Codeunit "Library Assert";
        MCPConfig: Codeunit "MCP Config";
        MCPConfigTestHelper: Codeunit "MCP Config Test Helper";
        MCPConfigTestLibrary: Codeunit "MCP Config Test Library";
        ExpectedConfigurationName: Text[100];
        ExpectedOtherConfigurationName: Text[100];
        ExpectedMappingEntryNo: Integer;
        ExpectedOtherMappingEntryNo: Integer;
        CopilotConfirmationResponse: Boolean;
        CopilotConfirmationCount: Integer;
        CopilotConfirmationQuestion: Text[1024];
        AzureOpenAITxt: Label 'Azure OpenAI', Locked = true;

    #region Agent Tools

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
        ConfigId := MCPConfigTestHelper.CreateMCPConfig(false, false, true, false);
        MCPConfig.EnableAPITools(ConfigId, false);
        MCPConfig.EnableDataQueryTools(ConfigId, false);
        MCPConfig.EnableAgents(ConfigId, true);
        AgentId := CreateGuid();
        MCPConfigTestHelper.InsertConfigurationAgent(ConfigId, AgentId, 'Configured agent');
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
        MCPConfigTestHelper.AssertConfigurationAgentCount(ConfigId, 1);
        MCPConfigurationAgent.Get(ConfigId, AgentId);
        MCPConfigurationAgent.TestField("Agent Name", 'Configured agent');
    end;

    #endregion

    #region Tools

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
        ConfigId := MCPConfigTestHelper.CreateMCPConfig(false, false, true, false);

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

    #endregion

    #region Warnings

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
        ConfigId := MCPConfigTestHelper.CreateMCPConfig(false, false, false, false);
        MCPConfig.EnableAPITools(ConfigId, false);
        MCPConfig.EnablePageTools(ConfigId, true);
        if not MCPConfigTestLibrary.ArePageToolsAvailable() then begin
            // [THEN] Unavailable Page Tools leave the configuration empty
            MCPConfigTestHelper.AssertEmptyConfigurationWarning(ConfigId, 1);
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
    [HandlerFunctions('EmptyConfigurationCardHandler')]
    procedure TestEmptyConfigurationRecommendedActionDoesNotGrantAccess()
    var
        MCPConfiguration: Record "MCP Configuration";
        TempMCPConfigWarning: Record "MCP Config Warning";
        ConfigId: Guid;
    begin
        ConfigId := MCPConfigTestHelper.CreateMCPConfig(false, true, false, false);
        MCPConfiguration.GetBySystemId(ConfigId);
        ExpectedConfigurationName := MCPConfiguration.Name;
        MCPConfig.FindWarningsForConfiguration(ConfigId, TempMCPConfigWarning);
#pragma warning disable AA0210
        TempMCPConfigWarning.SetRange("Warning Type", TempMCPConfigWarning."Warning Type"::"Empty Configuration");
#pragma warning restore AA0210
        TempMCPConfigWarning.FindFirst();

        MCPConfig.ApplyRecommendedAction(TempMCPConfigWarning);

        Assert.RecordCount(TempMCPConfigWarning, 1);
        MCPConfigTestHelper.AssertEmptyConfigurationWarning(ConfigId, 1);
    end;

    [Test]
    [HandlerFunctions('EmptyConfigurationWarningListHandler')]
    procedure TestValidateEmptyConfigurationShowsWarning()
    var
        MCPConfiguration: Record "MCP Configuration";
        MCPConfigCard: TestPage "MCP Config Card";
        ConfigId: Guid;
    begin
        ConfigId := MCPConfigTestHelper.CreateMCPConfig(false, true, true, false);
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
        ConfigId := MCPConfigTestHelper.CreateMCPConfig(false, true, true, false);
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
        ConfigId := MCPConfigTestHelper.CreateMCPConfig(false, true, true, false);
        MCPConfiguration.GetBySystemId(ConfigId);
        MCPConfigCard.OpenEdit();
        MCPConfigCard.GoToRecord(MCPConfiguration);

        MCPConfigCard.Active.SetValue(true);
        MCPConfigCard.Close();

        MCPConfiguration.GetBySystemId(ConfigId);
        Assert.IsFalse(MCPConfiguration.Active, 'Reviewing warnings should leave the configuration inactive.');
    end;

    #endregion

    #region Default Configuration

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
    procedure TestSetAsDefaultConfigurationFromCard()
    var
        MCPConfiguration: Record "MCP Configuration";
        MCPConfigCard: TestPage "MCP Config Card";
        ConfigId: Guid;
    begin
        // [GIVEN] An active configuration is open on the card
        MCPConfigTestHelper.EnsureSystemDefaultExists();
        ConfigId := MCPConfigTestHelper.CreateMCPConfig(true, false, false, false);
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
    procedure TestClearDefaultConfigurationFromCard()
    var
        MCPConfiguration: Record "MCP Configuration";
        SystemDefault: Record "MCP Configuration";
        MCPConfigCard: TestPage "MCP Config Card";
        ConfigId: Guid;
    begin
        // [GIVEN] A designated default configuration is open on the card
        MCPConfigTestHelper.EnsureSystemDefaultExists();
        ConfigId := MCPConfigTestHelper.CreateMCPConfig(true, false, false, false);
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
        ConfigId := MCPConfigTestHelper.CreateMCPConfig(false, false, false, false);
        OtherConfigId := MCPConfigTestHelper.CreateMCPConfig(false, false, false, false);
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
        ConfigId := MCPConfigTestHelper.CreateMCPConfig(false, false, true, false);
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
        ConfigId := MCPConfigTestHelper.CreateMCPConfig(false, true, true, false);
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
        ConfigId := MCPConfigTestHelper.CreateMCPConfig(false, false, true, false);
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
        ConfigId := MCPConfigTestHelper.CreateMCPConfig(false, false, true, false);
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
        ConfigId := MCPConfigTestHelper.CreateMCPConfig(false, false, true, false);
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
        MCPConfigTestHelper.AssertConfigurationAgentCount(ConfigId, 0);
        AssertAgentSystemTools(MCPConfigCard);
    end;

    [Test]
    procedure TestInactivePageToolsVisibilityFromServerFeatures()
    var
        MCPConfiguration: Record "MCP Configuration";
        MCPConfigCard: TestPage "MCP Config Card";
        ConfigId: Guid;
    begin
        // [FEATURE] [MCP] [Page Tools]
        // [SCENARIO] Inactive Page Tools are shown only when available.
        // [GIVEN] A configuration with all tool families disabled
        ConfigId := MCPConfigTestHelper.CreateMCPConfig(false, false, true, false);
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
        end else begin
            // [THEN] Available Page Tools are shown as inactive
            Assert.IsTrue(MCPConfigCard.ServerFeatureList.Last(), 'Page Tools row is missing');
            Assert.AreEqual('Page Tools (Preview)', MCPConfigCard.ServerFeatureList.Feature.Value, 'Not positioned on the Page Tools row');
            Assert.AreEqual('Inactive', MCPConfigCard.ServerFeatureList.Status.Value, 'Page Tools should initially be inactive');
            Assert.IsFalse(MCPConfigCard.SystemToolList.First(), 'No system tools should be active');
        end;
        MCPConfigCard.Close();
    end;

    [Test]
    procedure TestActivatePageToolsFromServerFeatures()
    var
        MCPConfiguration: Record "MCP Configuration";
        MCPConfigCard: TestPage "MCP Config Card";
        ConfigId: Guid;
    begin
        // [FEATURE] [MCP] [Page Tools]
        // [SCENARIO] Activating Page Tools saves the opt-in and exposes page system tools.
        // [GIVEN] Available Page Tools and a card positioned on the inactive Page Tools row
        if not MCPConfigTestLibrary.ArePageToolsAvailable() then
            exit;
        ConfigId := MCPConfigTestHelper.CreateMCPConfig(false, false, true, false);
        MCPConfig.EnableAPITools(ConfigId, false);
        MCPConfig.EnableDataQueryTools(ConfigId, false);
        MCPConfig.EnableAgents(ConfigId, false);
        MCPConfiguration.GetBySystemId(ConfigId);
        MCPConfigCard.OpenEdit();
        MCPConfigCard.GoToRecord(MCPConfiguration);
        Assert.IsTrue(MCPConfigCard.ServerFeatureList.Last(), 'Page Tools row is missing');
        Assert.AreEqual('Page Tools (Preview)', MCPConfigCard.ServerFeatureList.Feature.Value, 'Not positioned on the Page Tools row');
        Assert.AreEqual('Inactive', MCPConfigCard.ServerFeatureList.Status.Value, 'Page Tools should initially be inactive');

        // [WHEN] Page Tools are activated
        MCPConfigCard.ServerFeatureList.Activate.Invoke();

        // [THEN] The opt-in and active tools reflect activation
        MCPConfigCard.ServerFeatureList.Last();
        Assert.AreEqual('Active', MCPConfigCard.ServerFeatureList.Status.Value, 'Page Tools row is not Active');
        Assert.IsFalse(MCPConfigCard.ServerFeatureList.Configure.Enabled(), 'Page Tools should not expose settings');
        MCPConfiguration.GetBySystemId(ConfigId);
        Assert.IsTrue(MCPConfiguration.EnablePageTools, 'EnablePageTools was not set');
        AssertPageSystemTools(MCPConfigCard);
        MCPConfigCard.Close();
    end;

    [Test]
    procedure TestDeactivatePageToolsFromServerFeatures()
    var
        MCPConfiguration: Record "MCP Configuration";
        MCPConfigCard: TestPage "MCP Config Card";
        ConfigId: Guid;
    begin
        // [FEATURE] [MCP] [Page Tools]
        // [SCENARIO] Deactivating Page Tools clears the opt-in and removes page system tools.
        // [GIVEN] Available Page Tools and a card positioned on the active Page Tools row
        if not MCPConfigTestLibrary.ArePageToolsAvailable() then
            exit;
        ConfigId := MCPConfigTestHelper.CreateMCPConfig(false, false, true, false);
        MCPConfig.EnableAPITools(ConfigId, false);
        MCPConfig.EnableDataQueryTools(ConfigId, false);
        MCPConfig.EnableAgents(ConfigId, false);
        MCPConfig.EnablePageTools(ConfigId, true);
        MCPConfiguration.GetBySystemId(ConfigId);
        MCPConfigCard.OpenEdit();
        MCPConfigCard.GoToRecord(MCPConfiguration);
        Assert.IsTrue(MCPConfigCard.ServerFeatureList.Last(), 'Page Tools row is missing');
        Assert.AreEqual('Page Tools (Preview)', MCPConfigCard.ServerFeatureList.Feature.Value, 'Not positioned on the Page Tools row');
        Assert.AreEqual('Active', MCPConfigCard.ServerFeatureList.Status.Value, 'Page Tools should initially be active');
        AssertPageSystemTools(MCPConfigCard);

        // [WHEN] Page Tools are deactivated
        MCPConfigCard.ServerFeatureList.Deactivate.Invoke();

        // [THEN] The opt-in is cleared and page tools are removed
        MCPConfigCard.ServerFeatureList.Last();
        Assert.AreEqual('Inactive', MCPConfigCard.ServerFeatureList.Status.Value, 'Page Tools row is not Inactive');
        MCPConfiguration.GetBySystemId(ConfigId);
        Assert.IsFalse(MCPConfiguration.EnablePageTools, 'EnablePageTools was not cleared');
        Assert.IsFalse(MCPConfigCard.SystemToolList.First(), 'Page system tools should be removed after deactivation');
        MCPConfigCard.Close();
    end;

    [Test]
    procedure TestPageSystemToolsMatchAvailability()
    var
        MCPConfiguration: Record "MCP Configuration";
        MCPConfigCard: TestPage "MCP Config Card";
        ConfigId: Guid;
    begin
        // [FEATURE] [MCP] [Page Tools]
        // [SCENARIO] Saved Page Tools opt-ins expose tools only when available.
        // [GIVEN] A configuration with only Page Tools enabled
        ConfigId := MCPConfigTestHelper.CreateMCPConfig(false, false, true, false);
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

    #endregion

    #region Handlers

    [PageHandler]
    procedure CreateScopedClientMapping(var ClientMappings: TestPage "MCP Client Config. Mappings")
    begin
        Assert.IsFalse(ClientMappings.First(), 'The card must initially hide mappings for other configurations.');
        ClientMappings.New();
        ClientMappings.ConfigurationName.AssertEquals(ExpectedConfigurationName);
        ClientMappings.Pattern.SetValue('New scoped client');
        ClientMappings.Close();
    end;

    [PageHandler]
    procedure UpdateGlobalClientMapping(var ClientMappings: TestPage "MCP Client Config. Mappings")
    begin
        Assert.IsTrue(ClientMappings.GoToKey(ExpectedMappingEntryNo), 'The list must show the first configuration mapping.');
        ClientMappings.ConfigurationName.AssertEquals(ExpectedConfigurationName);
        Assert.IsTrue(ClientMappings.GoToKey(ExpectedOtherMappingEntryNo), 'The list must also show the other configuration mapping.');
        ClientMappings.ConfigurationName.AssertEquals(ExpectedOtherConfigurationName);
        ClientMappings.Pattern.SetValue('Updated client');
        ClientMappings.Close();
    end;

    [PageHandler]
    procedure ClearClientMappingFilter(var ClientMappings: TestPage "MCP Client Config. Mappings")
    begin
        Assert.IsTrue(ClientMappings.GoToKey(ExpectedMappingEntryNo), 'The card must show its own configuration mapping.');
        Assert.IsFalse(ClientMappings.GoToKey(ExpectedOtherMappingEntryNo), 'The card must initially hide mappings for other configurations.');
        ClientMappings.Filter.SetFilter("Configuration ID", '');
        Assert.IsTrue(ClientMappings.GoToKey(ExpectedOtherMappingEntryNo), 'Clearing the filter must show mappings for other configurations.');
        ClientMappings.New();
        ClientMappings.ConfigurationName.AssertEquals('');
        ClientMappings.ConfigurationName.SetValue(ExpectedOtherConfigurationName);
        ClientMappings.Pattern.SetValue('Unfiltered client');
        ClientMappings.Close();
    end;

    [ModalPageHandler]
    procedure SelectMappingConfiguration(var ConfigurationList: TestPage "MCP Config List")
    begin
        ConfigurationList.GoToKey(ExpectedConfigurationName);
        ConfigurationList.OK().Invoke();
    end;

    [PageHandler]
    procedure VerifyFilteredClientMappings(var ClientMappings: TestPage "MCP Client Config. Mappings")
    begin
        Assert.IsTrue(ClientMappings.GoToKey(ExpectedMappingEntryNo), 'The selected configuration mapping must be shown.');
        Assert.IsFalse(ClientMappings.GoToKey(ExpectedOtherMappingEntryNo), 'Mappings for other configurations must be hidden.');
        ClientMappings.Close();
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
        Configuration.GetBySystemId(MCPConfigTestHelper.CreateMCPConfig(true, false, false, false));
        OtherConfigId := MCPConfigTestHelper.CreateMCPConfig(true, false, false, false);
        OtherMappingEntryNo := MCPConfigTestHelper.CreateClientMapping(OtherConfigId, 'Other client');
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
    [HandlerFunctions('UpdateGlobalClientMapping')]
    procedure TestListEditsMappingsAcrossConfigurations()
    var
        Configuration: Record "MCP Configuration";
        OtherConfiguration: Record "MCP Configuration";
        Mapping: Record "MCP Client Config. Mapping";
        ConfigurationList: TestPage "MCP Config List";
        MappingEntryNo: Integer;
        OtherMappingEntryNo: Integer;
    begin
        // [FEATURE] [MCP] [Client Mappings]
        // [SCENARIO] The configuration list opens mappings for every configuration.
        // [GIVEN] Two configurations with their own client mappings
        Configuration.GetBySystemId(MCPConfigTestHelper.CreateMCPConfig(true, false, false, false));
        OtherConfiguration.GetBySystemId(MCPConfigTestHelper.CreateMCPConfig(true, false, false, false));
        MappingEntryNo := MCPConfigTestHelper.CreateClientMapping(Configuration.SystemId, 'Selected client');
        OtherMappingEntryNo := MCPConfigTestHelper.CreateClientMapping(OtherConfiguration.SystemId, 'Other client');
        ExpectedConfigurationName := Configuration.Name;
        ExpectedOtherConfigurationName := OtherConfiguration.Name;
        ExpectedMappingEntryNo := MappingEntryNo;
        ExpectedOtherMappingEntryNo := OtherMappingEntryNo;

        // [WHEN] The other configuration's mapping is edited while the first configuration is selected
        ConfigurationList.OpenView();
        ConfigurationList.GoToRecord(Configuration);
        ConfigurationList.ManageClientMappings.Invoke();
        ConfigurationList.Close();

        // [THEN] Only the edited mapping is updated
        Mapping.Get(MappingEntryNo);
        Mapping.TestField("Configuration ID", Configuration.SystemId);
        Mapping.TestField(Pattern, 'Selected client');
        Mapping.Get(OtherMappingEntryNo);
        Mapping.TestField("Configuration ID", OtherConfiguration.SystemId);
        Mapping.TestField(Pattern, 'Updated client');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    [HandlerFunctions('ClearClientMappingFilter')]
    procedure TestCardClientMappingFilterCanBeCleared()
    var
        Configuration: Record "MCP Configuration";
        OtherConfiguration: Record "MCP Configuration";
        Mapping: Record "MCP Client Config. Mapping";
        ConfigurationCard: TestPage "MCP Config Card";
    begin
        // [FEATURE] [MCP] [Client Mappings]
        // [SCENARIO] The filter applied when opening mappings from a configuration card can be cleared.
        // [GIVEN] Two configurations with their own client mappings
        Configuration.GetBySystemId(MCPConfigTestHelper.CreateMCPConfig(true, false, false, false));
        OtherConfiguration.GetBySystemId(MCPConfigTestHelper.CreateMCPConfig(true, false, false, false));
        ExpectedMappingEntryNo := MCPConfigTestHelper.CreateClientMapping(Configuration.SystemId, 'Selected client');
        ExpectedOtherMappingEntryNo := MCPConfigTestHelper.CreateClientMapping(OtherConfiguration.SystemId, 'Other client');
        ExpectedOtherConfigurationName := OtherConfiguration.Name;

        // [WHEN] The card opens the mappings, the filter is cleared, and a mapping is added
        ConfigurationCard.OpenEdit();
        ConfigurationCard.GoToRecord(Configuration);
        ConfigurationCard.ManageClientMappings.Invoke();
        ConfigurationCard.Close();

        // [THEN] The new mapping can belong to another configuration
        Mapping.SetRange("Configuration ID", OtherConfiguration.SystemId);
        Assert.RecordCount(Mapping, 2);
        Mapping.FindLast();
        Mapping.TestField(Pattern, 'Unfiltered client');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    [HandlerFunctions('SelectMappingConfiguration')]
    procedure TestListAssignsConfigurationByName()
    var
        Configuration: Record "MCP Configuration";
        OtherConfiguration: Record "MCP Configuration";
        Mapping: Record "MCP Client Config. Mapping";
        ClientMappings: TestPage "MCP Client Config. Mappings";
    begin
        // [FEATURE] [MCP] [Client Mappings]
        // [SCENARIO] A mapping can be created and moved to another configuration by choosing configuration names.
        // [GIVEN] Two configurations
        Configuration.GetBySystemId(MCPConfigTestHelper.CreateMCPConfig(true, false, false, false));
        OtherConfiguration.GetBySystemId(MCPConfigTestHelper.CreateMCPConfig(true, false, false, false));
        ExpectedConfigurationName := Configuration.Name;

        // [WHEN] A mapping is created by looking up the configuration name
        ClientMappings.OpenEdit();
        ClientMappings.New();
        ClientMappings.ConfigurationName.Lookup();
        ClientMappings.Pattern.SetValue('Named client');
        ClientMappings.Close();

        // [THEN] The mapping belongs to the chosen configuration
        Mapping.SetRange("Configuration ID", Configuration.SystemId);
        Assert.RecordCount(Mapping, 1);
        Mapping.FindFirst();
        Mapping.TestField(Pattern, 'Named client');

        // [WHEN] The configuration name is changed
        ClientMappings.OpenEdit();
        ClientMappings.GoToRecord(Mapping);
        ClientMappings.ConfigurationName.SetValue(OtherConfiguration.Name);
        ClientMappings.Close();

        // [THEN] The same mapping belongs to the other configuration
        Mapping.Get(Mapping."Entry No.");
        Mapping.TestField("Configuration ID", OtherConfiguration.SystemId);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    [HandlerFunctions('VerifyFilteredClientMappings')]
    procedure TestListRowOpensMappingsForItsConfiguration()
    var
        Configuration: Record "MCP Configuration";
        ConfigurationList: TestPage "MCP Config List";
    begin
        // [FEATURE] [MCP] [Client Mappings]
        // [SCENARIO] The row action on the configuration list opens only that configuration's mappings.
        // [GIVEN] Two configurations with their own client mappings
        Configuration.GetBySystemId(MCPConfigTestHelper.CreateMCPConfig(true, false, false, false));
        ExpectedMappingEntryNo := MCPConfigTestHelper.CreateClientMapping(Configuration.SystemId, 'Selected client');
        ExpectedOtherMappingEntryNo := MCPConfigTestHelper.CreateClientMapping(MCPConfigTestHelper.CreateMCPConfig(true, false, false, false), 'Other client');

        // [WHEN] The row action is used on the first configuration
        ConfigurationList.OpenView();
        ConfigurationList.GoToRecord(Configuration);
        ConfigurationList.ConfigurationClientMappings.Invoke();
        ConfigurationList.Close();

        // [THEN] The page handler verifies that only its own mapping is shown
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure TestMappingsShowInactiveConfigurations()
    var
        ClientMappings: TestPage "MCP Client Config. Mappings";
        ActiveMappingEntryNo: Integer;
        InactiveMappingEntryNo: Integer;
    begin
        // [FEATURE] [MCP] [Client Mappings]
        // [SCENARIO] The mappings list shows which mappings are ignored because their configuration is inactive.
        // [GIVEN] A mapping to an active configuration and a mapping to an inactive configuration
        ActiveMappingEntryNo := MCPConfigTestHelper.CreateClientMapping(MCPConfigTestHelper.CreateMCPConfig(true, false, false, false), 'Active client');
        InactiveMappingEntryNo := MCPConfigTestHelper.CreateClientMapping(MCPConfigTestHelper.CreateMCPConfig(false, false, false, false), 'Inactive client');

        // [WHEN] The mappings list is opened
        ClientMappings.OpenView();

        // [THEN] Each mapping shows whether its own configuration is active
        ClientMappings.GoToKey(ActiveMappingEntryNo);
        ClientMappings.ConfigurationActive.AssertEquals(true);
        ClientMappings.GoToKey(InactiveMappingEntryNo);
        ClientMappings.ConfigurationActive.AssertEquals(false);
        ClientMappings.Close();
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure TestMappingsNameDefaultConfigurationWhenSet()
    var
        Configuration: Record "MCP Configuration";
        ClientMappings: TestPage "MCP Client Config. Mappings";
        DefaultConfigurationText: Text;
    begin
        // [FEATURE] [MCP] [Client Mappings]
        // [SCENARIO] The mappings list names the default configuration only when one is set.
        // [GIVEN] A default configuration
        Configuration.GetBySystemId(MCPConfigTestHelper.CreateMCPConfig(true, false, false, false));
        MCPConfig.SetAsDefaultConfiguration(Configuration.SystemId);

        // [WHEN] The mappings list is opened
        ClientMappings.OpenView();

        // [THEN] It names the default configuration
        DefaultConfigurationText := ClientMappings.DefaultConfiguration.Value();
        Assert.IsTrue(DefaultConfigurationText.EndsWith(Configuration.Name), 'The default configuration must be named.');
        ClientMappings.Close();

        // [WHEN] The default is cleared and the mappings list is opened again
        MCPConfig.ClearDefaultConfiguration();
        ClientMappings.OpenView();

        // [THEN] No default configuration is mentioned
        Assert.IsFalse(ClientMappings.DefaultConfiguration.Visible(), 'The line must be hidden when no default configuration is set.');
        ClientMappings.Close();
    end;

    #endregion

    #region Copilot Configuration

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
        MCPConfigTestHelper.InitializeCopilotTest();
        ConfigId := MCPConfigTestHelper.CreateUnmappedCopilotTestConfiguration('Copilot');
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
        VerifyCopilotMappingChange(true);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    [HandlerFunctions('EditCopilotClientMapping,ConfirmCopilotChange')]
    procedure TestCopilotMappingEditDeclined()
    begin
        VerifyCopilotMappingChange(false);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    [HandlerFunctions('ConfirmCopilotChange')]
    procedure TestCopilotMappingReassignmentAccepted()
    begin
        // [FEATURE] [MCP] [Client Mappings]
        // [SCENARIO] Accepting the Copilot warning moves the Copilot mapping to another configuration.
        VerifyCopilotMappingReassignment(true);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    [HandlerFunctions('ConfirmCopilotChange')]
    procedure TestCopilotMappingReassignmentDeclined()
    begin
        // [FEATURE] [MCP] [Client Mappings]
        // [SCENARIO] Declining the Copilot warning keeps the Copilot mapping on its configuration.
        VerifyCopilotMappingReassignment(false);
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
        Configuration.GetBySystemId(MCPConfigTestHelper.CreateCopilotTestConfiguration(true));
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
        Configuration.GetBySystemId(MCPConfigTestHelper.CreateCopilotTestConfiguration(true));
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

    local procedure VerifyCopilotMappingChange(Accept: Boolean)
    var
        Configuration: Record "MCP Configuration";
        Mapping: Record "MCP Client Config. Mapping";
        ConfigurationCard: TestPage "MCP Config Card";
        MappingEntryNo: Integer;
    begin
        Configuration.GetBySystemId(MCPConfigTestHelper.CreateCopilotTestConfiguration(true));
        MCPConfigTestHelper.GetCopilotTestMapping(Mapping);
        MappingEntryNo := Mapping."Entry No.";
        ExpectedMappingEntryNo := MappingEntryNo;
        CopilotConfirmationResponse := Accept;
        CopilotConfirmationCount := 0;
        ConfigurationCard.OpenEdit();
        ConfigurationCard.GoToRecord(Configuration);
        ConfigurationCard.ManageClientMappings.Invoke();
        ConfigurationCard.Close();

        Mapping.Get(MappingEntryNo);
        if Accept then
            Mapping.TestField(Pattern, 'CHANGED-COPILOT')
        else
            Mapping.TestField(Pattern, 'COPILOT-COWORK');
        AssertCopilotConfirmation();
    end;

    local procedure VerifyCopilotMappingReassignment(Accept: Boolean)
    var
        Configuration: Record "MCP Configuration";
        OtherConfiguration: Record "MCP Configuration";
        Mapping: Record "MCP Client Config. Mapping";
        ClientMappings: TestPage "MCP Client Config. Mappings";
    begin
        // [GIVEN] A Copilot mapping and another configuration
        Configuration.GetBySystemId(MCPConfigTestHelper.CreateCopilotTestConfiguration(true));
        OtherConfiguration.GetBySystemId(MCPConfigTestHelper.CreateMCPConfig(true, false, false, false));
        MCPConfigTestHelper.GetCopilotTestMapping(Mapping);
        CopilotConfirmationResponse := Accept;
        CopilotConfirmationCount := 0;

        // [WHEN] The mapping's configuration name is changed in the list
        ClientMappings.OpenEdit();
        ClientMappings.GoToRecord(Mapping);
        ClientMappings.ConfigurationName.SetValue(OtherConfiguration.Name);
        ClientMappings.Close();

        // [THEN] The mapping only moves when the warning is accepted
        Mapping.Get(Mapping."Entry No.");
        if Accept then
            Mapping.TestField("Configuration ID", OtherConfiguration.SystemId)
        else
            Mapping.TestField("Configuration ID", Configuration.SystemId);
        AssertCopilotConfirmation();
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

    [PageHandler]
    procedure EditCopilotClientMapping(var ClientMappings: TestPage "MCP Client Config. Mappings")
    begin
        Assert.IsTrue(ClientMappings.GoToKey(ExpectedMappingEntryNo), 'The Copilot mapping must be present in the global list.');
        ClientMappings.Pattern.SetValue('CHANGED-COPILOT');
        ClientMappings.Close();
    end;

    #endregion
}
