// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace System.MCP;

page 8380 "MCP Client Config. Mappings"
{
    Caption = 'MCP Client Configuration Mappings';
    PageType = List;
    ApplicationArea = All;
    SourceTable = "MCP Client Config. Mapping";
    PopulateAllFields = true;
    DelayedInsert = true;
    Extensible = false;
    InherentEntitlements = X;
    InherentPermissions = X;

    layout
    {
        area(Content)
        {
            field(DefaultConfiguration; DefaultConfigurationText)
            {
                Caption = 'Default Configuration';
                ToolTip = 'Specifies the configuration used when no mapping applies and the connection doesn''t specify a configuration.';
                ShowCaption = false;
                Editable = false;
                Visible = DefaultConfigurationText <> '';
            }
            repeater(Mappings)
            {
                field("Identifier Type"; Rec."Identifier Type")
                {
                    trigger OnValidate()
                    begin
                        if (Rec."Entry No." <> 0) and (Rec."Identifier Type" <> xRec."Identifier Type") then
                            MCPConfigImplementation.ConfirmCopilotClientMappingChange(xRec);
                    end;
                }
                field("Match Operator"; Rec."Match Operator")
                {
                    trigger OnValidate()
                    begin
                        if (Rec."Entry No." <> 0) and (Rec."Match Operator" <> xRec."Match Operator") then
                            MCPConfigImplementation.ConfirmCopilotClientMappingChange(xRec);
                    end;
                }
                field(Pattern; Rec.Pattern)
                {
                    trigger OnValidate()
                    begin
                        if (Rec."Entry No." <> 0) and (Rec.Pattern <> xRec.Pattern) then
                            MCPConfigImplementation.ConfirmCopilotClientMappingChange(xRec);
                    end;
                }
                field(ConfigurationName; ConfigurationName)
                {
                    Caption = 'Configuration Name';
                    ToolTip = 'Specifies the configuration selected by this mapping.';
                    TableRelation = "MCP Configuration".Name where(Name = filter(<> ''));
                    LookupPageId = "MCP Config List";
                    NotBlank = true;

                    trigger OnValidate()
                    begin
                        ValidateConfigurationName();
                    end;
                }
                field(ConfigurationActive; ConfigurationActive)
                {
                    Caption = 'Configuration Active';
                    ToolTip = 'Specifies whether the configuration is active. Mappings to inactive configurations are ignored.';
                    Editable = false;
                }
                field("Configuration ID"; Rec."Configuration ID")
                {
                    Visible = false;
                    Editable = false;
                }
            }
        }
    }

    trigger OnOpenPage()
    var
        DefaultConfigurationName: Text[100];
    begin
        DefaultConfigurationName := MCPConfigImplementation.GetDesignatedDefaultConfigurationName();
        if DefaultConfigurationName <> '' then
            DefaultConfigurationText := StrSubstNo(DefaultConfigurationLbl, DefaultConfigurationName);
    end;

    trigger OnAfterGetRecord()
    begin
        UpdateConfigurationFields();
    end;

    trigger OnNewRecord(BelowxRec: Boolean)
    begin
        UpdateConfigurationFields();
    end;

    trigger OnDeleteRecord(): Boolean
    begin
        MCPConfigImplementation.ConfirmCopilotClientMappingChange(Rec);
    end;

    var
        MCPConfigImplementation: Codeunit "MCP Config Implementation";
        ConfigurationName: Text[100];
        DefaultConfigurationText: Text;
        ConfigurationActive: Boolean;
        DefaultConfigurationLbl: Label 'If no mapping to an active configuration matches, clients use the default configuration: %1', Comment = '%1 = configuration name';

    local procedure ValidateConfigurationName()
    var
        Configuration: Record "MCP Configuration";
    begin
        Configuration.Get(ConfigurationName);
        Configuration.TestField(Name);
        if (Rec."Entry No." <> 0) and (Rec."Configuration ID" <> Configuration.SystemId) then
            MCPConfigImplementation.ConfirmCopilotClientMappingChange(Rec);
        Rec.Validate("Configuration ID", Configuration.SystemId);
        UpdateConfigurationFields();
    end;

    local procedure UpdateConfigurationFields()
    begin
        Rec.CalcFields("Configuration Name");
        ConfigurationName := Rec."Configuration Name";
        ConfigurationActive := MCPConfigImplementation.IsConfigurationActive(Rec."Configuration ID");
    end;
}
