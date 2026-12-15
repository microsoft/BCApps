// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace System.AI.BusinessSkills;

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
    procedure UploadGroupLogo(GroupCode: Code[20])
    var
        GroupImpl: Codeunit "Business Skill Group Impl.";
        LogoInStream: InStream;
        FileName: Text;
    begin
        GroupImpl.VerifyCanChangeGroupLogo(GroupCode, GroupImpl.GetModuleId());
        if not UploadIntoStream(SelectLogoLbl, '', ImageFilterTxt, FileName, LogoInStream) then
            exit;
        GroupImpl.SetGroupLogo(GroupCode, LogoInStream, FileName, GroupImpl.GetModuleId());
    end;

    var
        ChangeSkillLogoDeniedErr: Label 'You do not have permission to change the logo of this business skill.';
        SelectLogoLbl: Label 'Select a logo';
        ImageFilterTxt: Label 'Image files (*.png;*.jpg;*.jpeg;*.bmp;*.gif)|*.png;*.jpg;*.jpeg;*.bmp;*.gif', Locked = true;
}
