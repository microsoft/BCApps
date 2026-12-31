// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace System.AI.BusinessSkills;

/// <summary>
/// Reads and writes SKILL.md files as defined by the Agent Skills specification (https://agentskills.io/specification):
/// YAML front matter with a required name and description, followed by the skill instructions.
/// </summary>
codeunit 4168 "Business Skill Markdown"
{
    Access = Internal;
    InherentEntitlements = X;
    InherentPermissions = X;

    /// <summary>
    /// Parses a SKILL.md file and validates its front matter. The body after the front matter becomes the skill content.
    /// </summary>
    [TryFunction]
    [NonDebuggable]
    procedure TryParse(var Input: InStream; var Name: Text; var Description: Text; var Version: Text; var FrontMatter: JsonObject; var Body: SecretText)
    begin
        Parse(Input, Name, Description, Version, FrontMatter, Body);
    end;

    [NonDebuggable]
    procedure Parse(var Input: InStream; var Name: Text; var Description: Text; var Version: Text; var FrontMatter: JsonObject; var Body: SecretText)
    var
        BusinessSkillImpl: Codeunit "Business Skill Impl.";
        Header: TextBuilder;
        GroupCodes: List of [Text];
        Line: Text;
        HeaderClosed: Boolean;
    begin
        Clear(FrontMatter);
        Name := '';
        Description := '';
        Version := '';
        if Input.EOS() then
            Error(MissingFrontmatterErr);
        Input.ReadText(Line);
        if Line.StartsWith(ByteOrderMark()) then
            Line := Line.Substring(2);
        if Line.TrimEnd() <> FrontmatterDelimiterTok then
            Error(MissingFrontmatterErr);
        while not Input.EOS() do begin
            Input.ReadText(Line);
            if Line.TrimEnd() = FrontmatterDelimiterTok then begin
                HeaderClosed := true;
                break;
            end;
            Header.AppendLine(Line);
        end;
        if not HeaderClosed then
            Error(InvalidFrontmatterErr);
        if Header.ToText().Trim() = '' then
            Error(MissingNameErr);
        if not FrontMatter.ReadFromYaml(Header.ToText()) then
            Error(InvalidFrontmatterErr);

        Name := GetTextValue(FrontMatter, NameKeyTok);
        if Name = '' then
            Error(MissingNameErr);
        if not IsValidSkillName(Name) then
            Error(InvalidNameErr, Name);
        Description := GetTextValue(FrontMatter, DescriptionKeyTok);
        if Description.Trim() = '' then
            Error(MissingDescriptionErr);
        if StrLen(Description) > MaxDescriptionLength() then
            Error(DescriptionTooLongErr, MaxDescriptionLength());
        Version := GetMetadataVersion(FrontMatter);
        GetGroupCodes(FrontMatter, GroupCodes);
        Body := BusinessSkillImpl.ReadText(Input);
    end;

    /// <summary>
    /// Returns whether a Markdown file starts with front matter meant to describe a skill: front matter with a name or description,
    /// or front matter that cannot be read. Files without front matter, such as README files, are not skills.
    /// </summary>
    procedure HasSkillFrontMatter(var Input: InStream): Boolean
    var
        FrontMatter: JsonObject;
        Header: TextBuilder;
        Line: Text;
    begin
        if Input.EOS() then
            exit(false);
        Input.ReadText(Line);
        if Line.StartsWith(ByteOrderMark()) then
            Line := Line.Substring(2);
        if Line.TrimEnd() <> FrontmatterDelimiterTok then
            exit(false);
        while not Input.EOS() do begin
            Input.ReadText(Line);
            if Line.TrimEnd() = FrontmatterDelimiterTok then begin
                if Header.ToText().Trim() = '' then
                    exit(false);
                if not FrontMatter.ReadFromYaml(Header.ToText()) then
                    exit(true);
                exit(FrontMatter.Contains(NameKeyTok) or FrontMatter.Contains(DescriptionKeyTok));
            end;
            Header.AppendLine(Line);
        end;
        exit(true);
    end;

    /// <summary>
    /// Returns whether the name is 1 to 64 characters of lowercase letters, digits and single hyphens that do not start or end the name.
    /// </summary>
    procedure IsValidSkillName(Name: Text): Boolean
    var
        Position: Integer;
        Character: Char;
    begin
        if (StrLen(Name) < 1) or (StrLen(Name) > MaxNameLength()) then
            exit(false);
        if Name.StartsWith('-') or Name.EndsWith('-') or Name.Contains('--') then
            exit(false);
        for Position := 1 to StrLen(Name) do begin
            Character := Name[Position];
            if not (((Character >= 'a') and (Character <= 'z')) or ((Character >= '0') and (Character <= '9')) or (Character = '-')) then
                exit(false);
        end;
        exit(true);
    end;

    /// <summary>
    /// Converts text to a valid skill name: lowercase letters and digits, with other characters collapsed to single hyphens.
    /// </summary>
    procedure ToSkillName(Value: Text; Fallback: Text): Text
    var
        Result: TextBuilder;
        Position: Integer;
        Character: Char;
        PendingHyphen: Boolean;
        Name: Text;
    begin
        Value := LowerCase(Value);
        for Position := 1 to StrLen(Value) do begin
            Character := Value[Position];
            if ((Character >= 'a') and (Character <= 'z')) or ((Character >= '0') and (Character <= '9')) then begin
                if PendingHyphen and (Result.Length() > 0) then
                    Result.Append('-');
                PendingHyphen := false;
                Result.Append(Format(Character));
            end else
                PendingHyphen := true;
        end;
        Name := CopyStr(Result.ToText(), 1, MaxNameLength()).TrimEnd('-');
        if Name = '' then
            exit(Fallback);
        exit(Name);
    end;

    /// <summary>
    /// Reads the Business Central group codes from the front matter: the list or comma-separated text in metadata.businesscentral.groups,
    /// or the comma-separated text in the flat metadata key businesscentral.groups. Returns false when neither key is present; a present
    /// but empty value returns true with no codes.
    /// </summary>
    procedure GetGroupCodes(FrontMatter: JsonObject; var GroupCodes: List of [Text]): Boolean
    var
        MetadataToken: JsonToken;
        BusinessCentralToken: JsonToken;
        GroupsToken: JsonToken;
        Item: JsonToken;
        Found: Boolean;
    begin
        Clear(GroupCodes);
        if not FrontMatter.Get(MetadataKeyTok, MetadataToken) then
            exit(false);
        if not MetadataToken.IsObject() then
            exit(false);
        if MetadataToken.AsObject().Get(BusinessCentralKeyTok, BusinessCentralToken) then
            if BusinessCentralToken.IsObject() then
                Found := BusinessCentralToken.AsObject().Get(GroupsKeyTok, GroupsToken);
        if not Found then
            Found := MetadataToken.AsObject().Get(FlatGroupsKeyTok, GroupsToken);
        if not Found then
            exit(false);
        case true of
            GroupsToken.IsArray():
                foreach Item in GroupsToken.AsArray() do begin
                    if not Item.IsValue() then
                        Error(InvalidGroupsErr);
                    AddGroupCodes(Item.AsValue(), GroupCodes);
                end;
            GroupsToken.IsValue():
                AddGroupCodes(GroupsToken.AsValue(), GroupCodes);
            else
                Error(InvalidGroupsErr);
        end;
        exit(true);
    end;

    /// <summary>
    /// Reads the path of the logo file of a skill, relative to the folder of its file: metadata.businesscentral.logo, or the flat
    /// metadata key businesscentral.logo. Returns an empty text when neither key holds a text value.
    /// </summary>
    procedure GetLogoPath(FrontMatter: JsonObject): Text
    var
        MetadataToken: JsonToken;
        BusinessCentralToken: JsonToken;
        LogoToken: JsonToken;
        Found: Boolean;
    begin
        if not FrontMatter.Get(MetadataKeyTok, MetadataToken) then
            exit('');
        if not MetadataToken.IsObject() then
            exit('');
        if MetadataToken.AsObject().Get(BusinessCentralKeyTok, BusinessCentralToken) then
            if BusinessCentralToken.IsObject() then
                Found := BusinessCentralToken.AsObject().Get(LogoKeyTok, LogoToken);
        if not Found then
            Found := MetadataToken.AsObject().Get(FlatLogoKeyTok, LogoToken);
        if not Found then
            exit('');
        if not LogoToken.IsValue() then
            exit('');
        if LogoToken.AsValue().IsNull() then
            exit('');
        exit(LogoToken.AsValue().AsText().Trim());
    end;

    local procedure AddGroupCodes(Value: JsonValue; var GroupCodes: List of [Text])
    var
        GroupCode: Text;
    begin
        if Value.IsNull() then
            exit;
        foreach GroupCode in Value.AsText().Split(',') do
            if GroupCode.Trim() <> '' then
                GroupCodes.Add(GroupCode.Trim());
    end;

    procedure MaxNameLength(): Integer
    begin
        exit(64);
    end;

    procedure MaxDescriptionLength(): Integer
    begin
        exit(1024);
    end;

    /// <summary>
    /// Writes a SKILL.md file. Version, status (businesscentral.active) and the comma-separated group codes are written as string values under the metadata key,
    /// and subscriber metadata as additional top-level front matter keys. Values are written in JSON notation, which is valid YAML.
    /// </summary>
    [NonDebuggable]
    procedure Write(var Output: OutStream; Name: Text; Description: Text; Version: Text; Active: Boolean; GroupCodes: Text; OwningAppId: Guid; SkillCode: Text; ExtraMetadata: JsonObject; Content: SecretText)
    begin
        Write(Output, Name, Description, Version, Active, GroupCodes, OwningAppId, SkillCode, ExtraMetadata, Content, '');
    end;

    /// <summary>
    /// Writes a SKILL.md file with the path of its logo file, relative to the folder of the file, in businesscentral.logo.
    /// </summary>
    [NonDebuggable]
    procedure Write(var Output: OutStream; Name: Text; Description: Text; Version: Text; Active: Boolean; GroupCodes: Text; OwningAppId: Guid; SkillCode: Text; ExtraMetadata: JsonObject; Content: SecretText; LogoPath: Text)
    var
        BusinessSkillImpl: Codeunit "Business Skill Impl.";
        Value: JsonValue;
        Token: JsonToken;
        MetadataKey: Text;
        TokenText: Text;
    begin
        WriteLine(Output, FrontmatterDelimiterTok);
        Value.SetValue(Name);
        WriteLine(Output, NameKeyTok + ': ' + ValueText(Value));
        Value.SetValue(Description);
        WriteLine(Output, DescriptionKeyTok + ': ' + ValueText(Value));
        foreach MetadataKey in ExtraMetadata.Keys() do begin
            ExtraMetadata.Get(MetadataKey, Token);
            Token.WriteTo(TokenText);
            WriteLine(Output, YamlKey(MetadataKey) + ': ' + TokenText);
        end;
        WriteLine(Output, MetadataKeyTok + ':');
        Value.SetValue(Version);
        WriteLine(Output, '  ' + VersionKeyTok + ': ' + ValueText(Value));
        Value.SetValue(Format(Active, 0, 9));
        WriteLine(Output, '  ' + FlatActiveKeyTok + ': ' + ValueText(Value));
        if GroupCodes <> '' then begin
            Value.SetValue(GroupCodes);
            WriteLine(Output, '  ' + FlatGroupsKeyTok + ': ' + ValueText(Value));
        end;
        if LogoPath <> '' then begin
            Value.SetValue(LogoPath);
            WriteLine(Output, '  ' + FlatLogoKeyTok + ': ' + ValueText(Value));
        end;
        if not IsNullGuid(OwningAppId) then begin
            Value.SetValue(Format(OwningAppId, 0, 4).ToLower());
            WriteLine(Output, '  ' + FlatAppIdKeyTok + ': ' + ValueText(Value));
            Value.SetValue(SkillCode);
            WriteLine(Output, '  ' + FlatSkillCodeKeyTok + ': ' + ValueText(Value));
        end;
        WriteLine(Output, FrontmatterDelimiterTok);
        BusinessSkillImpl.WriteText(Output, Content);
    end;

    /// <summary>
    /// Reads the owning app and skill code that an export writes for an app-owned skill. Returns false when the file has none.
    /// </summary>
    procedure GetAppSkillIdentity(FrontMatter: JsonObject; var OwningAppId: Guid; var SkillCode: Text): Boolean
    var
        Token: JsonToken;
    begin
        Clear(OwningAppId);
        Clear(SkillCode);
        if not FrontMatter.Get(MetadataKeyTok, Token) then
            exit(false);
        if not Token.IsObject() then
            exit(false);
        if not Evaluate(OwningAppId, GetTextValue(Token.AsObject(), FlatAppIdKeyTok)) then
            exit(false);
        SkillCode := GetTextValue(Token.AsObject(), FlatSkillCodeKeyTok);
        exit(not IsNullGuid(OwningAppId) and (SkillCode <> ''));
    end;

    local procedure WriteLine(var Output: OutStream; Line: Text)
    var
        LineFeed: Char;
    begin
        LineFeed := 10;
        Output.WriteText(Line + Format(LineFeed));
    end;

    local procedure ValueText(Value: JsonValue) Result: Text
    begin
        Value.WriteTo(Result);
    end;

    local procedure YamlKey(MetadataKey: Text): Text
    var
        Value: JsonValue;
        Position: Integer;
        Character: Char;
    begin
        for Position := 1 to StrLen(MetadataKey) do begin
            Character := MetadataKey[Position];
            if not (((Character >= 'a') and (Character <= 'z')) or ((Character >= 'A') and (Character <= 'Z')) or
                    ((Character >= '0') and (Character <= '9')) or (Character = '-') or (Character = '_'))
            then begin
                Value.SetValue(MetadataKey);
                exit(ValueText(Value));
            end;
        end;
        exit(MetadataKey);
    end;

    local procedure GetMetadataVersion(FrontMatter: JsonObject): Text
    var
        Token: JsonToken;
        Version: Text;
    begin
        if not FrontMatter.Get(MetadataKeyTok, Token) then
            exit('');
        if not Token.IsObject() then
            Error(InvalidMetadataErr);
        Version := GetTextValue(Token.AsObject(), VersionKeyTok);
        if StrLen(Version) > 50 then
            Error(VersionTooLongErr);
        exit(Version);
    end;

    local procedure GetTextValue(Values: JsonObject; ValueKey: Text): Text
    var
        Token: JsonToken;
    begin
        if not Values.Get(ValueKey, Token) then
            exit('');
        if not Token.IsValue() then
            Error(InvalidValueErr, ValueKey);
        if Token.AsValue().IsNull() then
            exit('');
        exit(Token.AsValue().AsText());
    end;

    local procedure ByteOrderMark(): Text
    var
        Mark: Char;
    begin
        Mark := 65279;
        exit(Format(Mark));
    end;

    var
        FrontmatterDelimiterTok: Label '---', Locked = true;
        NameKeyTok: Label 'name', Locked = true;
        DescriptionKeyTok: Label 'description', Locked = true;
        MetadataKeyTok: Label 'metadata', Locked = true;
        VersionKeyTok: Label 'version', Locked = true;
        FlatActiveKeyTok: Label 'businesscentral.active', Locked = true;
        BusinessCentralKeyTok: Label 'businesscentral', Locked = true;
        GroupsKeyTok: Label 'groups', Locked = true;
        FlatGroupsKeyTok: Label 'businesscentral.groups', Locked = true;
        LogoKeyTok: Label 'logo', Locked = true;
        FlatLogoKeyTok: Label 'businesscentral.logo', Locked = true;
        FlatAppIdKeyTok: Label 'businesscentral.appId', Locked = true;
        FlatSkillCodeKeyTok: Label 'businesscentral.skillCode', Locked = true;
        MissingFrontmatterErr: Label 'The file must start with YAML front matter between --- lines.';
        InvalidFrontmatterErr: Label 'The file contains invalid YAML front matter.';
        MissingNameErr: Label 'The front matter must contain a name.';
        InvalidNameErr: Label 'The name %1 is not valid. Use 1 to 64 lowercase letters, digits and hyphens, without a hyphen at the start or end and without consecutive hyphens.', Comment = '%1 = skill name';
        MissingDescriptionErr: Label 'The front matter must contain a description.';
        DescriptionTooLongErr: Label 'The description must not exceed %1 characters.', Comment = '%1 = maximum length';
        InvalidMetadataErr: Label 'The metadata key in the front matter must contain key-value pairs.';
        InvalidValueErr: Label 'The front matter key %1 must have a single value.', Comment = '%1 = key';
        VersionTooLongErr: Label 'The metadata version must not exceed 50 characters.';
        InvalidGroupsErr: Label 'The businesscentral.groups metadata must be a list of group codes or comma-separated text.';
}
