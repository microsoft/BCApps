// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace System.AI.BusinessSkills;

/// <summary>
/// Serializes prepared skill buffers as portable UTF-8 XML, with the readable groups of the skills and the logos of skills and groups.
/// Uses document-local skill references and reads complete instruction text from the stored skill. The file carries no skill ID or owner.
/// </summary>
xmlport 4160 "Business Skill Export"
{
    Direction = Export;
    Format = Xml;
    UseDefaultNamespace = false;
    Encoding = UTF8;
    InherentEntitlements = X;
    InherentPermissions = X;

    schema
    {
        textelement(BusinessSkill)
        {
            textelement(Groups)
            {
                MinOccurs = Zero;
                tableelement(SkillGroup; "Business Skill Group")
                {
                    UseTemporary = true;
                    XmlName = 'Group';
                    MinOccurs = Zero;
                    fieldelement(GroupCode; SkillGroup.Code) { XmlName = 'Code'; }
                    fieldelement(GroupName; SkillGroup.Name) { XmlName = 'Name'; }
                    fieldelement(GroupDescription; SkillGroup.Description) { XmlName = 'Description'; }
                    textelement(GroupLogo)
                    {
                        XmlName = 'Logo';
                        TextType = BigText;
                        MinOccurs = Zero;

                        trigger OnBeforePassVariable()
                        var
                            LogoImpl: Codeunit "Business Skill Logo Impl.";
                            LogoText: Text;
                        begin
                            Clear(GroupLogo);
                            LogoText := LogoImpl.GetGroupLogoBase64(SkillGroup.ID);
                            if LogoText = '' then begin
                                currXMLport.Skip();
                                exit;
                            end;
                            GroupLogo.AddText(LogoText);
                        end;
                    }
                }
            }
            textelement(Skills)
            {
                tableelement(Skill; "Business Skill")
                {
                    UseTemporary = true;
                    XmlName = 'Skill';
                    MinOccurs = Zero;
                    fieldelement(Reference; Skill.ID) { }
                    fieldelement(Title; Skill.Title) { }
                    fieldelement(SkillDescription; Skill.Description) { XmlName = 'Description'; }
                    fieldelement(SkillVersion; Skill.Version) { XmlName = 'Version'; }
                    textelement(Content)
                    {
                        TextType = BigText;
                        trigger OnBeforePassVariable()
                        var
                            PersistedSkill: Record "Business Skill";
                        begin
                            Clear(Content);
                            PersistedSkill.Get(Skill.ID);
                            SetExportContent(PersistedSkill);
                        end;

                    }
                    textelement(Metadata)
                    {
                        TextType = BigText;
                        MinOccurs = Zero;

                        trigger OnBeforePassVariable()
                        var
                            PersistedSkill: Record "Business Skill";
                            BusinessSkillImpl: Codeunit "Business Skill Impl.";
                            MetadataObject: JsonObject;
                            MetadataText: Text;
                        begin
                            Clear(Metadata);
                            PersistedSkill.Get(Skill.ID);
                            MetadataObject := BusinessSkillImpl.GetExportMetadata(PersistedSkill);
                            if MetadataObject.Keys().Count() = 0 then begin
                                currXMLport.Skip();
                                exit;
                            end;
                            MetadataObject.WriteTo(MetadataText);
                            Metadata.AddText(MetadataText);
                        end;
                    }
                    textelement(GroupCodes)
                    {
                        MinOccurs = Zero;

                        trigger OnBeforePassVariable()
                        begin
                            GroupCodes := GetExportGroupCodes(Skill.ID);
                            if GroupCodes = '' then
                                currXMLport.Skip();
                        end;
                    }
                    textelement(SkillLogo)
                    {
                        XmlName = 'Logo';
                        TextType = BigText;
                        MinOccurs = Zero;

                        trigger OnBeforePassVariable()
                        var
                            LogoImpl: Codeunit "Business Skill Logo Impl.";
                            LogoText: Text;
                        begin
                            Clear(SkillLogo);
                            LogoText := LogoImpl.GetSkillLogoBase64(Skill.ID);
                            if LogoText = '' then begin
                                currXMLport.Skip();
                                exit;
                            end;
                            SkillLogo.AddText(LogoText);
                        end;
                    }
                }
            }
        }
    }

    internal procedure SetBuffer(var TempSkill: Record "Business Skill" temporary; var TempSkillGroup: Record "Business Skill Group" temporary)
    begin
        Skill.Copy(TempSkill, true);
        SkillGroup.Copy(TempSkillGroup, true);
    end;

    /// <summary>
    /// Returns the comma-separated codes of the groups of a skill that are part of the export.
    /// </summary>
    local procedure GetExportGroupCodes(SkillId: BigInteger) Codes: Text
    var
        GroupImpl: Codeunit "Business Skill Group Impl.";
        AllGroupCodes: List of [Code[20]];
        SkillGroupCode: Code[20];
    begin
        GroupImpl.GetGroupCodes(SkillId, AllGroupCodes);
        foreach SkillGroupCode in AllGroupCodes do
            if ExportedGroupCodes.Contains(SkillGroupCode) then begin
                if Codes <> '' then
                    Codes += ',';
                Codes += SkillGroupCode;
            end;
    end;

    [NonDebuggable]
    local procedure SetExportContent(var PersistedSkill: Record "Business Skill")
    var
        BusinessSkillImpl: Codeunit "Business Skill Impl.";
    begin
        Content.AddText(BusinessSkillImpl.GetContent(PersistedSkill).Unwrap());
    end;

    trigger OnPreXmlPort()
    begin
        Clear(ExportedGroupCodes);
        if SkillGroup.FindSet() then
            repeat
                ExportedGroupCodes.Add(SkillGroup.Code);
            until SkillGroup.Next() = 0;
    end;

    var
        ExportedGroupCodes: List of [Code[20]];
}