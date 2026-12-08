// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace System.AI.BusinessSkills;

using System.Utilities;

/// <summary>
/// Imports and exports manual skills with their complete instruction text.
/// Imported skills are new manual skills: the platform assigns their skill IDs, and the file carries no skill ID or owner.
/// </summary>
codeunit 4167 "Business Skill Port"
{
    Access = Internal;
    InherentEntitlements = X;
    InherentPermissions = X;

    procedure ExportSkills(var Skill: Record "Business Skill")
    var
        TempBlob: Codeunit "Temp Blob";
    begin
        BuildSkillExportBlob(Skill, TempBlob);
        DownloadBlob(TempBlob);
    end;

    procedure BuildExportXml(var Skill: Record "Business Skill"): SecretText
    var
        TempBlob: Codeunit "Temp Blob";
    begin
        BuildSkillExportBlob(Skill, TempBlob);
        exit(ReadBlobText(TempBlob));
    end;

    local procedure BuildSkillExportBlob(var Skill: Record "Business Skill"; var TempBlob: Codeunit "Temp Blob")
    var
        TempSkill: Record "Business Skill" temporary;
    begin
        if Skill.FindSet() then
            repeat
                TempSkill.TransferFields(Skill, true);
                TempSkill.SystemId := Skill.SystemId;
                TempSkill.SystemCreatedAt := Skill.SystemCreatedAt;
                TempSkill.SystemCreatedBy := Skill.SystemCreatedBy;
                TempSkill.SystemModifiedAt := Skill.SystemModifiedAt;
                TempSkill.SystemModifiedBy := Skill.SystemModifiedBy;
                TempSkill.Insert(false, true);
            until Skill.Next() = 0;
        RunExport(TempSkill, TempBlob);
    end;

    local procedure RunExport(var TempSkill: Record "Business Skill" temporary; var TempBlob: Codeunit "Temp Blob")
    var
        ExportPort: XmlPort "Business Skill Export";
        OutStr: OutStream;
    begin
        if TempSkill.FindSet() then
            repeat
                if not BusinessSkillImpl.IsManualSkill(TempSkill) then
                    Error(ManualSkillsOnlyErr, TempSkill."Skill ID");
            until TempSkill.Next() = 0;
        TempBlob.CreateOutStream(OutStr, BusinessSkillImpl.GetEncoding());
        ExportPort.SetBuffer(TempSkill);
        ExportPort.SetDestination(OutStr);
        ExportPort.Export();
    end;

    [CommitBehavior(CommitBehavior::Ignore)]
    procedure ImportSkills(Files: List of [FileUpload]) TotalSkillsCreated: Integer
    var
        InStr: InStream;
        UploadedFile: FileUpload;
    begin
        foreach UploadedFile in Files do begin
            UploadedFile.CreateInStream(InStr, BusinessSkillImpl.GetEncoding());
            TotalSkillsCreated += ImportFile(InStr, UploadedFile.FileName, Files.Count() = 1);
        end;
    end;

    [CommitBehavior(CommitBehavior::Ignore)]
    procedure ImportFile(var InStr: InStream; FileName: Text; PromptForMetadata: Boolean): Integer
    var
        MarkdownImport: Codeunit "Business Skill Markdown Import";
        FileExtension: Text;
    begin
        if FileName.LastIndexOf('.') > 0 then
            FileExtension := LowerCase(CopyStr(FileName, FileName.LastIndexOf('.')));
        case FileExtension of
            '.xml':
                exit(ImportFromStream(InStr));
            '.md':
                if MarkdownImport.Import(InStr, FileName, PromptForMetadata) then
                    exit(1);
            else
                Error(UnsupportedFileTypeErr, FileName);
        end;
        exit(0);
    end;

    procedure ImportFromXml(XmlText: SecretText): Integer
    var
        TempBlob: Codeunit "Temp Blob";
        OutStr: OutStream;
        InStr: InStream;
    begin
        TempBlob.CreateOutStream(OutStr, BusinessSkillImpl.GetEncoding());
        BusinessSkillImpl.WriteText(OutStr, XmlText);
        TempBlob.CreateInStream(InStr, BusinessSkillImpl.GetEncoding());
        exit(ImportFromStream(InStr));
    end;

    [CommitBehavior(CommitBehavior::Ignore)]
    procedure ImportFromStream(var InStr: InStream): Integer
    var
        ImportPort: XmlPort "Business Skill Import";
    begin
        Clear(SkillReferences);
        SkillsCreated := 0;
        ImportPort.SetSource(InStr);
        ImportPort.SetPort(this);
        ImportPort.Import();
        exit(SkillsCreated);
    end;

    internal procedure ImportSkillElement(var SourceSkill: Record "Business Skill"; SkillContent: SecretText; Metadata: JsonObject)
    var
        Builder: Codeunit "Business Skill Builder";
        SkillId: BigInteger;
    begin
        ValidateSkillReference(SourceSkill.ID);
        Builder.Initialize('', SourceSkill.Title, SkillContent).SetManual(true).SetImported().SetDescription(SourceSkill.Description).SetActive(false);
        if SourceSkill.Version <> '' then
            Builder.SetContentVersion(SourceSkill.Version);
        SkillId := Builder.Create();
        RaiseOnAfterImportSkill(SkillId, Metadata);
        SkillReferences.Add(SourceSkill.ID, SkillId);
        SkillsCreated += 1;
    end;

    /// <summary>
    /// Lets subscribers process an imported skill and its metadata before the import commits.
    /// </summary>
    internal procedure RaiseOnAfterImportSkill(SkillId: BigInteger; Metadata: JsonObject)
    var
        ImportedSkill: Record "Business Skill";
        BusinessSkill: Codeunit "Business Skill";
    begin
        ImportedSkill.Get(SkillId);
        BusinessSkill.OnAfterImportSkill(ImportedSkill.ID, ImportedSkill.SystemId, Metadata);
    end;

    internal procedure ValidateSkillReference(Reference: BigInteger)
    begin
        if (Reference <= 0) or SkillReferences.ContainsKey(Reference) then
            Error(InvalidReferenceErr);
    end;

    local procedure DownloadBlob(var TempBlob: Codeunit "Temp Blob")
    var
        InStr: InStream;
        FileName: Text;
    begin
        TempBlob.CreateInStream(InStr, BusinessSkillImpl.GetEncoding());
        FileName := 'BusinessSkills.xml';
        DownloadFromStream(InStr, '', '', '', FileName);
    end;

    local procedure ReadBlobText(var TempBlob: Codeunit "Temp Blob"): SecretText
    var
        InStr: InStream;
    begin
        TempBlob.CreateInStream(InStr, BusinessSkillImpl.GetEncoding());
        exit(BusinessSkillImpl.ReadText(InStr));
    end;

    var
        BusinessSkillImpl: Codeunit "Business Skill Impl.";
        SkillReferences: Dictionary of [BigInteger, BigInteger];
        SkillsCreated: Integer;
        InvalidReferenceErr: Label 'The document contains an invalid or duplicate skill reference.';
        ManualSkillsOnlyErr: Label 'Skill %1 is app-owned. Only manually owned skills can be exported.', Comment = '%1 = skill ID';
        UnsupportedFileTypeErr: Label 'The file %1 is not supported. Select an XML or Markdown file.', Comment = '%1 = file name';
}
