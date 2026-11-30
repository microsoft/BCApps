// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace System.AI.BusinessSkills;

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
        ImportDialog: Page "Business Skill Import Dialog";
        Name: Text[250];
        Description: Text[2048];
        Content: Text;
    begin
        Content := BusinessSkillImpl.ReadText(Input).Unwrap();
        ReadFrontmatter(Content, Name, Description);
        if (Name = '') or (Description = '') then
            if PromptForMetadata then begin
                ImportDialog.SetMetadata(Name, Description);
                if ImportDialog.RunModal() <> Action::OK then
                    exit(false);
                ImportDialog.GetMetadata(Name, Description);
            end else
                if Name = '' then
                    Name := CopyStr(FileName, 1, FileName.LastIndexOf('.') - 1);

        Builder.Initialize('', Name, Content).SetManual(true).SetDescription(Description).SetActive(false).Create();
        exit(true);
    end;

    [NonDebuggable]
    local procedure ReadFrontmatter(var Content: Text; var Name: Text[250]; var Description: Text[2048])
    var
        Metadata: JsonObject;
        Header: TextBuilder;
        LineBreakBuilder: TextBuilder;
        Lines: List of [Text];
        Line: Text;
        LineBreak: Text;
        Position: Integer;
        BodyPosition: Integer;
    begin
        LineBreakBuilder.AppendLine();
        LineBreak := LineBreakBuilder.ToText();
        if (Content <> '---') and not Content.StartsWith('---' + LineBreak) then
            exit;

        Lines := Content.Split(LineBreak);
        Position := 1;
        foreach Line in Lines do begin
            if Position > 1 then begin
                if Line = '---' then begin
                    BodyPosition := Position + StrLen(Line) + StrLen(LineBreak);
                    break;
                end;
                Header.AppendLine(Line);
            end;
            Position += StrLen(Line) + StrLen(LineBreak);
        end;
        if BodyPosition = 0 then
            Error(InvalidFrontmatterErr);
        if Header.Length() > 0 then begin
            if not Metadata.ReadFromYaml(Header.ToText()) then
                Error(InvalidFrontmatterErr);
            Name := GetMetadataValue(Metadata, 'name');
            Description := GetMetadataValue(Metadata, 'description');
        end;
        Content := CopyStr(Content, BodyPosition);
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
        InvalidFrontmatterErr: Label 'The Markdown file contains invalid YAML frontmatter.';
}
