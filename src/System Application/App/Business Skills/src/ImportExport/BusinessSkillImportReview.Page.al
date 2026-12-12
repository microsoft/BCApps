// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace System.AI.BusinessSkills;

/// <summary>
/// Shows the files of an import package with the proposed action for each file, and the result of each file after the import.
/// </summary>
page 4165 "Business Skill Import Review"
{
    Caption = 'Import Skills';
    PageType = List;
    ApplicationArea = All;
    SourceTable = "Business Skill Import Buffer";
    SourceTableTemporary = true;
    InsertAllowed = false;
    DeleteAllowed = false;
    Extensible = false;
    InherentEntitlements = X;
    InherentPermissions = X;

    layout
    {
        area(Content)
        {
            repeater(Files)
            {
                field(Path; Rec.Path)
                {
                    Editable = false;
                }
                field("Group Name"; Rec."Group Name")
                {
                    Editable = false;
                }
                field("Skill Name"; Rec."Skill Name")
                {
                    Editable = false;
                }
                field("Skill Description"; Rec."Skill Description")
                {
                    Editable = false;
                    Visible = false;
                }
                field(Action; Rec.Action)
                {
                    Editable = not Imported;
                }
                field("Combine Groups"; Rec."Combine Groups")
                {
                    Editable = false;
                }
                field(Reason; Rec.Reason)
                {
                    Editable = false;
                }
                field(Result; Rec.Result)
                {
                    Editable = false;
                    Visible = Imported;
                }
                field("Result Message"; Rec."Result Message")
                {
                    Editable = false;
                    Visible = Imported;
                }
            }
        }
    }

    actions
    {
        area(Processing)
        {
            action(ImportFiles)
            {
                Caption = 'Import';
                ToolTip = 'Import the files with the Import or Update Existing action. Each file is imported separately, so a file that fails does not stop the import of the other files.';
                Image = Import;
                Enabled = not Imported;

                trigger OnAction()
                var
                    PackageImport: Codeunit "Business Skill Package Import";
                    SkillsImported: Integer;
                begin
                    SkillsImported := PackageImport.ImportPlan(Rec);
                    Imported := true;
                    if Rec.FindFirst() then;
                    CurrPage.Update(false);
                    Message(ImportSummaryLbl, SkillsImported);
                end;
            }
            action(CombineGroups)
            {
                Caption = 'One Skill in All Groups';
                ToolTip = 'Import the skill files with the same name in several groups as one skill that belongs to all these groups.';
                Image = Group;
                Enabled = not Imported;

                trigger OnAction()
                var
                    PackageImport: Codeunit "Business Skill Package Import";
                begin
                    PackageImport.SetCombineGroups(Rec, true);
                    CurrPage.Update(false);
                end;
            }
            action(SeparateGroups)
            {
                Caption = 'Separate Skill per Group';
                ToolTip = 'Import the skill files with the same name in several groups as separate skills.';
                Image = Split;
                Enabled = not Imported;

                trigger OnAction()
                var
                    PackageImport: Codeunit "Business Skill Package Import";
                begin
                    PackageImport.SetCombineGroups(Rec, false);
                    CurrPage.Update(false);
                end;
            }
        }
        area(Promoted)
        {
            actionref(ImportFiles_Promoted; ImportFiles)
            {
            }
            actionref(CombineGroups_Promoted; CombineGroups)
            {
            }
        }
    }

    /// <summary>
    /// Sets the import plan to review.
    /// </summary>
    internal procedure SetPlan(var TempImportBuffer: Record "Business Skill Import Buffer" temporary)
    begin
        Rec.Copy(TempImportBuffer, true);
        Rec.Reset();
    end;

    var
        Imported: Boolean;
        ImportSummaryLbl: Label 'Import complete. Skills imported: %1. Check the result of each file.', Comment = '%1 = number of imported skills';
}
