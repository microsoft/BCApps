// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace System.AI.BusinessSkills;

using System.Text;
using System.Utilities;

/// <summary>
/// Stores the optional logos of skills and groups that are shown on their tiles.
/// </summary>
codeunit 4174 "Business Skill Logo Impl."
{
    Access = Internal;
    InherentEntitlements = X;
    InherentPermissions = X;

    /// <summary>Sets the logo of a skill. App callers must own the skill; users need permission to edit it.</summary>
    procedure SetSkillLogo(SkillId: BigInteger; LogoInStream: InStream; FileName: Text; CallerAppId: Guid)
    var
        SkillLogo: Record "Business Skill Logo";
    begin
        VerifyCanChangeSkillLogo(SkillId, CallerAppId);
        if not SkillLogo.Get(SkillId) then begin
            SkillLogo."Skill ID" := SkillId;
            SkillLogo.Insert();
        end;
        SkillLogo.Logo.ImportStream(LogoInStream, FileName);
        SkillLogo.Modify();
    end;

    /// <summary>Removes the logo of a skill. App callers must own the skill; users need permission to edit it.</summary>
    procedure RemoveSkillLogo(SkillId: BigInteger; CallerAppId: Guid)
    begin
        VerifyCanChangeSkillLogo(SkillId, CallerAppId);
        DeleteSkillLogo(SkillId);
    end;

    /// <summary>Deletes the logo of a deleted skill without checks.</summary>
    procedure DeleteSkillLogo(SkillId: BigInteger)
    var
        SkillLogo: Record "Business Skill Logo";
    begin
        if SkillLogo.Get(SkillId) then
            SkillLogo.Delete();
    end;

    procedure HasSkillLogo(SkillId: BigInteger): Boolean
    var
        SkillLogo: Record "Business Skill Logo";
    begin
        if not SkillLogo.Get(SkillId) then
            exit(false);
        exit(SkillLogo.Logo.HasValue());
    end;

    procedure CopySkillLogo(SkillId: BigInteger; var TempSkillBuffer: Record "Business Skill List Buffer" temporary)
    var
        SkillLogo: Record "Business Skill Logo";
    begin
        if SkillLogo.Get(SkillId) then
            TempSkillBuffer.Logo := SkillLogo.Logo;
    end;

    /// <summary>Returns whether the caller may change the logo of a skill.</summary>
    procedure CanChangeSkillLogo(SkillId: BigInteger; CallerAppId: Guid): Boolean
    var
        Skill: Record "Business Skill";
        SkillAccess: Codeunit "Business Skill Access";
        GroupImpl: Codeunit "Business Skill Group Impl.";
    begin
        if not Skill.Get(SkillId) then
            exit(false);
        if not GroupImpl.IsModule(CallerAppId) and not IsNullGuid(Skill."Owning App ID") then
            exit(Skill."Owning App ID" = CallerAppId);
        exit(SkillAccess.CanReadSkill(SkillId) and SkillAccess.CanEditSkill(SkillId));
    end;

    local procedure VerifyCanChangeSkillLogo(SkillId: BigInteger; CallerAppId: Guid)
    begin
        if not CanChangeSkillLogo(SkillId, CallerAppId) then
            Error(ChangeSkillLogoDeniedErr);
    end;

    /// <summary>Lets the user pick an image file and sets it as the logo of a skill.</summary>
    procedure UploadSkillLogo(SkillId: BigInteger)
    var
        GroupImpl: Codeunit "Business Skill Group Impl.";
        LogoInStream: InStream;
        FileName: Text;
    begin
        VerifyCanChangeSkillLogo(SkillId, GroupImpl.GetModuleId());
        if not UploadIntoStream(SelectLogoLbl, '', ImageFilterTxt, FileName, LogoInStream) then
            exit;
        SetSkillLogo(SkillId, LogoInStream, FileName, GroupImpl.GetModuleId());
    end;

    /// <summary>Lets the user pick an image file and sets it as the logo of a group.</summary>
    procedure UploadGroupLogo(GroupId: Integer)
    var
        GroupImpl: Codeunit "Business Skill Group Impl.";
        LogoInStream: InStream;
        FileName: Text;
    begin
        GroupImpl.VerifyCanChangeGroupLogo(GroupId, GroupImpl.GetModuleId());
        if not UploadIntoStream(SelectLogoLbl, '', ImageFilterTxt, FileName, LogoInStream) then
            exit;
        GroupImpl.SetGroupLogo(GroupId, LogoInStream, FileName, GroupImpl.GetModuleId());
    end;

    /// <summary>Returns the logo of a skill as base64 text, or an empty text when the skill has no logo.</summary>
    procedure GetSkillLogoBase64(SkillId: BigInteger): Text
    var
        SkillLogo: Record "Business Skill Logo";
        TempBlob: Codeunit "Temp Blob";
        Output: OutStream;
    begin
        if not SkillLogo.Get(SkillId) then
            exit('');
        if not SkillLogo.Logo.HasValue() then
            exit('');
        TempBlob.CreateOutStream(Output);
        SkillLogo.Logo.ExportStream(Output);
        exit(ToBase64(TempBlob));
    end;

    /// <summary>Returns the logo of a group as base64 text, or an empty text when the group has no logo.</summary>
    procedure GetGroupLogoBase64(GroupId: Integer): Text
    var
        TempBlob: Codeunit "Temp Blob";
        FileExtension: Text;
    begin
        if not ExportGroupLogo(GroupId, TempBlob, FileExtension) then
            exit('');
        exit(ToBase64(TempBlob));
    end;

    /// <summary>Writes the logo of a skill to a blob and returns the file extension that matches the image format.</summary>
    procedure ExportSkillLogo(SkillId: BigInteger; var TempBlob: Codeunit "Temp Blob"; var FileExtension: Text): Boolean
    var
        SkillLogo: Record "Business Skill Logo";
        Output: OutStream;
    begin
        if not SkillLogo.Get(SkillId) then
            exit(false);
        if not SkillLogo.Logo.HasValue() then
            exit(false);
        TempBlob.CreateOutStream(Output);
        SkillLogo.Logo.ExportStream(Output);
        FileExtension := GetImageExtension(TempBlob);
        exit(true);
    end;

    /// <summary>Writes the logo of a group to a blob and returns the file extension that matches the image format.</summary>
    procedure ExportGroupLogo(GroupId: Integer; var TempBlob: Codeunit "Temp Blob"; var FileExtension: Text): Boolean
    var
        SkillGroup: Record "Business Skill Group";
        Output: OutStream;
    begin
        if (GroupId = 0) or not SkillGroup.Get(GroupId) then
            exit(false);
        if not SkillGroup.Logo.HasValue() then
            exit(false);
        TempBlob.CreateOutStream(Output);
        SkillGroup.Logo.ExportStream(Output);
        FileExtension := GetImageExtension(TempBlob);
        exit(true);
    end;

    /// <summary>
    /// Sets an imported logo on a skill. Does nothing when the logo is empty or the caller may not change the logo.
    /// </summary>
    procedure ImportSkillLogo(SkillId: BigInteger; LogoBase64: Text; CallerAppId: Guid)
    var
        TempBlob: Codeunit "Temp Blob";
        LogoInStream: InStream;
    begin
        if LogoBase64 = '' then
            exit;
        if not CanChangeSkillLogo(SkillId, CallerAppId) then
            exit;
        FromBase64(LogoBase64, TempBlob);
        TempBlob.CreateInStream(LogoInStream);
        SetSkillLogo(SkillId, LogoInStream, LogoFileNameTok + GetImageExtension(TempBlob), CallerAppId);
    end;

    /// <summary>
    /// Sets an imported logo on a group that has no logo yet. Does nothing when the logo is empty, the group already has a logo or the
    /// caller may not change it.
    /// </summary>
    procedure ImportGroupLogo(GroupId: Integer; LogoBase64: Text; CallerAppId: Guid)
    var
        SkillGroup: Record "Business Skill Group";
        GroupImpl: Codeunit "Business Skill Group Impl.";
        TempBlob: Codeunit "Temp Blob";
        LogoInStream: InStream;
    begin
        if LogoBase64 = '' then
            exit;
        if (GroupId = 0) or not SkillGroup.Get(GroupId) then
            exit;
        if SkillGroup.Logo.HasValue() then
            exit;
        if not GroupImpl.CanChangeGroupLogo(GroupId, CallerAppId) then
            exit;
        FromBase64(LogoBase64, TempBlob);
        TempBlob.CreateInStream(LogoInStream);
        GroupImpl.SetGroupLogo(GroupId, LogoInStream, LogoFileNameTok + GetImageExtension(TempBlob), CallerAppId);
    end;

    procedure ToBase64(var TempBlob: Codeunit "Temp Blob"): Text
    var
        Base64Convert: Codeunit "Base64 Convert";
        Input: InStream;
    begin
        TempBlob.CreateInStream(Input);
        exit(Base64Convert.ToBase64(Input));
    end;

    local procedure FromBase64(LogoBase64: Text; var TempBlob: Codeunit "Temp Blob")
    var
        Base64Convert: Codeunit "Base64 Convert";
        Output: OutStream;
    begin
        TempBlob.CreateOutStream(Output);
        Base64Convert.FromBase64(LogoBase64, Output);
    end;

    /// <summary>Returns the file extension of an image from its first bytes. Unknown formats are treated as PNG.</summary>
    procedure GetImageExtension(var TempBlob: Codeunit "Temp Blob"): Text
    var
        Input: InStream;
        FirstByte: Byte;
        SecondByte: Byte;
    begin
        TempBlob.CreateInStream(Input);
        if Input.Read(FirstByte) = 0 then
            exit(PngExtensionTok);
        if Input.Read(SecondByte) = 0 then
            exit(PngExtensionTok);
        case true of
            (FirstByte = 255) and (SecondByte = 216):
                exit(JpegExtensionTok);
            (FirstByte = 71) and (SecondByte = 73):
                exit(GifExtensionTok);
            (FirstByte = 66) and (SecondByte = 77):
                exit(BmpExtensionTok);
        end;
        exit(PngExtensionTok);
    end;

    var
        ChangeSkillLogoDeniedErr: Label 'You do not have permission to change the logo of this business skill.';
        SelectLogoLbl: Label 'Select a logo';
        ImageFilterTxt: Label 'Image files (*.png;*.jpg;*.jpeg;*.bmp;*.gif)|*.png;*.jpg;*.jpeg;*.bmp;*.gif', Locked = true;
        LogoFileNameTok: Label 'logo', Locked = true;
        PngExtensionTok: Label '.png', Locked = true;
        JpegExtensionTok: Label '.jpg', Locked = true;
        GifExtensionTok: Label '.gif', Locked = true;
        BmpExtensionTok: Label '.bmp', Locked = true;
}
