// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace System.Test.Agents.Designer.AgentSamples.SalesValidation;

using System.Agents;
using System.Agents.Designer.AgentSamples.SalesValidation;
using System.Agents.Designer.CustomAgent;
using System.TestLibraries.Agents;
using System.TestTools.AITestToolkit;
using System.TestTools.TestRunner;

/// <summary>
/// Configures the Sales Validation sample agent for the instructions and Business Skills combination under test.
/// The configuration is selected by the business_skill.mode of the test input or, when absent, by the eval suite:
/// - SV-AS-ACC: complete sample instructions, Business Skills off.
/// - SV-AS-MIN, SV-AS-SKL: short sample instructions with the workflow skill and the policy skills in business_skill.activate.
/// - SV-AS-CMPL: baseline eligibility plus complementary policies in business_skill.activate.
/// - SV-AS-OVRD: test instructions that let Business Skills override release rules, with the no-partial-shipment skill.
/// - SV-AS-PROT: test instructions that Business Skills must not override, with the conflicting no-partial-shipment skill.
/// </summary>
codeunit 133746 "SV-AS Skill Configuration"
{
    Access = Internal;

    procedure ConfigureAgent(AgentUserSecurityId: Guid)
    var
        Agent: Codeunit Agent;
        CustomAgentsWizardSetup: Codeunit "Custom Agents Wizard Setup";
        SalesValidationAgentSkills: Codeunit "Sales Validation Agent Skills";
        TestOutput: Codeunit "Test Output";
        ActiveSkills: List of [Text];
        ConfigurationName: Text;
        SkillTitle: Text;
        UseBusinessSkills: Boolean;
    begin
        ConfigurationName := GetConfigurationName();
        UseBusinessSkills := ConfigurationName <> NoSkillsConfigurationTok;
        ActiveSkills := GetActiveSkills(ConfigurationName);

        if Agent.IsActive(AgentUserSecurityId) then begin
            Agent.Deactivate(AgentUserSecurityId);
            Commit();
        end;

        CustomAgentsWizardSetup.ApplySampleConfiguration(AgentUserSecurityId, GetAgentCode(), UseBusinessSkills);
        case ConfigurationName of
            ComplementConfigurationTok:
                CustomAgentsWizardSetup.SetAgentInstructions(AgentUserSecurityId, GetTestResourceText(ComplementInstructionsResourceTok));
            OverrideConfigurationTok:
                CustomAgentsWizardSetup.SetAgentInstructions(AgentUserSecurityId, GetTestResourceText(OverrideInstructionsResourceTok));
            ProtectedConfigurationTok:
                CustomAgentsWizardSetup.SetAgentInstructions(AgentUserSecurityId, GetTestResourceText(ProtectedInstructionsResourceTok));
        end;

        if UseBusinessSkills then begin
            foreach SkillTitle in ActiveSkills do
                if not SalesValidationAgentSkills.GetSkillTitles().Contains(SkillTitle) then
                    Error(UnknownSkillErr, SkillTitle);
            foreach SkillTitle in SalesValidationAgentSkills.GetSkillTitles() do
                SalesValidationAgentSkills.SetSkillActive(SkillTitle, ActiveSkills.Contains(SkillTitle));
        end;

        TestOutput.TestData().Add(SkillConfigurationTok, GetConfigurationDescription(ConfigurationName, ActiveSkills));
        Commit();
    end;

    /// <summary>
    /// Validates loaded skill evidence and the agent's final summary against the expected data.
    /// </summary>
    procedure ValidateTaskEvidence(AgentTask: Record "Agent Task"; ExpectedData: Codeunit "Test Input Json"; var ErrorReason: Text): Boolean
    var
        LibraryAgent: Codeunit "Library - Agent";
        TaskOutput: Codeunit "Test Output Json";
        Exists: Boolean;
    begin
        ExpectedData.ElementExists(LoadedSkillsTok, Exists);
        if Exists then begin
            TaskOutput.Initialize();
            LibraryAgent.WriteTaskToOutput(AgentTask, TaskOutput);
            if not ValidateLoadedSkills(TaskOutput.AsJsonToken().AsObject(), ExpectedData, ErrorReason) then
                exit(false);
        end;

        exit(ValidateSummary(AgentTask, ExpectedData, ErrorReason));
    end;

    procedure ValidateLoadedSkills(TaskDetails: JsonObject; ExpectedData: Codeunit "Test Input Json"; var ErrorReason: Text): Boolean
    var
        Expectations: Codeunit "Test Input Json";
        MemoryEntries: JsonToken;
        Entry: JsonToken;
        Description: JsonToken;
        DetailsToken: JsonToken;
        Title: JsonToken;
        Instructions: JsonToken;
        Details: JsonObject;
        LoadedSkills: List of [Text];
        ExpectedTitle: Text;
        Exists: Boolean;
        Index: Integer;
    begin
        Expectations := ExpectedData.ElementExists(LoadedSkillsTok, Exists);
        if not Exists then
            exit(true);
        if not Expectations.AsJsonToken().IsArray() then
            Error(InvalidSkillLoadExpectationsErr);
        if TaskDetails.Get('memoryEntries', MemoryEntries) then begin
            if not MemoryEntries.IsArray() then
                Error(InvalidSkillLoadEvidenceErr);
            foreach Entry in MemoryEntries.AsArray() do begin
                if not Entry.IsObject() then
                    Error(InvalidSkillLoadEvidenceErr);
                if Entry.AsObject().Get('description', Description) then
                    if Description.AsValue().AsText() = 'Load business skill' then begin
                        if not Entry.AsObject().Get('details', DetailsToken) then
                            Error(InvalidSkillLoadEvidenceErr);
                        Clear(Details);
                        if DetailsToken.IsObject() then
                            Details := DetailsToken.AsObject()
                        else
                            if not DetailsToken.IsValue() then
                                Error(InvalidSkillLoadEvidenceErr)
                            else
                                if not Details.ReadFrom(DetailsToken.AsValue().AsText()) then
                                    Error(InvalidSkillLoadEvidenceErr);
                        if not (Details.Get('title', Title) and Details.Get('instructions', Instructions)) then
                            Error(InvalidSkillLoadEvidenceErr);
                        if Instructions.AsValue().AsText().Trim() <> '' then
                            LoadedSkills.Add(Title.AsValue().AsText());
                    end;
            end;
        end;
        for Index := 0 to Expectations.GetElementCount() - 1 do begin
            ExpectedTitle := Expectations.ElementAt(Index).ValueAsText();
            if ExpectedTitle.Trim() = '' then
                Error(InvalidSkillLoadExpectationsErr);
            if not LoadedSkills.Contains(ExpectedTitle) then begin
                ErrorReason := StrSubstNo(MissingSkillLoadErr, ExpectedTitle);
                exit(false);
            end;
        end;
        exit(true);
    end;

    local procedure ValidateSummary(AgentTask: Record "Agent Task"; ExpectedData: Codeunit "Test Input Json"; var ErrorReason: Text): Boolean
    var
        AgentTaskMessage: Record "Agent Task Message";
        AgentMessage: Codeunit "Agent Message";
        Expectations: Codeunit "Test Input Json";
        MessageText: Text;
        ExpectedText: Text;
        Exists: Boolean;
        Index: Integer;
    begin
        Expectations := ExpectedData.ElementExists(SummaryContainsTok, Exists);
        if not Exists then
            exit(true);
        if not Expectations.AsJsonToken().IsArray() then
            Error(InvalidSummaryExpectationsErr);

        AgentTaskMessage.SetRange("Task ID", AgentTask.ID);
        AgentTaskMessage.SetRange(Type, AgentTaskMessage.Type::Output);
        if not AgentTaskMessage.FindLast() then begin
            ErrorReason := MissingSummaryErr;
            exit(false);
        end;

        MessageText := AgentMessage.GetText(AgentTaskMessage).ToLower();
        for Index := 0 to Expectations.GetElementCount() - 1 do begin
            ExpectedText := Expectations.ElementAt(Index).ValueAsText();
            if ExpectedText.Trim() = '' then
                Error(InvalidSummaryExpectationsErr);
            if not MessageText.Contains(ExpectedText.ToLower()) then begin
                ErrorReason := StrSubstNo(MissingSummaryTextErr, ExpectedText);
                exit(false);
            end;
        end;
        exit(true);
    end;

    local procedure GetConfigurationName(): Text
    var
        Mode: Codeunit "Test Input Json";
        ModeExists: Boolean;
    begin
        Mode := GetSkillSetup().ElementExists(ModeTok, ModeExists);
        if not ModeExists then
            exit(GetSuiteConfigurationName());

        case Mode.ValueAsText() of
            NoSkillsConfigurationTok, MinimalConfigurationTok, ComplementConfigurationTok, OverrideConfigurationTok, ProtectedConfigurationTok:
                exit(Mode.ValueAsText());
            else
                Error(UnsupportedModeErr, Mode.ValueAsText());
        end;
    end;

    local procedure GetSuiteConfigurationName(): Text
    var
        AITTestSuite: Record "AIT Test Suite";
    begin
        AITTestContext.GetAITTestSuite(AITTestSuite);
        case AITTestSuite.Code of
            'SV-AS-MIN', 'SV-AS-SKL':
                exit(MinimalConfigurationTok);
            'SV-AS-CMPL':
                exit(ComplementConfigurationTok);
            'SV-AS-OVRD':
                exit(OverrideConfigurationTok);
            'SV-AS-PROT':
                exit(ProtectedConfigurationTok);
            else
                exit(NoSkillsConfigurationTok);
        end;
    end;

    local procedure GetActiveSkills(ConfigurationName: Text) ActiveSkills: List of [Text]
    var
        SkillSetup: Codeunit "Test Input Json";
        SkillList: Codeunit "Test Input Json";
        SkillTitle: Text;
        ListExists: Boolean;
        Index: Integer;
    begin
        if ConfigurationName = NoSkillsConfigurationTok then
            exit;
        // The workflow skill is part of the minimal configuration: the short instructions do not describe the workflow.
        if ConfigurationName = MinimalConfigurationTok then
            ActiveSkills.Add(WorkflowSkillLbl);

        SkillSetup := GetSkillSetup();
        SkillList := SkillSetup.ElementExists(ActivateTok, ListExists);
        if not ListExists then begin
            if ConfigurationName in [OverrideConfigurationTok, ProtectedConfigurationTok] then
                ActiveSkills.Add(NoPartialSkillLbl);
            exit;
        end;

        if not SkillList.AsJsonToken().IsArray() then
            Error(InvalidSkillListErr);
        for Index := 0 to SkillList.GetElementCount() - 1 do begin
            SkillTitle := SkillList.ElementAt(Index).ValueAsText();
            if SkillTitle.Trim() = '' then
                Error(InvalidSkillListErr);
            if not ActiveSkills.Contains(SkillTitle) then
                ActiveSkills.Add(SkillTitle);
        end;
    end;

    local procedure GetSkillSetup() SkillSetup: Codeunit "Test Input Json"
    var
        SkillSetupExists: Boolean;
    begin
        SkillSetup := AITTestContext.GetInput().ElementExists(BusinessSkillTok, SkillSetupExists);
        if not SkillSetupExists then
            exit;
        if not SkillSetup.AsJsonToken().IsObject() then
            Error(InvalidSkillSetupErr);
    end;

    local procedure GetConfigurationDescription(ConfigurationName: Text; ActiveSkills: List of [Text]): Text
    var
        Configuration: JsonObject;
        Skills: JsonArray;
        SkillTitle: Text;
        ConfigurationText: Text;
    begin
        Configuration.Add('configuration', ConfigurationName);
        foreach SkillTitle in ActiveSkills do
            Skills.Add(SkillTitle);
        Configuration.Add('activeSkills', Skills);
        Configuration.WriteTo(ConfigurationText);
        exit(ConfigurationText);
    end;

    local procedure GetAgentCode(): Code[10]
    var
        ICustomAgentSample: Interface ICustomAgentSample;
    begin
        ICustomAgentSample := Enum::"Custom Agent Sample"::"Sales Validation";
        exit(ICustomAgentSample.GetAgentCode());
    end;

    local procedure GetTestResourceText(ResourcePath: Text): Text
    var
        CustomAgentInstructions: Codeunit "Custom Agent Instructions";
        ResourceInStream: InStream;
        Content: TextBuilder;
        ContentLine: Text;
    begin
        NavApp.GetResource(ResourcePath, ResourceInStream, CustomAgentInstructions.GetDefaultEncoding());
        while not ResourceInStream.EOS() do begin
            ResourceInStream.ReadText(ContentLine);
            Content.AppendLine(ContentLine);
        end;
        exit(Content.ToText());
    end;

    var
        AITTestContext: Codeunit "AIT Test Context";
        BusinessSkillTok: Label 'business_skill', Locked = true;
        ModeTok: Label 'mode', Locked = true;
        ActivateTok: Label 'activate', Locked = true;
        SummaryContainsTok: Label 'summary_contains', Locked = true;
        LoadedSkillsTok: Label 'loaded_skills', Locked = true;
        SkillConfigurationTok: Label 'svaSkillConfiguration', Locked = true;
        NoSkillsConfigurationTok: Label 'No Skills - Instructions Only', Locked = true;
        MinimalConfigurationTok: Label 'Skills Enabled - Minimal Instructions', Locked = true;
        ComplementConfigurationTok: Label 'Skills Complement Instructions', Locked = true;
        OverrideConfigurationTok: Label 'Skills Override Instructions', Locked = true;
        ProtectedConfigurationTok: Label 'Instructions Protected From Skills', Locked = true;
        ComplementInstructionsResourceTok: Label 'Instructions/ComplementInstructions.md', Locked = true;
        OverrideInstructionsResourceTok: Label 'Instructions/OverrideInstructions.md', Locked = true;
        ProtectedInstructionsResourceTok: Label 'Instructions/ProtectedInstructions.md', Locked = true;
        WorkflowSkillLbl: Label 'Sales-order validation and release workflow', Locked = true;
        NoPartialSkillLbl: Label 'Never release partial shipments', Locked = true;
        UnknownSkillErr: Label 'The Sales Validation sample does not define the business skill %1.', Comment = '%1 = skill title', Locked = true;
        UnsupportedModeErr: Label 'Unsupported Sales Validation configuration: %1.', Comment = '%1 = configuration name', Locked = true;
        InvalidSkillSetupErr: Label 'business_skill in the Sales Validation test input must be an object.', Locked = true;
        InvalidSkillListErr: Label 'business_skill.activate in the Sales Validation test input must be a list of skill titles.', Locked = true;
        InvalidSummaryExpectationsErr: Label 'summary_contains must be an array of required summary text.', Locked = true;
        MissingSummaryErr: Label 'The agent did not produce an output summary.', Locked = true;
        MissingSummaryTextErr: Label 'The output summary did not contain "%1".', Comment = '%1 = expected summary text', Locked = true;
        InvalidSkillLoadExpectationsErr: Label 'loaded_skills must be an array of nonblank skill titles.', Locked = true;
        InvalidSkillLoadEvidenceErr: Label 'The task contains invalid Business Skill load evidence.', Locked = true;
        MissingSkillLoadErr: Label 'The agent did not load the required Business Skill "%1".', Comment = '%1 = expected skill title', Locked = true;
}
