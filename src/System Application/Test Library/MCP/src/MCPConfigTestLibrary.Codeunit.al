// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace System.TestLibraries.MCP;

using System.MCP;

codeunit 130131 "MCP Config Test Library"
{
    var
        MCPAgentToolsFeature: Codeunit "MCP Agent Tools Feature";
        MCPPageToolsFeature: Codeunit "MCP Page Tools Feature";
        MCPConfigImplementation: Codeunit "MCP Config Implementation";

    procedure LookupAPIObjects(): Boolean
    var
        TempMCPAPIObjectBuffer: Record "MCP API Object Buffer";
        ObjectType: Option;
    begin
        exit(MCPConfigImplementation.LookupAPIObjects(TempMCPAPIObjectBuffer, ObjectType, false));
    end;

    procedure AddToolsByAPIGroup(ConfigId: Guid)
    begin
        MCPConfigImplementation.AddToolsByAPIGroup(ConfigId);
    end;

    procedure AddStandardAPITools(ConfigId: Guid)
    begin
        MCPConfigImplementation.AddStandardAPITools(ConfigId);
    end;

    procedure LookupAPIPublisher(var APIPublisher: Text; var APIGroup: Text)
    var
        TempMCPAPIPublisherGroup: Record "MCP API Publisher Group";
    begin
        MCPConfigImplementation.GetAPIPublishers(TempMCPAPIPublisherGroup);
        MCPConfigImplementation.LookupAPIPublisher(TempMCPAPIPublisherGroup, APIPublisher, APIGroup);
    end;

    procedure LookupAPIGroup(APIPublisher: Text; var APIGroup: Text)
    var
        TempMCPAPIPublisherGroup: Record "MCP API Publisher Group";
    begin
        MCPConfigImplementation.GetAPIPublishers(TempMCPAPIPublisherGroup);
        MCPConfigImplementation.LookupAPIGroup(TempMCPAPIPublisherGroup, APIPublisher, APIGroup);
    end;

    procedure GetHighestAPIPageVersion(PageId: Integer): Text[30]
    begin
        exit(MCPConfigImplementation.GetHighestAPIPageVersion(PageId));
    end;

    procedure GenerateConnectionString(ConfigurationName: Text[100]): Text
    begin
        exit(MCPConfigImplementation.GenerateConnectionString(ConfigurationName));
    end;

    procedure EncodeForMCPHeaderIfNonAscii(Value: Text): Text
    begin
        exit(MCPConfigImplementation.EncodeForMCPHeaderIfNonAscii(Value));
    end;

    /// <summary>
    /// Returns whether MCP agent tools are available in the current environment, regardless of any configuration's opt-in.
    /// </summary>
    /// <returns>True if agent tools are available; otherwise, false.</returns>
    procedure AreAgentToolsAvailable(): Boolean
    begin
        exit(MCPAgentToolsFeature.IsAvailable());
    end;

    procedure CreateOrUpdateCopilotConfiguration()
    begin
        MCPConfigImplementation.CreateOrUpdateCopilotConfiguration();
    end;

    procedure IsCopilotConfiguration(MCPConfiguration: Record "MCP Configuration"): Boolean
    begin
        exit(MCPConfigImplementation.IsCopilotConfiguration(MCPConfiguration));
    end;

    procedure IsProtectedCopilotClientMapping(Mapping: Record "MCP Client Config. Mapping"): Boolean
    begin
        exit(MCPConfigImplementation.IsProtectedCopilotClientMapping(Mapping));
    end;

    /// <summary>
    /// Activates Agent Tools for the specified configuration through the same feature implementation as the Server Features page.
    /// Raises an error if agent tools are unavailable in the current environment.
    /// </summary>
    /// <param name="ConfigId">The SystemId (GUID) of the configuration.</param>
    procedure ActivateAgentToolsFeature(ConfigId: Guid)
    begin
        MCPAgentToolsFeature.SetActive(ConfigId, true);
    end;

    /// <summary>
    /// Returns whether MCP page tools are available in the current environment, regardless of any configuration's opt-in.
    /// </summary>
    /// <returns>True if page tools are available; otherwise, false.</returns>
    procedure ArePageToolsAvailable(): Boolean
    begin
        exit(MCPPageToolsFeature.IsAvailable());
    end;

    /// <summary>
    /// Activates or deactivates Page Tools through the same feature implementation as the Server Features page.
    /// Raises an error when activating unavailable page tools.
    /// </summary>
    /// <param name="ConfigId">The SystemId (GUID) of the configuration.</param>
    /// <param name="Active">Whether to activate Page Tools.</param>
    procedure SetPageToolsFeatureActive(ConfigId: Guid; Active: Boolean)
    begin
        MCPPageToolsFeature.SetActive(ConfigId, Active);
    end;

    /// <summary>
    /// Returns whether Page Tools are available and enabled for the specified configuration.
    /// </summary>
    /// <param name="ConfigId">The SystemId (GUID) of the configuration.</param>
    /// <returns>True if Page Tools are effectively active; otherwise, false.</returns>
    procedure IsPageToolsFeatureActive(ConfigId: Guid): Boolean
    begin
        exit(MCPPageToolsFeature.IsActive(ConfigId));
    end;

    procedure GetAgentSystemTools(var SystemTools: Dictionary of [Text, Text])
    var
        TempMCPSystemTool: Record "MCP System Tool" temporary;
    begin
        Clear(SystemTools);
        MCPAgentToolsFeature.LoadSystemTools(TempMCPSystemTool);
        if TempMCPSystemTool.FindSet() then
            repeat
                SystemTools.Add(TempMCPSystemTool."Tool Name", TempMCPSystemTool."Tool Description");
            until TempMCPSystemTool.Next() = 0;
    end;

    /// <summary>
    /// Populates a dictionary with the platform-provided page tool names and descriptions.
    /// </summary>
    /// <param name="SystemTools">The dictionary to clear and populate with page tool names and descriptions.</param>
    procedure GetPageSystemTools(var SystemTools: Dictionary of [Text, Text])
    var
        TempMCPSystemTool: Record "MCP System Tool" temporary;
    begin
        Clear(SystemTools);
        MCPPageToolsFeature.LoadSystemTools(TempMCPSystemTool);
        if TempMCPSystemTool.FindSet() then
            repeat
                SystemTools.Add(TempMCPSystemTool."Tool Name", TempMCPSystemTool."Tool Description");
            until TempMCPSystemTool.Next() = 0;
    end;

}