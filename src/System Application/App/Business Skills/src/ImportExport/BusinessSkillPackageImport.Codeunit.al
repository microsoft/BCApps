// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace System.AI.BusinessSkills;

using System.IO;
using System.Utilities;

/// <summary>
/// Plans and runs the import of uploaded SKILL.md, XML and zip files.
/// A zip file uses the plugin layout: each top-level folder is a group with an optional .claude-plugin/plugin.json manifest and
/// its skills in skills/&lt;skill&gt;/SKILL.md, and skill folders at the root of the zip file have no group.
/// Each file is imported in its own transaction, so a file that fails is reported and the other files are still imported.
/// </summary>
codeunit 4164 "Business Skill Package Import"
{
    Access = Internal;
    InherentEntitlements = X;
    InherentPermissions = X;

    /// <summary>
    /// Adds an uploaded file to the import plan. A zip file adds a row for each file it contains.
    /// </summary>
    procedure AddFile(FileName: Text; var Input: InStream; var TempBuffer: Record "Business Skill Import Buffer" temporary)
    var
        NoManifests: Dictionary of [Text, Text];
    begin
        case GetExtension(FileName) of
            '.zip':
                AddZip(Input, TempBuffer);
            '.md':
                begin
                    AddMarkdown(TempBuffer, FileName, Input, true, '');
                    ApplyMetadataGroups(TempBuffer, NoManifests, NoManifests, NoManifests, false);
                end;
            '.xml':
                AddXml(TempBuffer, FileName, Input);
            else
                AddNotSupported(TempBuffer, FileName);
        end;
    end;

    /// <summary>
    /// Completes the plan after all files are added by reporting skill names that occur in several groups.
    /// </summary>
    procedure FinalizePlan(var TempBuffer: Record "Business Skill Import Buffer" temporary)
    var
        TempOther: Record "Business Skill Import Buffer" temporary;
        OtherGroups: Text;
    begin
        TempOther.Copy(TempBuffer, true);
        TempBuffer.Reset();
        TempBuffer.SetRange("Is Skill File", true);
        TempBuffer.SetRange("Is Xml File", false);
        TempBuffer.SetRange("Is Valid", true);
        if TempBuffer.FindSet() then
            repeat
                TempOther.Reset();
                TempOther.CopyFilters(TempBuffer);
                TempOther.SetRange("Skill Name", TempBuffer."Skill Name");
                TempBuffer."Name Count" := TempOther.Count();
                if TempBuffer."Name Count" > 1 then begin
                    OtherGroups := '';
                    TempOther.SetFilter("Entry No.", '<>%1', TempBuffer."Entry No.");
                    TempOther.FindSet();
                    repeat
                        OtherGroups := AppendText(OtherGroups, GetGroupCaption(TempOther), ', ');
                    until TempOther.Next() = 0;
                    TempBuffer.Reason := CopyStr(AppendText(TempBuffer.Reason, StrSubstNo(SameNameLbl, OtherGroups), ' '), 1, MaxStrLen(TempBuffer.Reason));
                end;
                TempBuffer.Modify();
            until TempBuffer.Next() = 0;
        TempBuffer.Reset();
    end;

    /// <summary>
    /// Marks the rows with the same skill name as the current row to be imported as one skill in all their groups.
    /// </summary>
    procedure SetCombineGroups(var TempBuffer: Record "Business Skill Import Buffer" temporary; Combine: Boolean)
    var
        TempOther: Record "Business Skill Import Buffer" temporary;
    begin
        if TempBuffer."Name Count" < 2 then
            Error(NoOtherGroupsErr);
        TempOther.Copy(TempBuffer, true);
        TempOther.Reset();
        TempOther.SetRange("Is Skill File", true);
        TempOther.SetRange("Is Xml File", false);
        TempOther.SetRange("Is Valid", true);
        TempOther.SetRange("Skill Name", TempBuffer."Skill Name");
        TempOther.ModifyAll("Combine Groups", Combine);
        TempBuffer.Get(TempBuffer."Entry No.");
    end;

    /// <summary>
    /// Imports each file with the Import or Update Existing action in its own transaction and records the result of every row.
    /// </summary>
    procedure ImportPlan(var TempBuffer: Record "Business Skill Import Buffer" temporary) SkillsImported: Integer
    var
        TempOther: Record "Business Skill Import Buffer" temporary;
        Runner: Codeunit "Business Skill Import Runner";
        Groups: JsonArray;
    begin
        Commit();
        TempOther.Copy(TempBuffer, true);
        TempBuffer.Reset();
        if TempBuffer.FindSet() then
            repeat
                if TempBuffer.Result = TempBuffer.Result::" " then begin
                    case TempBuffer.Action of
                        TempBuffer.Action::"Not Supported":
                            SetResult(TempBuffer, TempBuffer.Result::"Not Imported", TempBuffer.Reason);
                        TempBuffer.Action::Skip:
                            SetResult(TempBuffer, TempBuffer.Result::Skipped, TempBuffer.Reason);
                        else
                            if not TempBuffer."Is Valid" then
                                SetResult(TempBuffer, TempBuffer.Result::Failed, TempBuffer.Reason)
                            else begin
                                Groups := GetImportGroups(TempBuffer, TempOther);
                                Clear(Runner);
                                Runner.SetGroups(Groups);
                                ClearLastError();
                                if Runner.Run(TempBuffer) then begin
                                    Commit();
                                    SkillsImported += Runner.GetSkillsImported();
                                    TempBuffer."Imported Skill ID" := Runner.GetSkillId();
                                    SetSuccess(TempBuffer, Runner.GetSkillsImported());
                                    MarkCombinedRows(TempBuffer, TempOther);
                                end else
                                    SetResult(TempBuffer, TempBuffer.Result::Failed, GetLastErrorText());
                            end;
                    end;
                    TempBuffer.Modify();
                end;
            until TempBuffer.Next() = 0;
    end;

    /// <summary>
    /// Returns the groups of a row as the array passed to OnAfterImportSkill. Combined rows return the groups of all combined rows.
    /// </summary>
    procedure GetImportGroups(var TempBuffer: Record "Business Skill Import Buffer" temporary; var TempOther: Record "Business Skill Import Buffer" temporary) Groups: JsonArray
    var
        GroupCodes: List of [Text];
    begin
        AddGroup(TempBuffer, Groups, GroupCodes);
        if not TempBuffer."Combine Groups" then
            exit;
        TempOther.Reset();
        TempOther.SetRange("Skill Name", TempBuffer."Skill Name");
        TempOther.SetRange("Combine Groups", true);
        TempOther.SetFilter(Action, '<>%1', TempOther.Action::Skip);
        TempOther.SetFilter("Entry No.", '<>%1', TempBuffer."Entry No.");
        if TempOther.FindSet() then
            repeat
                AddGroup(TempOther, Groups, GroupCodes);
            until TempOther.Next() = 0;
    end;

    local procedure AddGroup(var TempRow: Record "Business Skill Import Buffer" temporary; var Groups: JsonArray; var GroupCodes: List of [Text])
    var
        Group: JsonObject;
        Manifest: JsonObject;
        MetadataGroups: JsonArray;
        GroupToken: JsonToken;
        ManifestText: Text;
        Input: InStream;
    begin
        if TempRow."Groups From Metadata" then begin
            TempRow.CalcFields("Metadata Groups");
            if not TempRow."Metadata Groups".HasValue() then
                exit;
            TempRow."Metadata Groups".CreateInStream(Input, TextEncoding::UTF8);
            MetadataGroups.ReadFrom(ReadAllText(Input));
            foreach GroupToken in MetadataGroups do
                if not GroupCodes.Contains(UpperCase(GetPathText(GroupToken.AsObject(), 'code'))) then begin
                    GroupCodes.Add(UpperCase(GetPathText(GroupToken.AsObject(), 'code')));
                    Groups.Add(GroupToken.AsObject().Clone());
                end;
            exit;
        end;
        if (TempRow."Group Code" = '') or GroupCodes.Contains(UpperCase(TempRow."Group Code")) then
            exit;
        GroupCodes.Add(UpperCase(TempRow."Group Code"));
        TempRow.CalcFields("Group Manifest");
        if TempRow."Group Manifest".HasValue() then begin
            TempRow."Group Manifest".CreateInStream(Input, TextEncoding::UTF8);
            ManifestText := ReadAllText(Input);
            if not Manifest.ReadFrom(ManifestText) then
                Clear(Manifest);
        end;
        Group.Add('code', TempRow."Group Code");
        Group.Add('name', TempRow."Group Name");
        Group.Add('description', TempRow."Group Description");
        Group.Add('manifest', Manifest);
        TempRow.CalcFields("Group Logo");
        if TempRow."Group Logo".HasValue() then begin
            TempRow."Group Logo".CreateInStream(Input, TextEncoding::UTF8);
            Group.Add('logo', ReadAllText(Input).Trim());
        end;
        Groups.Add(Group);
    end;

    local procedure MarkCombinedRows(var TempBuffer: Record "Business Skill Import Buffer" temporary; var TempOther: Record "Business Skill Import Buffer" temporary)
    begin
        if not TempBuffer."Combine Groups" then
            exit;
        TempOther.Reset();
        TempOther.SetRange("Skill Name", TempBuffer."Skill Name");
        TempOther.SetRange("Combine Groups", true);
        TempOther.SetFilter(Action, '<>%1', TempOther.Action::Skip);
        TempOther.SetFilter("Entry No.", '<>%1', TempBuffer."Entry No.");
        if TempOther.FindSet() then
            repeat
                TempOther.Result := TempBuffer.Result;
                TempOther."Imported Skill ID" := TempBuffer."Imported Skill ID";
                TempOther."Result Message" := CopyStr(StrSubstNo(CombinedLbl, TempBuffer.Path), 1, MaxStrLen(TempOther."Result Message"));
                TempOther.Modify();
            until TempOther.Next() = 0;
    end;

    local procedure SetSuccess(var TempBuffer: Record "Business Skill Import Buffer" temporary; SkillsImported: Integer)
    begin
        if TempBuffer.Warnings <> '' then
            SetResult(TempBuffer, TempBuffer.Result::Warning, TempBuffer.Warnings)
        else
            if TempBuffer."Is Xml File" then
                SetResult(TempBuffer, TempBuffer.Result::Imported, StrSubstNo(XmlImportedLbl, SkillsImported))
            else
                if TempBuffer.Action = TempBuffer.Action::"Update Existing" then
                    SetResult(TempBuffer, TempBuffer.Result::Imported, SkillUpdatedLbl)
                else
                    SetResult(TempBuffer, TempBuffer.Result::Imported, SkillCreatedLbl);
    end;

    local procedure SetResult(var TempBuffer: Record "Business Skill Import Buffer" temporary; Result: Enum "Business Skill Import Result"; Message: Text)
    begin
        TempBuffer.Result := Result;
        TempBuffer."Result Message" := CopyStr(Message, 1, MaxStrLen(TempBuffer."Result Message"));
    end;

    local procedure AddZip(var Input: InStream; var TempBuffer: Record "Business Skill Import Buffer" temporary)
    var
        DataCompression: Codeunit "Data Compression";
        Entries: List of [Text];
        RootSkillFolders: List of [Text];
        Manifests: Dictionary of [Text, Text];
        ManifestFolders: Dictionary of [Text, Text];
        Logos: Dictionary of [Text, Text];
        LogoPaths: List of [Text];
        SkillFolders: List of [Text];
        Entry: Text;
        EntryPath: Text;
        Segments: List of [Text];
        Folder: Text;
    begin
        DataCompression.OpenZipArchive(Input, false);
        DataCompression.GetEntryList(Entries);
        foreach Entry in Entries do begin
            EntryPath := NormalizePath(Entry);
            Segments := EntryPath.Split('/');
            if not IsIgnored(EntryPath, Segments) then begin
                if Segments.Count() = 2 then
                    if IsSkillFileName(Segments.Get(2)) and not RootSkillFolders.Contains(Segments.Get(1)) then
                        RootSkillFolders.Add(Segments.Get(1));
                if (Segments.Count() > 1) and IsSkillFileName(Segments.Get(Segments.Count())) then
                    if not SkillFolders.Contains(LowerCase(GetDirectory(EntryPath))) then
                        SkillFolders.Add(LowerCase(GetDirectory(EntryPath)));
                if IsManifestPath(Segments) then
                    if not Manifests.ContainsKey(Segments.Get(1)) then
                        Manifests.Add(Segments.Get(1), ExtractText(DataCompression, Entry));
            end;
        end;
        foreach Folder in Manifests.Keys() do
            if not ManifestFolders.ContainsKey(UpperCase(GetManifestGroupCode(Manifests.Get(Folder), Folder))) then
                ManifestFolders.Add(UpperCase(GetManifestGroupCode(Manifests.Get(Folder), Folder)), Folder);
        ReadGroupLogos(DataCompression, Entries, Manifests, Logos, LogoPaths);

        foreach Entry in Entries do begin
            EntryPath := NormalizePath(Entry);
            Segments := EntryPath.Split('/');
            if (GetExtension(EntryPath) = '.md') and not IsIgnored(EntryPath, Segments) and not IsManifestPath(Segments) and not LogoPaths.Contains(LowerCase(EntryPath)) then begin
                AddZipMarkdown(DataCompression, Entry, EntryPath, Segments, GetTopFolder(Segments, RootSkillFolders, Manifests), SkillFolders, TempBuffer);
                ReadSkillLogo(DataCompression, Entries, EntryPath, TempBuffer, LogoPaths);
                AddZipGroups(TempBuffer, Segments, RootSkillFolders, Manifests, ManifestFolders, Logos);
            end;
        end;
        foreach Entry in Entries do begin
            EntryPath := NormalizePath(Entry);
            Segments := EntryPath.Split('/');
            if (GetExtension(EntryPath) <> '.md') and not IsIgnored(EntryPath, Segments) and not IsManifestPath(Segments) and not LogoPaths.Contains(LowerCase(EntryPath)) then begin
                AddNotSupported(TempBuffer, EntryPath);
                AddZipGroups(TempBuffer, Segments, RootSkillFolders, Manifests, ManifestFolders, Logos);
            end;
        end;
        DataCompression.CloseZipArchive();
    end;

    local procedure GetTopFolder(Segments: List of [Text]; RootSkillFolders: List of [Text]; Manifests: Dictionary of [Text, Text]): Text
    begin
        if (Segments.Count() > 1) and not RootSkillFolders.Contains(Segments.Get(1)) then
            if not IsRootSkillsFolder(Segments.Get(1), Manifests) then
                exit(Segments.Get(1));
        exit('');
    end;

    local procedure AddZipGroups(var TempBuffer: Record "Business Skill Import Buffer" temporary; Segments: List of [Text]; RootSkillFolders: List of [Text]; Manifests: Dictionary of [Text, Text]; ManifestFolders: Dictionary of [Text, Text]; Logos: Dictionary of [Text, Text])
    var
        TopFolder: Text;
    begin
        TopFolder := GetTopFolder(Segments, RootSkillFolders, Manifests);
        if TopFolder <> '' then
            SetGroup(TempBuffer, TopFolder, Manifests, Logos);
        ApplyMetadataGroups(TempBuffer, Manifests, ManifestFolders, Logos, true);
    end;

    /// <summary>
    /// Reads the logo of a skill file from the zip file. The front matter names the logo file in businesscentral.logo, relative to the
    /// folder of the skill file. The logo is kept as base64 text on the row, and its entry is not imported as a file.
    /// </summary>
    local procedure ReadSkillLogo(var DataCompression: Codeunit "Data Compression"; Entries: List of [Text]; EntryPath: Text; var TempBuffer: Record "Business Skill Import Buffer" temporary; var LogoPaths: List of [Text])
    var
        LogoImpl: Codeunit "Business Skill Logo Impl.";
        TempBlob: Codeunit "Temp Blob";
        Output: OutStream;
        Entry: Text;
        LogoPath: Text;
    begin
        LogoPath := NormalizePath(TempBuffer."Skill Logo Path");
        if (LogoPath = '') or LogoPath.Contains('..') then
            exit;
        if GetDirectory(EntryPath) <> '' then
            LogoPath := GetDirectory(EntryPath) + '/' + LogoPath;
        foreach Entry in Entries do
            if LowerCase(NormalizePath(Entry)) = LowerCase(LogoPath) then begin
                DataCompression.ExtractEntry(Entry, TempBlob);
                TempBuffer."Skill Logo".CreateOutStream(Output, TextEncoding::UTF8);
                Output.WriteText(LogoImpl.ToBase64(TempBlob));
                TempBuffer.Modify();
                if not LogoPaths.Contains(LowerCase(LogoPath)) then
                    LogoPaths.Add(LowerCase(LogoPath));
                exit;
            end;
    end;

    /// <summary>
    /// Reads the group logos of a zip file. A group folder has a logo when its plugin.json names a file in the folder with
    /// metadata.businesscentral.logo. The logos are returned as base64 text by folder, and their entries are not imported as files.
    /// </summary>
    local procedure ReadGroupLogos(var DataCompression: Codeunit "Data Compression"; Entries: List of [Text]; Manifests: Dictionary of [Text, Text]; var Logos: Dictionary of [Text, Text]; var LogoPaths: List of [Text])
    var
        LogoImpl: Codeunit "Business Skill Logo Impl.";
        TempBlob: Codeunit "Temp Blob";
        Manifest: JsonObject;
        Entry: Text;
        Folder: Text;
        LogoPath: Text;
    begin
        foreach Folder in Manifests.Keys() do
            if Manifest.ReadFrom(Manifests.Get(Folder)) then begin
                LogoPath := NormalizePath(GetPathText(Manifest, 'metadata.businesscentral.logo'));
                if (LogoPath <> '') and not LogoPath.Contains('..') then
                    foreach Entry in Entries do
                        if LowerCase(NormalizePath(Entry)) = LowerCase(Folder + '/' + LogoPath) then begin
                            Clear(TempBlob);
                            DataCompression.ExtractEntry(Entry, TempBlob);
                            Logos.Set(Folder, LogoImpl.ToBase64(TempBlob));
                            LogoPaths.Add(LowerCase(NormalizePath(Entry)));
                        end;
            end;
    end;

    /// <summary>
    /// Proposes every Markdown file with skill front matter for import, wherever it is in the zip file. Files without skill front matter
    /// and files inside the folder of a SKILL.md file (its resources) are proposed to be skipped.
    /// </summary>
    local procedure AddZipMarkdown(var DataCompression: Codeunit "Data Compression"; Entry: Text; EntryPath: Text; Segments: List of [Text]; TopFolder: Text; SkillFolders: List of [Text]; var TempBuffer: Record "Business Skill Import Buffer" temporary)
    var
        TempBlob: Codeunit "Temp Blob";
        BusinessSkillMarkdown: Codeunit "Business Skill Markdown";
        Input: InStream;
        FileName: Text;
        IsSkillFile: Boolean;
        ProposeImport: Boolean;
        ProposalReason: Text;
    begin
        DataCompression.ExtractEntry(Entry, TempBlob);
        FileName := Segments.Get(Segments.Count());
        IsSkillFile := IsSkillFileName(FileName);
        case true of
            IsSkillFile:
                ProposeImport := true;
            IsInSkillFolder(GetDirectory(EntryPath), SkillFolders):
                ProposalReason := SkillResourceLbl;
            else begin
                TempBlob.CreateInStream(Input, TextEncoding::UTF8);
                ProposeImport := BusinessSkillMarkdown.HasSkillFrontMatter(Input);
                if not ProposeImport then
                    ProposalReason := NoSkillFrontMatterLbl;
            end;
        end;
        TempBlob.CreateInStream(Input, TextEncoding::UTF8);
        AddMarkdown(TempBuffer, EntryPath, Input, ProposeImport, ProposalReason);
        if ProposeImport and TempBuffer."Is Valid" then
            AddLayoutWarnings(TempBuffer, Segments, TopFolder, IsSkillFile);
    end;

    local procedure AddLayoutWarnings(var TempBuffer: Record "Business Skill Import Buffer" temporary; Segments: List of [Text]; TopFolder: Text; IsSkillFile: Boolean)
    var
        FileName: Text;
        FirstIndex: Integer;
        InSkillsFolder: Boolean;
    begin
        FileName := Segments.Get(Segments.Count());
        FirstIndex := 1;
        if TopFolder <> '' then
            FirstIndex := 2;
        if Segments.Count() > FirstIndex then
            if LowerCase(Segments.Get(FirstIndex)) = SkillsFolderTok then begin
                FirstIndex += 1;
                InSkillsFolder := true;
            end;
        if not (IsSkillFile and (Segments.Count() - FirstIndex = 1) and ((TopFolder = '') or InSkillsFolder)) then
            AddWarning(TempBuffer, StrSubstNo(NonStandardLayoutLbl, TempBuffer."Skill Name"));
        if IsSkillFile then begin
            if FileName <> SkillFileNameTok then
                AddWarning(TempBuffer, StrSubstNo(NonStandardFileNameLbl, FileName));
            if Segments.Count() > 1 then
                if Segments.Get(Segments.Count() - 1) <> TempBuffer."Skill Name" then
                    AddWarning(TempBuffer, StrSubstNo(NameMismatchLbl, TempBuffer."Skill Name", Segments.Get(Segments.Count() - 1)));
        end else
            if CopyStr(FileName, 1, StrLen(FileName) - StrLen(GetExtension(FileName))) <> TempBuffer."Skill Name" then
                AddWarning(TempBuffer, StrSubstNo(FileNameMismatchLbl, TempBuffer."Skill Name", FileName));
        TempBuffer.Modify();
    end;

    local procedure IsInSkillFolder(Directory: Text; SkillFolders: List of [Text]): Boolean
    var
        SkillFolder: Text;
    begin
        Directory := LowerCase(Directory);
        foreach SkillFolder in SkillFolders do
            if (Directory = SkillFolder) or Directory.StartsWith(SkillFolder + '/') then
                exit(true);
        exit(false);
    end;

    /// <summary>
    /// A top-level skills folder without a plugin.json holds skills of no group, as in a plugin at the root of the zip file.
    /// </summary>
    local procedure IsRootSkillsFolder(Folder: Text; Manifests: Dictionary of [Text, Text]): Boolean
    begin
        exit((LowerCase(Folder) = SkillsFolderTok) and not Manifests.ContainsKey(Folder));
    end;

    local procedure GetDirectory(EntryPath: Text): Text
    begin
        if EntryPath.LastIndexOf('/') = 0 then
            exit('');
        exit(CopyStr(EntryPath, 1, EntryPath.LastIndexOf('/') - 1));
    end;

    local procedure AddMarkdown(var TempBuffer: Record "Business Skill Import Buffer" temporary; Path: Text; var Input: InStream; ProposeImport: Boolean; ProposalReason: Text)
    var
        ExistingSkill: Record "Business Skill";
        BusinessSkillMarkdown: Codeunit "Business Skill Markdown";
        FrontMatter: JsonObject;
        Content: InStream;
        Name: Text;
        Description: Text;
        Version: Text;
        AppSkillTitle: Text;
        Body: SecretText;
    begin
        InsertRow(TempBuffer, Path, Input);
        TempBuffer."Is Skill File" := true;
        TempBuffer.Action := TempBuffer.Action::Skip;
        if ProposeImport then
            TempBuffer.Action := TempBuffer.Action::Import;
        TempBuffer.CalcFields(Content);
        TempBuffer.Content.CreateInStream(Content, TextEncoding::UTF8);
        ClearLastError();
        TempBuffer."Is Valid" := BusinessSkillMarkdown.TryParse(Content, Name, Description, Version, FrontMatter, Body);
        if not TempBuffer."Is Valid" then begin
            if ProposeImport then
                TempBuffer.Reason := CopyStr(GetLastErrorText(), 1, MaxStrLen(TempBuffer.Reason))
            else
                TempBuffer.Reason := CopyStr(ProposalReason, 1, MaxStrLen(TempBuffer.Reason));
            TempBuffer.Modify();
            exit;
        end;
        TempBuffer."Skill Name" := CopyStr(Name, 1, MaxStrLen(TempBuffer."Skill Name"));
        TempBuffer."Skill Description" := CopyStr(Description, 1, MaxStrLen(TempBuffer."Skill Description"));
        TempBuffer."Skill Logo Path" := CopyStr(BusinessSkillMarkdown.GetLogoPath(FrontMatter), 1, MaxStrLen(TempBuffer."Skill Logo Path"));
        SetMetadataGroupCodes(TempBuffer, FrontMatter);
        if not ProposeImport then
            TempBuffer.Reason := CopyStr(ProposalReason, 1, MaxStrLen(TempBuffer.Reason));

        ExistingSkill.SetRange(Title, TempBuffer."Skill Name");
        ExistingSkill.SetRange(Manual, true);
        if ExistingSkill.FindFirst() then
            TempBuffer."Existing Skill ID" := ExistingSkill.ID;
        ExistingSkill.SetRange(Manual);
        if ProposeImport then
            if IsExportedAppSkill(FrontMatter, AppSkillTitle) or ((TempBuffer."Existing Skill ID" = 0) and not ExistingSkill.IsEmpty()) then begin
                if AppSkillTitle = '' then
                    AppSkillTitle := TempBuffer."Skill Name";
                TempBuffer.Action := TempBuffer.Action::Skip;
                TempBuffer.Reason := CopyStr(AppendText(StrSubstNo(AppOwnedDuplicateLbl, AppSkillTitle), TempBuffer.Reason, ' '), 1, MaxStrLen(TempBuffer.Reason));
            end else
                if not ExistingSkill.IsEmpty() then begin
                    TempBuffer.Action := TempBuffer.Action::Skip;
                    TempBuffer.Reason := CopyStr(AppendText(StrSubstNo(DuplicateLbl, TempBuffer."Skill Name"), TempBuffer.Reason, ' '), 1, MaxStrLen(TempBuffer.Reason));
                end;
        TempBuffer.Modify();
    end;

    /// <summary>
    /// Returns whether the file was exported from an app-owned skill that still exists, and the title of that skill. Such a file can
    /// only be imported as a separate manual skill, because app-owned skills are maintained by their app.
    /// </summary>
    local procedure IsExportedAppSkill(FrontMatter: JsonObject; var AppSkillTitle: Text): Boolean
    var
        AppSkill: Record "Business Skill";
        BusinessSkillMarkdown: Codeunit "Business Skill Markdown";
        OwningAppId: Guid;
        SkillCode: Text;
    begin
        Clear(AppSkillTitle);
        if not BusinessSkillMarkdown.GetAppSkillIdentity(FrontMatter, OwningAppId, SkillCode) then
            exit(false);
        if StrLen(SkillCode) > MaxStrLen(AppSkill."Skill ID") then
            exit(false);
        AppSkill.SetRange(Manual, false);
        AppSkill.SetRange("Owning App ID", OwningAppId);
        AppSkill.SetRange("Skill ID", SkillCode);
        if not AppSkill.FindFirst() then
            exit(false);
        AppSkillTitle := AppSkill.Title;
        exit(true);
    end;

    local procedure AddXml(var TempBuffer: Record "Business Skill Import Buffer" temporary; Path: Text; var Input: InStream)
    begin
        InsertRow(TempBuffer, Path, Input);
        TempBuffer."Is Skill File" := true;
        TempBuffer."Is Xml File" := true;
        TempBuffer."Is Valid" := true;
        TempBuffer.Action := TempBuffer.Action::Import;
        TempBuffer.Modify();
    end;

    local procedure AddNotSupported(var TempBuffer: Record "Business Skill Import Buffer" temporary; Path: Text)
    begin
        InsertRow(TempBuffer, Path);
        TempBuffer.Action := TempBuffer.Action::"Not Supported";
        TempBuffer.Reason := NotSupportedLbl;
        TempBuffer.Modify();
    end;

    local procedure InsertRow(var TempBuffer: Record "Business Skill Import Buffer" temporary; Path: Text; var Input: InStream)
    var
        Output: OutStream;
    begin
        InsertRow(TempBuffer, Path);
        TempBuffer.Content.CreateOutStream(Output, TextEncoding::UTF8);
        CopyStream(Output, Input);
        TempBuffer.Modify();
    end;

    local procedure InsertRow(var TempBuffer: Record "Business Skill Import Buffer" temporary; Path: Text)
    var
        EntryNo: Integer;
    begin
        TempBuffer.Reset();
        if TempBuffer.FindLast() then
            EntryNo := TempBuffer."Entry No.";
        TempBuffer.Init();
        TempBuffer."Entry No." := EntryNo + 1;
        TempBuffer.Path := CopyStr(Path, 1, MaxStrLen(TempBuffer.Path));
        TempBuffer.Insert();
    end;

    local procedure SetMetadataGroupCodes(var TempBuffer: Record "Business Skill Import Buffer" temporary; FrontMatter: JsonObject)
    var
        BusinessSkillMarkdown: Codeunit "Business Skill Markdown";
        GroupCodes: List of [Text];
        NormalizedCodes: List of [Text];
        GroupCode: Text;
        JoinedCodes: Text;
    begin
        if not BusinessSkillMarkdown.GetGroupCodes(FrontMatter, GroupCodes) then
            exit;
        TempBuffer."Groups From Metadata" := true;
        foreach GroupCode in GroupCodes do begin
            GroupCode := CopyStr(GroupCode, 1, MaxStrLen(TempBuffer."Group Code"));
            if not NormalizedCodes.Contains(UpperCase(GroupCode)) then begin
                NormalizedCodes.Add(UpperCase(GroupCode));
                JoinedCodes := AppendText(JoinedCodes, GroupCode, ',');
            end;
        end;
        TempBuffer."Metadata Group Codes" := CopyStr(JoinedCodes, 1, MaxStrLen(TempBuffer."Metadata Group Codes"));
    end;

    /// <summary>
    /// Replaces the folder group of a row with the groups from its skill metadata. A group whose code matches the plugin.json of a folder
    /// in the same package takes its name, description and manifest from that plugin.json.
    /// </summary>
    local procedure ApplyMetadataGroups(var TempBuffer: Record "Business Skill Import Buffer" temporary; Manifests: Dictionary of [Text, Text]; ManifestFolders: Dictionary of [Text, Text]; Logos: Dictionary of [Text, Text]; CompareWithFolder: Boolean)
    var
        Groups: JsonArray;
        Group: JsonObject;
        Manifest: JsonObject;
        Output: OutStream;
        GroupCodes: List of [Text];
        GroupCode: Text;
        GroupName: Text;
        GroupDescription: Text;
        GroupNames: Text;
        GroupsText: Text;
        GroupLogo: Text;
        Folder: Text;
        FolderCode: Text;
        FolderCaption: Text;
        FolderDiffers: Boolean;
    begin
        if not TempBuffer."Groups From Metadata" then
            exit;
        FolderCode := TempBuffer."Group Code";
        FolderCaption := GetGroupCaption(TempBuffer);
        foreach GroupCode in TempBuffer."Metadata Group Codes".Split(',') do
            if GroupCode <> '' then begin
                Clear(Group);
                Clear(Manifest);
                GroupName := GroupCode;
                GroupDescription := '';
                GroupLogo := '';
                if ManifestFolders.Get(UpperCase(GroupCode), Folder) then begin
                    if Manifest.ReadFrom(Manifests.Get(Folder)) then begin
                        GroupName := FirstNonBlank(GetPathText(Manifest, 'displayName'), GetPathText(Manifest, 'name'), Folder);
                        GroupDescription := GetPathText(Manifest, 'description');
                    end else
                        Clear(Manifest);
                    if not Logos.Get(Folder, GroupLogo) then
                        GroupLogo := '';
                end;
                Group.Add('code', GroupCode);
                Group.Add('name', GroupName);
                Group.Add('description', GroupDescription);
                Group.Add('manifest', Manifest);
                if GroupLogo <> '' then
                    Group.Add('logo', GroupLogo);
                Groups.Add(Group);
                GroupCodes.Add(UpperCase(GroupCode));
                GroupNames := AppendText(GroupNames, GroupName, ', ');
            end;
        Groups.WriteTo(GroupsText);
        TempBuffer."Metadata Groups".CreateOutStream(Output, TextEncoding::UTF8);
        Output.WriteText(GroupsText);
        Clear(TempBuffer."Group Manifest");
        Clear(TempBuffer."Group Logo");
        TempBuffer."Group Code" := CopyStr(TempBuffer."Metadata Group Codes", 1, MaxStrLen(TempBuffer."Group Code"));
        TempBuffer."Group Name" := CopyStr(GroupNames, 1, MaxStrLen(TempBuffer."Group Name"));
        TempBuffer."Group Description" := '';
        TempBuffer.Reason := CopyStr(AppendText(TempBuffer.Reason, MetadataGroupsLbl, ' '), 1, MaxStrLen(TempBuffer.Reason));
        if CompareWithFolder then begin
            if FolderCode = '' then
                FolderDiffers := GroupCodes.Count() > 0
            else
                FolderDiffers := (GroupCodes.Count() <> 1) or not GroupCodes.Contains(UpperCase(FolderCode));
            if FolderDiffers then
                AddWarning(TempBuffer, StrSubstNo(MetadataFolderMismatchLbl, GetGroupCaption(TempBuffer), FolderCaption));
        end;
        TempBuffer.Modify();
    end;

    local procedure GetManifestGroupCode(ManifestText: Text; Folder: Text): Text
    var
        Manifest: JsonObject;
    begin
        if not Manifest.ReadFrom(ManifestText) then
            exit(Folder);
        exit(FirstNonBlank(GetPathText(Manifest, 'metadata.businesscentral.groupCode'), GetPathText(Manifest, 'name'), Folder));
    end;

    local procedure ReadAllText(var Input: InStream): Text
    var
        Result: TextBuilder;
        Line: Text;
    begin
        while not Input.EOS() do begin
            Input.ReadText(Line);
            Result.AppendLine(Line);
        end;
        exit(Result.ToText());
    end;

    local procedure SetGroup(var TempBuffer: Record "Business Skill Import Buffer" temporary; Folder: Text; Manifests: Dictionary of [Text, Text]; Logos: Dictionary of [Text, Text])
    var
        Manifest: JsonObject;
        ManifestText: Text;
        LogoText: Text;
        Output: OutStream;
        GroupCode: Text;
        GroupName: Text;
    begin
        GroupCode := Folder;
        GroupName := Folder;
        if Manifests.Get(Folder, ManifestText) then
            if Manifest.ReadFrom(ManifestText) then begin
                GroupCode := FirstNonBlank(GetPathText(Manifest, 'metadata.businesscentral.groupCode'), GetPathText(Manifest, 'name'), Folder);
                GroupName := FirstNonBlank(GetPathText(Manifest, 'displayName'), GetPathText(Manifest, 'name'), Folder);
                TempBuffer."Group Description" := CopyStr(GetPathText(Manifest, 'description'), 1, MaxStrLen(TempBuffer."Group Description"));
                TempBuffer."Group Manifest".CreateOutStream(Output, TextEncoding::UTF8);
                Output.WriteText(ManifestText);
            end else
                if TempBuffer.Action <> TempBuffer.Action::"Not Supported" then
                    AddWarning(TempBuffer, StrSubstNo(InvalidManifestLbl, Folder));
        if Logos.Get(Folder, LogoText) then begin
            TempBuffer."Group Logo".CreateOutStream(Output, TextEncoding::UTF8);
            Output.WriteText(LogoText);
        end;
        TempBuffer."Group Code" := CopyStr(GroupCode, 1, MaxStrLen(TempBuffer."Group Code"));
        TempBuffer."Group Name" := CopyStr(GroupName, 1, MaxStrLen(TempBuffer."Group Name"));
        TempBuffer.Modify();
    end;

    local procedure AddWarning(var TempBuffer: Record "Business Skill Import Buffer" temporary; Warning: Text)
    begin
        TempBuffer.Warnings := CopyStr(AppendText(TempBuffer.Warnings, Warning, ' '), 1, MaxStrLen(TempBuffer.Warnings));
        TempBuffer.Reason := CopyStr(AppendText(TempBuffer.Reason, Warning, ' '), 1, MaxStrLen(TempBuffer.Reason));
    end;

    local procedure GetPathText(Values: JsonObject; Path: Text): Text
    var
        Token: JsonToken;
    begin
        if not Values.SelectToken(Path, Token) then
            exit('');
        if not Token.IsValue() then
            exit('');
        if Token.AsValue().IsNull() then
            exit('');
        exit(Token.AsValue().AsText());
    end;

    local procedure ExtractText(var DataCompression: Codeunit "Data Compression"; Entry: Text): Text
    var
        TempBlob: Codeunit "Temp Blob";
        Input: InStream;
        Result: TextBuilder;
        Line: Text;
    begin
        DataCompression.ExtractEntry(Entry, TempBlob);
        TempBlob.CreateInStream(Input, TextEncoding::UTF8);
        while not Input.EOS() do begin
            Input.ReadText(Line);
            Result.AppendLine(Line);
        end;
        exit(Result.ToText());
    end;

    local procedure GetGroupCaption(var TempRow: Record "Business Skill Import Buffer" temporary): Text
    begin
        if TempRow."Group Name" = '' then
            exit(NoGroupLbl);
        exit(TempRow."Group Name");
    end;

    local procedure IsIgnored(EntryPath: Text; Segments: List of [Text]): Boolean
    var
        FileName: Text;
    begin
        if (EntryPath = '') or EntryPath.EndsWith('/') then
            exit(true);
        if Segments.Contains('__MACOSX') then
            exit(true);
        FileName := LowerCase(Segments.Get(Segments.Count()));
        exit((FileName = '.ds_store') or (FileName = 'thumbs.db') or (FileName = 'desktop.ini'));
    end;

    local procedure IsManifestPath(Segments: List of [Text]): Boolean
    begin
        if Segments.Count() <> 3 then
            exit(false);
        exit((Segments.Get(2) = '.claude-plugin') and (LowerCase(Segments.Get(3)) = 'plugin.json'));
    end;

    local procedure IsSkillFileName(FileName: Text): Boolean
    begin
        exit(LowerCase(FileName) = LowerCase(SkillFileNameTok));
    end;

    local procedure NormalizePath(Entry: Text): Text
    begin
        exit(Entry.Replace('\', '/').TrimStart('/'));
    end;

    local procedure GetExtension(FileName: Text): Text
    begin
        if FileName.LastIndexOf('.') = 0 then
            exit('');
        exit(LowerCase(CopyStr(FileName, FileName.LastIndexOf('.'))));
    end;

    local procedure FirstNonBlank(First: Text; Second: Text; Third: Text): Text
    begin
        if First <> '' then
            exit(First);
        if Second <> '' then
            exit(Second);
        exit(Third);
    end;

    local procedure AppendText(Value: Text; Addition: Text; Separator: Text): Text
    begin
        if Addition = '' then
            exit(Value);
        if Value = '' then
            exit(Addition);
        exit(Value + Separator + Addition);
    end;

    var
        SkillFileNameTok: Label 'SKILL.md', Locked = true;
        SkillsFolderTok: Label 'skills', Locked = true;
        NonStandardLayoutLbl: Label 'Non-standard layout: expected %1/SKILL.md.', Comment = '%1 = skill name';
        NonStandardFileNameLbl: Label 'The skill file is named %1 instead of SKILL.md.', Comment = '%1 = file name';
        NameMismatchLbl: Label 'The skill name %1 differs from its folder name %2.', Comment = '%1 = skill name, %2 = folder name';
        FileNameMismatchLbl: Label 'The skill name %1 differs from its file name %2.', Comment = '%1 = skill name, %2 = file name';
        SkillResourceLbl: Label 'The file is a resource of a skill, not a skill.';
        NoSkillFrontMatterLbl: Label 'The file has no skill front matter with a name and description.';
        NotSupportedLbl: Label 'Only Markdown skill files are imported.';
        DuplicateLbl: Label 'A skill named %1 already exists. Choose Import to create another skill or Update existing to replace it.', Comment = '%1 = skill name';
        AppOwnedDuplicateLbl: Label 'The app-owned skill %1 already exists. App-owned skills are maintained by their app and cannot be updated from a file. Choose Import to create a separate manual skill.', Comment = '%1 = skill name';
        SameNameLbl: Label 'A skill with this name is also in: %1.', Comment = '%1 = list of groups';
        InvalidManifestLbl: Label 'The plugin.json of %1 is not valid JSON, so the folder name is used as the group.', Comment = '%1 = folder name';
        NoGroupLbl: Label '(no group)';
        CombinedLbl: Label 'Imported as one skill with %1.', Comment = '%1 = file path';
        SkillCreatedLbl: Label 'The skill was created.';
        SkillUpdatedLbl: Label 'The existing skill was updated.';
        XmlImportedLbl: Label 'Skills created: %1.', Comment = '%1 = number of skills';
        NoOtherGroupsErr: Label 'No other file in the package has a skill with this name.';
        MetadataGroupsLbl: Label 'From skill metadata (overrides folder).';
        MetadataFolderMismatchLbl: Label 'The groups in the skill metadata (%1) differ from its folder (%2); the metadata groups are used.', Comment = '%1 = groups from the skill metadata, %2 = group of the folder';
}
