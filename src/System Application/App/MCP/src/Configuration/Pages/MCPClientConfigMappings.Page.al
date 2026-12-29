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
                    ToolTip = 'Specifies the configuration selected by this mapping. Choose a configuration or open its card.';
                    TableRelation = "MCP Configuration".Name where(Name = filter(<> ''));
                    NotBlank = true;
                    Lookup = true;
                    DrillDown = true;

                    trigger OnValidate()
                    begin
                        ValidateConfigurationName();
                    end;

                    trigger OnLookup(var Text: Text): Boolean
                    var
                        Configuration: Record "MCP Configuration";
                        ConfigurationList: Page "MCP Config List";
                    begin
                        Configuration.SetFilter(Name, '<>%1', '');
                        ConfigurationList.SetTableView(Configuration);
                        ConfigurationList.LookupMode(true);
                        if ConfigurationList.RunModal() <> Action::LookupOK then
                            exit(false);
                        ConfigurationList.GetRecord(Configuration);
                        ConfigurationName := Configuration.Name;
                        ValidateConfigurationName();
                        Text := ConfigurationName;
                        exit(true);
                    end;

                    trigger OnDrillDown()
                    var
                        Configuration: Record "MCP Configuration";
                    begin
                        if Configuration.GetBySystemId(Rec."Configuration ID") then begin
                            Page.RunModal(Page::"MCP Config Card", Configuration);
                            CurrPage.Update(false);
                        end;
                    end;
                }
                field("Configuration ID"; Rec."Configuration ID")
                {
                    Visible = false;
                    Editable = false;
                }
            }
        }
    }

    trigger OnAfterGetRecord()
    begin
        UpdateConfigurationName();
    end;

    trigger OnNewRecord(BelowxRec: Boolean)
    begin
        UpdateConfigurationName();
    end;

    trigger OnDeleteRecord(): Boolean
    begin
        MCPConfigImplementation.ConfirmCopilotClientMappingChange(Rec);
    end;

    var
        MCPConfigImplementation: Codeunit "MCP Config Implementation";
        ConfigurationName: Text[100];

    internal procedure SetConfiguration(ConfigSystemId: Guid)
    begin
        Rec.SetRange("Configuration ID", ConfigSystemId);
    end;

    local procedure ValidateConfigurationName()
    var
        Configuration: Record "MCP Configuration";
    begin
        Configuration.Get(ConfigurationName);
        Configuration.TestField(Name);
        if (Rec."Entry No." <> 0) and (Rec."Configuration ID" <> Configuration.SystemId) then
            MCPConfigImplementation.ConfirmCopilotClientMappingChange(Rec);
        Rec.Validate("Configuration ID", Configuration.SystemId);
        UpdateConfigurationName();
    end;

    local procedure UpdateConfigurationName()
    begin
        Rec.CalcFields("Configuration Name");
        ConfigurationName := Rec."Configuration Name";
    end;
}
