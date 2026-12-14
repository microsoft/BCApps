// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace System.AI.BusinessSkills;

using System.IO;
using System.Utilities;

/// <summary>
/// Imports and exports skills with their complete instruction text, as SKILL.md files, zip files in the plugin layout and XML.
/// Any readable skill can be exported, including app-owned skills. Imported skills are always new manual skills or updates of
/// manual skills: the platform assigns their skill IDs, and an exported app-owned identity is used only to detect duplicates.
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
        SkillAccess: Codeunit "Business Skill Access";
        ExportPort: XmlPort "Business Skill Export";
        OutStr: OutStream;
    begin
        if TempSkill.FindSet() then
            repeat
                SkillAccess.VerifyReadSkill(TempSkill.ID);
            until TempSkill.Next() = 0;
        TempBlob.CreateOutStream(OutStr, BusinessSkillImpl.GetEncoding());
        ExportPort.SetBuffer(TempSkill);
        ExportPort.SetDestination(OutStr);
        ExportPort.Export();
    end;

    /// <summary>
    /// Builds an import plan from the uploaded files, lets the user review it and imports the selected files.
    /// </summary>
    procedure ImportSkills(Files: List of [FileUpload])
    var
        TempImportBuffer: Record "Business Skill Import Buffer" temporary;
        PackageImport: Codeunit "Business Skill Package Import";
        ImportReview: Page "Business Skill Import Review";
        InStr: InStream;
        UploadedFile: FileUpload;
    begin
        foreach UploadedFile in Files do begin
            UploadedFile.CreateInStream(InStr);
            PackageImport.AddFile(UploadedFile.FileName, InStr, TempImportBuffer);
        end;
        PackageImport.FinalizePlan(TempImportBuffer);
        if TempImportBuffer.IsEmpty() then
            Error(NothingToImportErr);
        ImportReview.SetPlan(TempImportBuffer);
        ImportReview.RunModal();
    end;

    /// <summary>
    /// Downloads the selected skills, manual or app-owned, as a zip file in the plugin layout, with standard skill folders or flat
    /// Markdown files. Every skill must be readable by the current user.
    /// </summary>
    procedure ExportSkillsToZip(var Skill: Record "Business Skill")
    var
        TempBlob: Codeunit "Temp Blob";
        InStr: InStream;
        FileName: Text;
        Layout: Integer;
    begin
        Layout := StrMenu(ExportLayoutOptionsLbl, 1, ExportLayoutQst);
        if Layout = 0 then
            exit;
        BuildExportZip(Skill, TempBlob, Layout = 2);
        TempBlob.CreateInStream(InStr);
        FileName := ZipFileNameTok;
        DownloadFromStream(InStr, '', '', '', FileName);
    end;

    /// <summary>
    /// Downloads one readable skill as a SKILL.md file.
    /// </summary>
    procedure ExportSkillToMarkdown(SkillId: BigInteger)
    var
        Skill: Record "Business Skill";
        TempBlob: Codeunit "Temp Blob";
        InStr: InStream;
        Output: OutStream;
        FileName: Text;
    begin
        Skill.Get(SkillId);
        CheckMarkdownExportable(Skill);
        TempBlob.CreateOutStream(Output, BusinessSkillImpl.GetEncoding());
        WriteSkillMarkdown(Skill, BusinessSkillMarkdown.ToSkillName(Skill.Title, SkillFolderFallbackTok), GetGroupCodes(GetExportGroups(Skill)), Output);
        TempBlob.CreateInStream(InStr, BusinessSkillImpl.GetEncoding());
        FileName := SkillFileNameTok;
        DownloadFromStream(InStr, '', '', '', FileName);
    end;

    /// <summary>
    /// Builds a zip file with one folder per skill containing its SKILL.md. Skills without groups are written to the root, and
    /// skills with groups to skills/&lt;skill-name&gt; in each group folder, which also contains a .claude-plugin/plugin.json manifest.
    /// </summary>
    procedure BuildExportZip(var Skill: Record "Business Skill"; var TempBlob: Codeunit "Temp Blob")
    begin
        BuildExportZip(Skill, TempBlob, false);
    end;

    /// <summary>
    /// Builds a zip file in the plugin layout. With flat files, each skill is written as skills/&lt;skill-name&gt;.md, at the root for
    /// skills without groups and in each group folder otherwise; without, as &lt;skill-name&gt;/SKILL.md folders.
    /// </summary>
    procedure BuildExportZip(var Skill: Record "Business Skill"; var TempBlob: Codeunit "Temp Blob"; FlatFiles: Boolean)
    var
        DataCompression: Codeunit "Data Compression";
        SkillGroups: Dictionary of [BigInteger, Text];
        GroupFolders: Dictionary of [Text, Text];
        UsedNames: List of [Text];
        Groups: JsonArray;
        GroupToken: JsonToken;
        GroupsText: Text;
        GroupCode: Text;
        GroupFolder: Text;
        GroupCodes: Text;
        SkillName: Text;
    begin
        if Skill.FindSet() then
            repeat
                CheckMarkdownExportable(Skill);
            until Skill.Next() = 0;
        DataCompression.CreateZipArchive();
        if FlatFiles then
            UsedNames.Add('/' + SkillsFolderTok);
        if Skill.FindSet() then
            repeat
                Groups := GetExportGroups(Skill);
                Groups.WriteTo(GroupsText);
                SkillGroups.Add(Skill.ID, GroupsText);
                foreach GroupToken in Groups do begin
                    GroupCode := GetGroupText(GroupToken.AsObject(), 'code');
                    if not GroupFolders.ContainsKey(GroupCode) then begin
                        GroupFolder := GetUniqueName(UsedNames, '', BusinessSkillMarkdown.ToSkillName(GroupCode, GroupFolderFallbackTok));
                        GroupFolders.Add(GroupCode, GroupFolder);
                        AddManifest(DataCompression, GroupToken.AsObject(), GroupFolder);
                    end;
                end;
            until Skill.Next() = 0;
        if Skill.FindSet() then
            repeat
                Groups.ReadFrom(SkillGroups.Get(Skill.ID));
                GroupCodes := GetGroupCodes(Groups);
                if Groups.Count() = 0 then begin
                    if FlatFiles then begin
                        SkillName := GetUniqueName(UsedNames, SkillsFolderTok, BusinessSkillMarkdown.ToSkillName(Skill.Title, SkillFolderFallbackTok));
                        AddSkillEntry(DataCompression, Skill, SkillName, GroupCodes, SkillsFolderTok + '/' + SkillName + MarkdownExtensionTok);
                    end else begin
                        SkillName := GetUniqueName(UsedNames, '', BusinessSkillMarkdown.ToSkillName(Skill.Title, SkillFolderFallbackTok));
                        AddSkillEntry(DataCompression, Skill, SkillName, GroupCodes, SkillName + '/' + SkillFileNameTok);
                    end;
                end else
                    foreach GroupToken in Groups do begin
                        GroupFolder := GroupFolders.Get(GetGroupText(GroupToken.AsObject(), 'code'));
                        SkillName := GetUniqueName(UsedNames, GroupFolder, BusinessSkillMarkdown.ToSkillName(Skill.Title, SkillFolderFallbackTok));
                        if FlatFiles then
                            AddSkillEntry(DataCompression, Skill, SkillName, GroupCodes, GroupFolder + '/' + SkillsFolderTok + '/' + SkillName + MarkdownExtensionTok)
                        else
                            AddSkillEntry(DataCompression, Skill, SkillName, GroupCodes, GroupFolder + '/' + SkillsFolderTok + '/' + SkillName + '/' + SkillFileNameTok);
                    end;
            until Skill.Next() = 0;
        DataCompression.SaveZipArchive(TempBlob);
        DataCompression.CloseZipArchive();
    end;

    local procedure GetExportGroups(Skill: Record "Business Skill") Groups: JsonArray
    var
        SkillGroup: Record "Business Skill Group";
        BusinessSkillGroupImpl: Codeunit "Business Skill Group Impl.";
        SkillAccess: Codeunit "Business Skill Access";
        GroupCodes: List of [Code[20]];
        GroupCode: Code[20];
        Group: JsonObject;
    begin
        BusinessSkillGroupImpl.GetGroups(Skill.ID, GroupCodes);
        foreach GroupCode in GroupCodes do
            if SkillAccess.CanReadGroup(GroupCode) and SkillGroup.Get(GroupCode) then begin
                Clear(Group);
                Group.Add('code', SkillGroup.Code);
                Group.Add('name', SkillGroup.Name);
                Group.Add('description', SkillGroup.Description);
                Groups.Add(Group);
            end;
    end;

    local procedure AddManifest(var DataCompression: Codeunit "Data Compression"; Group: JsonObject; GroupFolder: Text)
    var
        TempBlob: Codeunit "Temp Blob";
        Manifest: JsonObject;
        Metadata: JsonObject;
        BusinessCentral: JsonObject;
        Token: JsonToken;
        InStr: InStream;
        Output: OutStream;
        ManifestText: Text;
    begin
        if Group.Get('manifest', Token) then
            if Token.IsObject() then
                Manifest := Token.AsObject().Clone().AsObject();
        SetJsonText(Manifest, 'name', GroupFolder);
        if GetGroupText(Group, 'name') <> '' then
            SetJsonText(Manifest, 'displayName', GetGroupText(Group, 'name'));
        if GetGroupText(Group, 'description') <> '' then
            SetJsonText(Manifest, 'description', GetGroupText(Group, 'description'));
        if Manifest.Get('metadata', Token) and Token.IsObject() then
            Metadata := Token.AsObject();
        if Metadata.Get('businesscentral', Token) and Token.IsObject() then
            BusinessCentral := Token.AsObject();
        SetJsonText(BusinessCentral, 'groupCode', GetGroupText(Group, 'code'));
        SetJsonObject(Metadata, 'businesscentral', BusinessCentral);
        SetJsonObject(Manifest, 'metadata', Metadata);
        Manifest.WriteTo(ManifestText);
        TempBlob.CreateOutStream(Output, BusinessSkillImpl.GetEncoding());
        Output.WriteText(ManifestText);
        TempBlob.CreateInStream(InStr, BusinessSkillImpl.GetEncoding());
        DataCompression.AddEntry(InStr, GroupFolder + '/' + ManifestPathTok);
    end;

    local procedure AddSkillEntry(var DataCompression: Codeunit "Data Compression"; var Skill: Record "Business Skill"; SkillName: Text; GroupCodes: Text; EntryPath: Text)
    var
        TempBlob: Codeunit "Temp Blob";
        InStr: InStream;
        Output: OutStream;
    begin
        TempBlob.CreateOutStream(Output, BusinessSkillImpl.GetEncoding());
        WriteSkillMarkdown(Skill, SkillName, GroupCodes, Output);
        TempBlob.CreateInStream(InStr, BusinessSkillImpl.GetEncoding());
        DataCompression.AddEntry(InStr, EntryPath);
    end;

    local procedure WriteSkillMarkdown(var Skill: Record "Business Skill"; SkillName: Text; GroupCodes: Text; var Output: OutStream)
    var
        Description: Text;
        OwningAppId: Guid;
    begin
        Description := Skill.Description;
        if Description.Trim() = '' then
            Description := Skill.Title;
        if not Skill.Manual then
            OwningAppId := Skill."Owning App ID";
        BusinessSkillMarkdown.Write(Output, SkillName, Description, Skill.Version, Skill.Status = Skill.Status::Active, GroupCodes,
            OwningAppId, Skill."Skill ID", BusinessSkillImpl.GetExportMetadata(Skill), BusinessSkillContentHistory.GetLatestContent(Skill));
    end;

    local procedure GetGroupCodes(Groups: JsonArray) GroupCodes: Text
    var
        GroupToken: JsonToken;
    begin
        foreach GroupToken in Groups do begin
            if GroupCodes <> '' then
                GroupCodes += ',';
            GroupCodes += GetGroupText(GroupToken.AsObject(), 'code');
        end;
    end;

    local procedure GetUniqueName(var UsedNames: List of [Text]; Folder: Text; BaseName: Text): Text
    var
        Candidate: Text;
        Suffix: Text;
        Counter: Integer;
    begin
        Candidate := BaseName;
        Counter := 1;
        while UsedNames.Contains(Folder + '/' + Candidate) do begin
            Counter += 1;
            Suffix := '-' + Format(Counter);
            Candidate := CopyStr(BaseName, 1, BusinessSkillMarkdown.MaxNameLength() - StrLen(Suffix)).TrimEnd('-') + Suffix;
        end;
        UsedNames.Add(Folder + '/' + Candidate);
        exit(Candidate);
    end;

    local procedure GetGroupText(Group: JsonObject; GroupKey: Text): Text
    var
        Token: JsonToken;
    begin
        if not Group.Get(GroupKey, Token) then
            exit('');
        if not Token.IsValue() then
            exit('');
        if Token.AsValue().IsNull() then
            exit('');
        exit(Token.AsValue().AsText());
    end;

    local procedure SetJsonText(var Values: JsonObject; ValueKey: Text; Value: Text)
    begin
        if Values.Contains(ValueKey) then
            Values.Replace(ValueKey, Value)
        else
            Values.Add(ValueKey, Value);
    end;

    local procedure SetJsonObject(var Values: JsonObject; ValueKey: Text; Value: JsonObject)
    begin
        if Values.Contains(ValueKey) then
            Values.Replace(ValueKey, Value)
        else
            Values.Add(ValueKey, Value);
    end;

    local procedure CheckMarkdownExportable(Skill: Record "Business Skill")
    var
        SkillAccess: Codeunit "Business Skill Access";
    begin
        SkillAccess.VerifyReadSkill(Skill.ID);
        if StrLen(Skill.Description) > BusinessSkillMarkdown.MaxDescriptionLength() then
            Error(DescriptionTooLongForExportErr, Skill.Title, StrLen(Skill.Description), BusinessSkillMarkdown.MaxDescriptionLength());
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
        RaiseOnAfterImportSkill(SkillId, Metadata, NoGroups);
        SkillReferences.Add(SourceSkill.ID, SkillId);
        SkillsCreated += 1;
    end;

    /// <summary>
    /// Lets subscribers process an imported skill, its metadata and its groups before the import commits.
    /// </summary>
    internal procedure RaiseOnAfterImportSkill(SkillId: BigInteger; Metadata: JsonObject; Groups: JsonArray)
    var
        ImportedSkill: Record "Business Skill";
        BusinessSkill: Codeunit "Business Skill";
    begin
        ImportedSkill.Get(SkillId);
        BusinessSkill.OnAfterImportSkill(ImportedSkill.ID, ImportedSkill.SystemId, Metadata, Groups);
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
        BusinessSkillMarkdown: Codeunit "Business Skill Markdown";
        BusinessSkillContentHistory: Codeunit "Business Skill Content History";
        NoGroups: JsonArray;
        SkillReferences: Dictionary of [BigInteger, BigInteger];
        SkillsCreated: Integer;
        InvalidReferenceErr: Label 'The document contains an invalid or duplicate skill reference.';
        NothingToImportErr: Label 'The uploaded files contain no files to import.';
        DescriptionTooLongForExportErr: Label 'Skill %1 cannot be exported because its description has %2 characters, and a SKILL.md description must not exceed %3 characters. Shorten the description and export again.', Comment = '%1 = skill title, %2 = description length, %3 = maximum length';
        ZipFileNameTok: Label 'BusinessSkills.zip', Locked = true;
        SkillFileNameTok: Label 'SKILL.md', Locked = true;
        SkillsFolderTok: Label 'skills', Locked = true;
        MarkdownExtensionTok: Label '.md', Locked = true;
        ExportLayoutQst: Label 'How do you want to export the skills?';
        ExportLayoutOptionsLbl: Label 'Standard folders (<name>/SKILL.md),Flat files (<name>.md)';
        ManifestPathTok: Label '.claude-plugin/plugin.json', Locked = true;
        SkillFolderFallbackTok: Label 'skill', Locked = true;
        GroupFolderFallbackTok: Label 'group', Locked = true;
}
