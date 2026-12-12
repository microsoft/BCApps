// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace System.AI.BusinessSkills;

/// <summary>
/// Reads portable skill descriptions and instructions.
/// Delegates reference validation and creation to the port codeunit so each imported skill is a new, independent, inactive manual skill.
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
                    trigger OnBeforeInsertRecord()
                    begin
                        Port.ImportSkillElement(TempSkill, GetImportContent(), GetImportMetadata());
                        Clear(TempSkill.Description);
                        Clear(TempSkill.Version);
                        Clear(Content);
                        Clear(Metadata);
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
