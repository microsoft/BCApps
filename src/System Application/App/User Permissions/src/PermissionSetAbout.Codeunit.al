// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace System.Security.AccessControl;

/// <summary>
/// Reads and displays runtime-resolved information about a permission set.
/// </summary>
codeunit 9854 "Permission Set About"
{
    Access = Public;

    /// <summary>
    /// Reads the complete runtime-resolved title and text for the specified permission set.
    /// </summary>
    /// <param name="PermissionScope">The scope of the permission set.</param>
    /// <param name="AppId">The app ID of the permission set.</param>
    /// <param name="RoleId">The role ID of the permission set.</param>
    /// <param name="AboutTitle">The title, cleared before each read.</param>
    /// <param name="AboutText">The text, cleared before each read.</param>
    /// <returns>True if the permission set exists, even when both properties are empty; otherwise false.</returns>
    procedure Read(PermissionScope: Option System,Tenant; AppId: Guid; RoleId: Code[20]; var AboutTitle: Text; var AboutText: Text): Boolean
    var
        AggregatePermissionSet: Record "Aggregate Permission Set";
        AboutInStream: InStream;
        AboutBigText: BigText;
    begin
        Clear(AboutTitle);
        Clear(AboutText);
        if RoleId = '' then
            exit(false);
        if not AggregatePermissionSet.Get(PermissionScope, AppId, RoleId) then
            exit(false);

        AggregatePermissionSet.CalcFields(AboutText, AboutTitle);
        if AggregatePermissionSet.AboutTitle.HasValue() then begin
            AggregatePermissionSet.AboutTitle.CreateInStream(AboutInStream, TextEncoding::UTF8);
            if not AboutBigText.Read(AboutInStream) then
                Error(CannotReadPermissionSetAboutErr);
            AboutBigText.GetSubText(AboutTitle, 1);
        end;
        if AggregatePermissionSet.AboutText.HasValue() then begin
            Clear(AboutBigText);
            AggregatePermissionSet.AboutText.CreateInStream(AboutInStream, TextEncoding::UTF8);
            if not AboutBigText.Read(AboutInStream) then
                Error(CannotReadPermissionSetAboutErr);
            AboutBigText.GetSubText(AboutText, 1);
        end;
        exit(true);
    end;

    /// <summary>
    /// Displays the permission set's information, or reports that the permission set is unavailable.
    /// </summary>
    /// <param name="PermissionScope">The scope of the permission set.</param>
    /// <param name="AppId">The app ID of the permission set.</param>
    /// <param name="RoleId">The role ID of the permission set.</param>
    procedure Show(PermissionScope: Option System,Tenant; AppId: Guid; RoleId: Code[20])
    var
        PermissionSetAbout: Page "Permission Set About";
        AboutTitle: Text;
        AboutText: Text;
    begin
        if not Read(PermissionScope, AppId, RoleId, AboutTitle, AboutText) then
            Error(PermissionSetUnavailableErr);

        PermissionSetAbout.SetAbout(AboutTitle, AboutText);
        PermissionSetAbout.RunModal();
    end;

    var
        PermissionSetUnavailableErr: Label 'This permission set is no longer available. Refresh the Permission Sets page and try again.';
        CannotReadPermissionSetAboutErr: Label 'The additional information for this permission set could not be read.';
}
