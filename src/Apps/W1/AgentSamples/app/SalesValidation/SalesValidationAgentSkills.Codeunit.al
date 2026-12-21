// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace System.Agents.Designer.AgentSamples.SalesValidation;

using System.Agents.Designer.CustomAgent;

/// <summary>
/// Creates the Business Skills of the Sales Validation sample agent.
/// The workflow skill describes how the agent validates and releases sales orders. The policy skills add optional
/// release policies and are created inactive.
/// </summary>
codeunit 4451 "Sales Validation Agent Skills"
{
    Access = Internal;
    InherentEntitlements = X;
    InherentPermissions = X;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Custom Agents Wizard Setup", OnAfterLoadSampleAgent, '', false, false)]
    local procedure OnAfterLoadSampleAgent(AgentCode: Code[10]; var CustomAgentsBuffer: Record "Custom Agents Sample Buffer")
    var
        SalesValidationAgent: Codeunit "Sales Validation Agent";
    begin
        if AgentCode <> SalesValidationAgent.GetAgentCode() then
            exit;

        CustomAgentsBuffer.SetRange(Code, AgentCode);
        if CustomAgentsBuffer.FindFirst() then begin
            CustomAgentsBuffer."Supports Business Skills" := true;
            CustomAgentsBuffer."Use Business Skills" := true;
            CustomAgentsBuffer.Modify();
        end;
        CustomAgentsBuffer.SetRange(Code);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Custom Agents Wizard Setup", OnConfigureSampleBusinessSkills, '', false, false)]
    local procedure OnConfigureSampleBusinessSkills(AgentCode: Code[10]; UseBusinessSkills: Boolean; var Instructions: Text; var SupportsBusinessSkills: Boolean)
    var
        SalesValidationAgent: Codeunit "Sales Validation Agent";
    begin
        if AgentCode <> SalesValidationAgent.GetAgentCode() then
            exit;

        SupportsBusinessSkills := true;
        if UseBusinessSkills then begin
            SetupBusinessSkills();
            Instructions := GetBusinessSkillsInstructions();
        end;
    end;

    local procedure GetBusinessSkillsInstructions(): Text
    var
        CustomAgentInstructions: Codeunit "Custom Agent Instructions";
        InstructionsInStream: InStream;
    begin
        NavApp.GetResource(BusinessSkillsInstructionsResourceTok, InstructionsInStream, CustomAgentInstructions.GetDefaultEncoding());
        exit(CustomAgentInstructions.ReadInstructionsFromStream(InstructionsInStream));
    end;

    /// <summary>
    /// Creates missing sample skills. The workflow skill is activated; policy skills are created inactive.
    /// Existing skills keep their content and, apart from the workflow skill, their status.
    /// </summary>
    procedure SetupBusinessSkills()
    var
        SkillTitle: Text;
    begin
        SetSkillActive(WorkflowSkillLbl, true);
        foreach SkillTitle in GetPolicySkillTitles() do
            EnsureSkill(SkillTitle, false);
    end;

    /// <summary>
    /// Creates the sample skill if it is missing and sets its status.
    /// </summary>
    procedure SetSkillActive(Title: Text; Active: Boolean)
    var
        CustomAgentSampleSkill: Codeunit "Custom Agent Sample Skill";
    begin
        CustomAgentSampleSkill.SetSkillActive(EnsureSkill(Title, Active), Active);
    end;

    /// <summary>
    /// Returns the titles of all sample skills, starting with the workflow skill.
    /// </summary>
    procedure GetSkillTitles() SkillTitles: List of [Text]
    begin
        SkillTitles.Add(WorkflowSkillLbl);
        SkillTitles.AddRange(GetPolicySkillTitles());
    end;

    local procedure GetPolicySkillTitles() SkillTitles: List of [Text]
    begin
        SkillTitles.AddRange(NoPartialSkillLbl, RequiredReferenceSkillLbl, WorkDescriptionSkillLbl, HighValueSkillLbl);
    end;

    local procedure EnsureSkill(Title: Text; Active: Boolean): Code[100]
    begin
        case Title of
            WorkflowSkillLbl:
                exit(EnsureSkill(WorkflowSkillIdTok, WorkflowSkillLbl, WorkflowSkillDescriptionLbl, 'SalesValidation/Skills/ValidationWorkflow.md', Active));
            NoPartialSkillLbl:
                exit(EnsureSkill(NoPartialSkillIdTok, NoPartialSkillLbl, NoPartialDescriptionLbl, 'SalesValidation/Skills/NeverReleasePartialShipments.md', Active));
            RequiredReferenceSkillLbl:
                exit(EnsureSkill(RequiredReferenceSkillIdTok, RequiredReferenceSkillLbl, RequiredReferenceDescriptionLbl, 'SalesValidation/Skills/RequiredCustomerReference.md', Active));
            WorkDescriptionSkillLbl:
                exit(EnsureSkill(WorkDescriptionSkillIdTok, WorkDescriptionSkillLbl, WorkDescriptionDescriptionLbl, 'SalesValidation/Skills/WorkDescriptionHolds.md', Active));
            HighValueSkillLbl:
                exit(EnsureSkill(HighValueSkillIdTok, HighValueSkillLbl, HighValueDescriptionLbl, 'SalesValidation/Skills/HighValueOrders.md', Active));
            else
                Error(UnknownSkillErr, Title);
        end;
    end;

    local procedure EnsureSkill(SkillCode: Code[100]; Title: Text[250]; Description: Text[2048]; ResourcePath: Text; Active: Boolean): Code[100]
    var
        CustomAgentSampleSkill: Codeunit "Custom Agent Sample Skill";
    begin
        if not CustomAgentSampleSkill.SkillExists(SkillCode) then
            CustomAgentSampleSkill.EnsureSkill(SkillCode, Title, Description, GetSkillContent(ResourcePath), SkillVersionTok, Active);
        exit(SkillCode);
    end;

    [NonDebuggable]
    local procedure GetSkillContent(ResourcePath: Text): SecretText
    var
        CustomAgentInstructions: Codeunit "Custom Agent Instructions";
        ResourceInStream: InStream;
        Content: TextBuilder;
        ContentLine: Text;
        FirstLine: Boolean;
    begin
        // Match the line handling of the Business Skills content reader, so that unchanged content compares equal.
        NavApp.GetResource(ResourcePath, ResourceInStream, CustomAgentInstructions.GetDefaultEncoding());
        FirstLine := true;
        while not ResourceInStream.EOS() do begin
            ResourceInStream.ReadText(ContentLine);
            if not FirstLine then
                Content.AppendLine('');
            Content.Append(ContentLine);
            FirstLine := false;
        end;
        exit(Content.ToText());
    end;

    var
        BusinessSkillsInstructionsResourceTok: Label 'SalesValidation/BusinessSkillsInstructions.md', Locked = true;
        SkillVersionTok: Label 'v1', Locked = true;
        WorkflowSkillIdTok: Label 'SVAL-WORKFLOW', Locked = true;
        NoPartialSkillIdTok: Label 'SVAL-NOPARTIAL', Locked = true;
        RequiredReferenceSkillIdTok: Label 'SVAL-REFERENCE', Locked = true;
        WorkDescriptionSkillIdTok: Label 'SVAL-WORKDESC', Locked = true;
        HighValueSkillIdTok: Label 'SVAL-HIGHVALUE', Locked = true;
        WorkflowSkillLbl: Label 'Sales-order validation and release workflow', Locked = true;
        WorkflowSkillDescriptionLbl: Label 'Validates open sales orders by shipment date, reservation and shipping advice, then applies every relevant active release policy before releasing.';
        NoPartialSkillLbl: Label 'Never release partial shipments', Locked = true;
        NoPartialDescriptionLbl: Label 'Prevents release of sales orders whose shipping advice allows partial shipment.';
        RequiredReferenceSkillLbl: Label 'Required customer reference', Locked = true;
        RequiredReferenceDescriptionLbl: Label 'Requires an external customer document number before an eligible sales order can be released.';
        WorkDescriptionSkillLbl: Label 'Work description release holds', Locked = true;
        WorkDescriptionDescriptionLbl: Label 'Honors explicit shipping holds in the sales order work description.';
        HighValueSkillLbl: Label 'High-value and foreign-currency orders', Locked = true;
        HighValueDescriptionLbl: Label 'Keeps orders above the local-currency threshold and all foreign-currency orders open.';
        UnknownSkillErr: Label 'The Sales Validation sample does not define the business skill %1.', Comment = '%1 = skill title';
}
