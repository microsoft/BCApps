// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace System.AI.BusinessSkills;

/// <summary>
/// Lists canonical skills and opens the skill card for standard creation and editing.
/// The page writes through "Business Skill Impl.", because the platform table has no table triggers.
/// </summary>
page 4160 "Business Skills"
{
    PageType = List;
    RefreshOnActivate = true;
    Caption = 'Business Skills';
    SourceTable = "Business Skill";
    CardPageId = "Business Skill Card";
    Editable = true;
    InsertAllowed = true;
    ModifyAllowed = true;
    DeleteAllowed = true;
    Extensible = true;
    ApplicationArea = All;
    UsageCategory = Lists;
    AdditionalSearchTerms = 'Business Skill, policies, workflows, skills';
    InherentEntitlements = X;
    InherentPermissions = X;
    AboutTitle = 'About business skills';
    AboutText = 'Manage existing business skills or create your own custom skills to guide how **Copilot and agents** work in Business Central.';

    layout
    {
        area(Content)
        {
            repeater(Skills)
            {
                field(ID; Rec.ID)
                {
                    Visible = false;
                }
                field(Title; Rec.Title)
                {
                    Caption = 'Name';
                    Editable = false;
                    ToolTip = 'Specifies the name shown when Copilot or an agent uses this skill.';
                }
                field(Description; Rec.Description) { Editable = false; }
                field(Status; Rec.Status) { Editable = false; }
                field("Read-Only"; Rec."Read-Only") { Editable = false; }
            }
        }
    }

    actions
    {
        area(Processing)
        {
            action(Activate)
            {
                Caption = 'Activate';
                ToolTip = 'Set the selected skills to Active, making them visible to the Business Skill Service.';
                Image = Approve;
                Enabled = Rec.ID <> 0;

                trigger OnAction()
                var
                    SelectedSkill: Record "Business Skill";
                begin
                    CurrPage.SaveRecord();
                    CurrPage.SetSelectionFilter(SelectedSkill);
                    if SelectedSkill.FindSet(true) then
                        repeat
                            BusinessSkillImpl.ActivateSkill(SelectedSkill.ID);
                        until SelectedSkill.Next() = 0;
                    Rec.Get(Rec.ID);
                    CurrPage.Update(false);
                end;
            }
            action(Deactivate)
            {
                Caption = 'Deactivate';
                ToolTip = 'Stop including the selected skills in discovery without deleting their content.';
                Image = Cancel;
                Enabled = Rec.ID <> 0;

                trigger OnAction()
                var
                    SelectedSkill: Record "Business Skill";
                begin
                    CurrPage.SaveRecord();
                    CurrPage.SetSelectionFilter(SelectedSkill);
                    if SelectedSkill.FindSet(true) then
                        repeat
                            BusinessSkillImpl.DeactivateSkill(SelectedSkill.ID);
                        until SelectedSkill.Next() = 0;
                    Rec.Get(Rec.ID);
                    CurrPage.Update(false);
                end;
            }
            fileuploadaction(Import)
            {
                Caption = 'Import';
                ToolTip = 'Import skills from XML or Markdown files. Imported skills are inactive manual skills with new skill IDs.';
                Image = Import;
                AllowMultipleFiles = true;
                AllowedFileExtensions = '.xml', '.md';

                trigger OnAction(Files: List of [FileUpload])
                var
                    BusinessSkillPort: Codeunit "Business Skill Port";
                    SkillsCreated: Integer;
                begin
                    SkillsCreated := BusinessSkillPort.ImportSkills(Files);
                    Commit();
                    CurrPage.Update(false);
                    if SkillsCreated > 0 then
                        Message(ImportSummaryLbl, SkillsCreated);
                end;
            }
            action(Export)
            {
                Caption = 'Export';
                ToolTip = 'Export the selected manual skills to an XML file.';
                Image = Export;

                trigger OnAction()
                var
                    Skill: Record "Business Skill";
                    BusinessSkillPort: Codeunit "Business Skill Port";
                begin
                    CurrPage.SetSelectionFilter(Skill);
                    BusinessSkillPort.ExportSkills(Skill);
                end;
            }
            action(CopyToEdit)
            {
                Caption = 'Copy';
                ToolTip = 'Create an editable manual copy with a new skill ID and the current content, starting at version v1.0.';
                Image = Copy;
                Enabled = Rec.ID <> 0;

                trigger OnAction()
                var
                    Skill: Record "Business Skill";
                begin
                    CurrPage.SaveRecord();
                    Skill.Get(BusinessSkillImpl.CopySkill(Rec.ID));
                    Commit();
                    Page.Run(Page::"Business Skill Card", Skill);
                end;
            }
        }
        area(Promoted)
        {
            group(Activation)
            {
                Caption = 'Activate';
                ShowAs = SplitButton;

                actionref(ActivateRef; Activate) { }
                actionref(DeactivateRef; Deactivate) { }
            }
            group(ExportImport)
            {
                Caption = 'Export';
                ShowAs = SplitButton;

                actionref(ExportRef; Export) { }
                actionref(ImportRef; Import) { }
            }
            actionref(CopyRef; CopyToEdit) { }
        }
    }

    trigger OnInsertRecord(BelowxRec: Boolean): Boolean
    var
        Builder: Codeunit "Business Skill Builder";
    begin
        Builder.Initialize('', Rec.Title, BusinessSkillImpl.GetContentFromBuffer(Rec))
            .SetManual(true)
            .SetDescription(Rec.Description)
            .SetContentLocked(Rec."Read-Only")
            .SetActive(Rec.Status = Rec.Status::Active);
        if Rec.Version <> '' then
            Builder.SetContentVersion(Rec.Version);
        Rec.Get(Builder.Create());
        exit(false);
    end;

    trigger OnDeleteRecord(): Boolean
    begin
        BusinessSkillImpl.DeleteSkill(Rec.ID);
        exit(false);
    end;

    var
        BusinessSkillImpl: Codeunit "Business Skill Impl.";
        ImportSummaryLbl: Label 'Import complete. Skills created: %1.', Comment = '%1 = created skill count';
}
