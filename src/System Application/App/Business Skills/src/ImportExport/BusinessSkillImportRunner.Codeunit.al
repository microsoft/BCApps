// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace System.AI.BusinessSkills;

/// <summary>
/// Imports one file of an import package. Run it with Codeunit.Run so that an error rolls back only this file.
/// </summary>
codeunit 4169 "Business Skill Import Runner"
{
    Access = Internal;
    InherentEntitlements = X;
    InherentPermissions = X;
    TableNo = "Business Skill Import Buffer";

    trigger OnRun()
    var
        BusinessSkillPort: Codeunit "Business Skill Port";
        Input: InStream;
    begin
        Rec.CalcFields(Content);
        Rec.Content.CreateInStream(Input, TextEncoding::UTF8);
        if Rec."Is Xml File" then begin
            SkillsImported := BusinessSkillPort.ImportFromStream(Input);
            exit;
        end;
        ImportMarkdown(Rec, Input);
    end;

    [NonDebuggable]
    local procedure ImportMarkdown(var ImportBuffer: Record "Business Skill Import Buffer"; var Input: InStream)
    var
        Builder: Codeunit "Business Skill Builder";
        BusinessSkillImpl: Codeunit "Business Skill Impl.";
        BusinessSkillMarkdown: Codeunit "Business Skill Markdown";
        BusinessSkillPort: Codeunit "Business Skill Port";
        FrontMatter: JsonObject;
        Name: Text;
        Description: Text;
        Version: Text;
        Body: SecretText;
    begin
        BusinessSkillMarkdown.Parse(Input, Name, Description, Version, FrontMatter, Body);
        if ImportBuffer.Action = ImportBuffer.Action::"Update Existing" then begin
            ImportBuffer.TestField("Existing Skill ID");
            SkillId := ImportBuffer."Existing Skill ID";
#pragma warning disable AA0139
            BusinessSkillImpl.UpdateImportedSkill(SkillId, Name, Description, Body, Version);
#pragma warning restore AA0139
        end else begin
#pragma warning disable AA0139
            Builder.Initialize('', Name, Body).SetManual(true).SetImported().SetDescription(Description).SetActive(false);
#pragma warning restore AA0139
            if Version <> '' then
                Builder.SetContentVersion(Version);
            SkillId := Builder.Create();
        end;
        AssignGroups(SkillId);
        ImportSkillLogo(ImportBuffer);
        BusinessSkillPort.RaiseOnAfterImportSkill(SkillId, FrontMatter, Groups);
        SkillsImported := 1;
    end;

    local procedure ImportSkillLogo(var ImportBuffer: Record "Business Skill Import Buffer")
    var
        BusinessSkillGroupImpl: Codeunit "Business Skill Group Impl.";
        LogoImpl: Codeunit "Business Skill Logo Impl.";
        Input: InStream;
        LogoBase64: Text;
    begin
        ImportBuffer.CalcFields("Skill Logo");
        if not ImportBuffer."Skill Logo".HasValue() then
            exit;
        ImportBuffer."Skill Logo".CreateInStream(Input, TextEncoding::UTF8);
        Input.ReadText(LogoBase64);
        LogoImpl.ImportSkillLogo(SkillId, LogoBase64.Trim(), BusinessSkillGroupImpl.GetModuleId());
    end;

    /// <summary>
    /// Creates the missing groups of the imported skill, sets the logo of a group that has none, and adds the skill to them. The group
    /// codes in Groups are normalized to the plugin standard and replaced with the codes of the stored groups. The reserved General
    /// group stands for skills without groups and is skipped.
    /// </summary>
    local procedure AssignGroups(ImportedSkillId: BigInteger)
    var
        BusinessSkillGroupImpl: Codeunit "Business Skill Group Impl.";
        LogoImpl: Codeunit "Business Skill Logo Impl.";
        NativeGroups: JsonArray;
        GroupToken: JsonToken;
        Group: JsonObject;
        GroupCode: Code[20];
        GroupId: Integer;
        ModuleId: Guid;
    begin
        ModuleId := BusinessSkillGroupImpl.GetModuleId();
        foreach GroupToken in Groups do begin
            Group := GroupToken.AsObject().Clone().AsObject();
            GroupCode := BusinessSkillGroupImpl.ToGroupCode(GetText(Group, 'code'));
            if (GroupCode <> '') and not BusinessSkillGroupImpl.IsReservedCode(GroupCode) then begin
                GroupId := BusinessSkillGroupImpl.EnsureGroup(GroupCode, CopyStr(GetText(Group, 'name'), 1, 100), CopyStr(GetText(Group, 'description'), 1, 2048), ModuleId);
                LogoImpl.ImportGroupLogo(GroupId, GetText(Group, 'logo'), ModuleId);
                BusinessSkillGroupImpl.AddSkill(GroupId, ImportedSkillId, ModuleId);
                Group.Replace('code', GroupCode);
                if Group.Contains('logo') then
                    Group.Remove('logo');
                NativeGroups.Add(Group);
            end;
        end;
        Groups := NativeGroups;
    end;

    local procedure GetText(Values: JsonObject; ValueKey: Text): Text
    var
        Token: JsonToken;
    begin
        if not Values.Get(ValueKey, Token) then
            exit('');
        if not Token.IsValue() then
            exit('');
        if Token.AsValue().IsNull() then
            exit('');
        exit(Token.AsValue().AsText());
    end;

    procedure SetGroups(NewGroups: JsonArray)
    begin
        Groups := NewGroups;
    end;

    procedure GetSkillId(): BigInteger
    begin
        exit(SkillId);
    end;

    procedure GetSkillsImported(): Integer
    begin
        exit(SkillsImported);
    end;

    var
        Groups: JsonArray;
        SkillId: BigInteger;
        SkillsImported: Integer;
}
