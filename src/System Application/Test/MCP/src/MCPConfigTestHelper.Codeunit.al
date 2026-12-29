// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace System.Test.MCP;

using System.MCP;
using System.TestLibraries.Environment;
using System.TestLibraries.Utilities;

codeunit 130138 "MCP Config Test Helper"
{
    Access = Internal;

    var
        Any: Codeunit Any;
        Assert: Codeunit "Library Assert";
        MCPConfig: Codeunit "MCP Config";

    procedure CreateClientMapping(ConfigId: Guid; Pattern: Text[250]): Integer
    var
        Mapping: Record "MCP Client Config. Mapping";
    begin
        Mapping."Configuration ID" := ConfigId;
        Mapping.Pattern := Pattern;
        Mapping.Insert(true);
        exit(Mapping."Entry No.");
    end;

    procedure AssertEmptyConfigurationWarning(ConfigId: Guid; ExpectedCount: Integer)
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

    procedure CreateMCPConfig(Active: Boolean; DynamicToolMode: Boolean; AllowCreateUpdateDeleteTools: Boolean; DiscoverReadOnlyObjects: Boolean): Guid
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

    procedure InsertConfigurationAgent(ConfigId: Guid; AgentId: Guid; AgentName: Text[80])
    var
        MCPConfigurationAgent: Record "MCP Configuration Agent";
    begin
        MCPConfigurationAgent.ID := ConfigId;
        MCPConfigurationAgent."Agent ID" := AgentId;
        MCPConfigurationAgent."Agent Name" := AgentName;
        MCPConfigurationAgent.Insert();
    end;

    procedure AssertConfigurationAgentCount(ConfigId: Guid; ExpectedCount: Integer)
    var
        MCPConfigurationAgent: Record "MCP Configuration Agent";
    begin
        MCPConfigurationAgent.SetRange(ID, ConfigId);
        Assert.AreEqual(ExpectedCount, MCPConfigurationAgent.Count(), 'Unexpected configured agent count');
    end;

    procedure EnsureSystemDefaultExists()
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

    procedure CreateCopilotTestConfiguration(Active: Boolean): Guid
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

    procedure InitializeCopilotTest()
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

    procedure CreateUnmappedCopilotTestConfiguration(Name: Text[100]): Guid
    var
        Configuration: Record "MCP Configuration";
    begin
        if Configuration.Get(Name) then
            Configuration.Rename(CopyStr(Format(CreateGuid()), 1, MaxStrLen(Configuration.Name)));
        exit(MCPConfig.CreateConfiguration(Name, 'Preserved description'));
    end;

    procedure CreateCopilotTestMapping(ConfigId: Guid; Pattern: Text[250]): Integer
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

    procedure GetCopilotTestMapping(var Mapping: Record "MCP Client Config. Mapping")
    begin
        Mapping.Reset();
        Mapping.SetRange("Identifier Type", Mapping."Identifier Type"::UserAgent);
        Mapping.SetRange("Match Operator", Mapping."Match Operator"::StartsWith);
        Mapping.SetFilter(Pattern, '@COPILOT-COWORK');
        Assert.RecordCount(Mapping, 1);
        Mapping.FindFirst();
    end;
}
