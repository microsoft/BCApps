// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace System.AI.BusinessSkills;

using System.Utilities;

codeunit 4168 "Business Skill Markdown Import"
{
    Access = Internal;
    InherentEntitlements = X;
    InherentPermissions = X;

    [NonDebuggable]
    procedure Import(var Input: InStream; FileName: Text; PromptForMetadata: Boolean): Boolean
    var
        Builder: Codeunit "Business Skill Builder";
        BusinessSkillImpl: Codeunit "Business Skill Impl.";
        BusinessSkillPort: Codeunit "Business Skill Port";
        TempBlob: Codeunit "Temp Blob";
        ImportDialog: Page "Business Skill Import Dialog";
        FrontMatter: JsonObject;
        MarkdownInput: InStream;
        Output: OutStream;
        Name: Text[250];
        Description: Text[2048];
        Content: SecretText;
        SkillId: BigInteger;
    begin
        TempBlob.CreateOutStream(Output, BusinessSkillImpl.GetEncoding());
        CopyStream(Output, Input);
        TempBlob.CreateInStream(MarkdownInput, BusinessSkillImpl.GetEncoding());
        if not ReadFrontmatter(MarkdownInput, Name, Description, FrontMatter) then
            TempBlob.CreateInStream(MarkdownInput, BusinessSkillImpl.GetEncoding());
        Content := BusinessSkillImpl.ReadText(MarkdownInput);
        if (Name = '') or (Description = '') then
            if PromptForMetadata then begin
                ImportDialog.SetMetadata(Name, Description);
                if ImportDialog.RunModal() <> Action::OK then
                    exit(false);
                ImportDialog.GetMetadata(Name, Description);
            end else
                if Name = '' then
#pragma warning disable AA0139
                    Name := CopyStr(FileName, 1, FileName.LastIndexOf('.') - 1);
#pragma warning restore AA0139

        SkillId := Builder.Initialize('', Name, Content).SetManual(true).SetImported().SetDescription(Description).SetActive(false).Create();
        BusinessSkillPort.RaiseOnAfterImportSkill(SkillId, FrontMatter);
        exit(true);
    end;

    [NonDebuggable]
    local procedure ReadFrontmatter(var Input: InStream; var Name: Text[250]; var Description: Text[2048]; var Metadata: JsonObject): Boolean
    var
        Header: TextBuilder;
        Line: Text;
        HeaderClosed: Boolean;
    begin
        Input.ReadText(Line);
        if Line <> FrontmatterDelimiterTok then
            exit(false);

        while not Input.EOS() do begin
            Input.ReadText(Line);
            if Line = FrontmatterDelimiterTok then begin
                HeaderClosed := true;
                break;
            end;
            Header.AppendLine(Line);
        end;
        if not HeaderClosed then
            Error(InvalidFrontmatterErr);
        if Header.Length() > 0 then begin
            if not Metadata.ReadFromYaml(Header.ToText()) then
                Error(InvalidFrontmatterErr);

#pragma warning disable AA0139
            Name := GetMetadataValue(Metadata, 'name');
            Description := GetMetadataValue(Metadata, 'description');
#pragma warning restore AA0139
        end;
        exit(true);
    end;

    [NonDebuggable]
    local procedure GetMetadataValue(Metadata: JsonObject; MetadataKey: Text): Text
    var
        Token: JsonToken;
    begin
        if not Metadata.Get(MetadataKey, Token) then
            exit('');
        if not Token.IsValue() then
            Error(InvalidFrontmatterErr);
        if Token.AsValue().IsNull() then
            exit('');
        exit(Token.AsValue().AsText());
    end;

    var
        FrontmatterDelimiterTok: Label '---', Locked = true, Comment = 'Standard YAML frontmatter delimiter in Agent Skills Markdown files.';
        InvalidFrontmatterErr: Label 'The Markdown file contains invalid YAML frontmatter.';
}
