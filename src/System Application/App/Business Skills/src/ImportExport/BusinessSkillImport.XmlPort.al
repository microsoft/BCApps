// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace System.AI.BusinessSkills;

/// <summary>
/// Reads portable skill descriptions and instructions, with the groups of the skills and the logos of skills and groups.
/// Delegates reference validation and creation to the port codeunit so each imported skill is a new, independent, inactive manual skill.
/// Files without groups or logos, written before they were part of the format, are still accepted.
/// </summary>
xmlport 4161 "Business Skill Import"
{
    Direction = Import;
    Format = Xml;
    UseDefaultNamespace = false;
    PreserveWhiteSpace = true;
    DefaultFieldsValidation = false;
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
                tableelement(TempSkillGroup; "Business Skill Group")
                {
                    UseTemporary = true;
                    AutoSave = false;
                    XmlName = 'Group';
                    MinOccurs = Zero;
                    fieldelement(GroupCode; TempSkillGroup.Code) { XmlName = 'Code'; }
                    fieldelement(GroupName; TempSkillGroup.Name) { XmlName = 'Name'; MinOccurs = Zero; }
                    fieldelement(GroupDescription; TempSkillGroup.Description) { XmlName = 'Description'; MinOccurs = Zero; }
                    textelement(GroupLogo)
                    {
                        XmlName = 'Logo';
                        TextType = BigText;
                        MinOccurs = Zero;
                    }
                    trigger OnBeforeInsertRecord()
                    begin
                        Port.ImportGroupElement(TempSkillGroup, GetBigText(GroupLogo));
                        Clear(TempSkillGroup.Name);
                        Clear(TempSkillGroup.Description);
                        Clear(GroupLogo);
                    end;
                }
            }
            textelement(Skills)
            {
                tableelement(TempSkill; "Business Skill")
                {
                    UseTemporary = true;
                    AutoSave = false;
                    XmlName = 'Skill';
                    MinOccurs = Zero;
                    fieldelement(Reference; TempSkill.ID) { }
                    fieldelement(Title; TempSkill.Title) { }
                    fieldelement(SkillDescription; TempSkill.Description)
                    {
                        XmlName = 'Description';
                        MinOccurs = Zero;
                    }
                    fieldelement(SkillVersion; TempSkill.Version) { XmlName = 'Version'; MinOccurs = Zero; }
                    textelement(Content) { TextType = BigText; }
                    textelement(Metadata)
                    {
                        TextType = BigText;
                        MinOccurs = Zero;
                    }
                    textelement(GroupCodes)
                    {
                        MinOccurs = Zero;
                    }
                    textelement(SkillLogo)
                    {
                        XmlName = 'Logo';
                        TextType = BigText;
                        MinOccurs = Zero;
                    }
                    trigger OnBeforeInsertRecord()
                    begin
                        Port.ImportSkillElement(TempSkill, GetImportContent(), GetImportMetadata(), GroupCodes, GetBigText(SkillLogo));
                        Clear(TempSkill.Description);
                        Clear(TempSkill.Version);
                        Clear(Content);
                        Clear(Metadata);
                        Clear(GroupCodes);
                        Clear(SkillLogo);
                    end;
                }
            }
        }
    }

    internal procedure SetPort(PortCodeunit: Codeunit "Business Skill Port")
    begin
        Port := PortCodeunit;
    end;

    [NonDebuggable]
    local procedure GetImportContent(): SecretText
    var
        Value: Text;
    begin
        Content.GetSubText(Value, 1, Content.Length());
        exit(Value);
    end;

    local procedure GetBigText(Value: BigText) Result: Text
    begin
        if Value.Length() = 0 then
            exit('');
        Value.GetSubText(Result, 1, Value.Length());
        exit(Result.Trim());
    end;

    local procedure GetImportMetadata(): JsonObject
    var
        MetadataObject: JsonObject;
        Value: Text;
    begin
        if Metadata.Length() = 0 then
            exit(MetadataObject);
        Metadata.GetSubText(Value, 1, Metadata.Length());
        if Value.Trim() = '' then
            exit(MetadataObject);
        if not MetadataObject.ReadFrom(Value) then
            Error(InvalidMetadataErr);
        exit(MetadataObject);
    end;

    var
        Port: Codeunit "Business Skill Port";
        InvalidMetadataErr: Label 'The skill metadata in the XML file is not a valid JSON object.';
}
