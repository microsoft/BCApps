// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.ExternalStorage.DocumentAttachments;

using Microsoft.Foundation.Attachment;
using System.Environment;
using System.Upgrade;

codeunit 8760 "DA Ext. Storage Upgrade"
{
    Access = Internal;
    InherentEntitlements = X;
    InherentPermissions = X;
    Subtype = Upgrade;
    Permissions = tabledata "Document Attachment" = rm,
                  tabledata "Tenant Media" = r;

    trigger OnUpgradePerCompany()
    begin
        UpgradeStoredInternally();
    end;

    internal procedure UpgradeStoredInternally()
    var
        UpgradeTag: Codeunit "Upgrade Tag";
    begin
        if UpgradeTag.HasUpgradeTag(GetStoredInternallyUpgradeTag()) then
            exit;

        SetStoredInternallyForExistingAttachments();

        UpgradeTag.SetUpgradeTag(GetStoredInternallyUpgradeTag());
    end;

    /// <summary>
    /// Sets "Stored Internally" on attachments that have their file in the database but were created while the field did not exist.
    /// The InitValue of the field only applies to new records.
    /// </summary>
    internal procedure SetStoredInternallyForExistingAttachments()
    var
        DocumentAttachment: Record "Document Attachment";
    begin
        // DataTransfer cannot be used: a media reference can outlive its content, and only HasValue() verifies that the media exists.
        DocumentAttachment.SetRange("Stored Internally", false);
        DocumentAttachment.SetLoadFields("Document Reference ID", "Stored Externally");
        if DocumentAttachment.FindSet(true) then
            repeat
                if HasInternalContent(DocumentAttachment) then begin
                    DocumentAttachment."Stored Internally" := true;
                    DocumentAttachment.Modify(false);
                end;
            until DocumentAttachment.Next() = 0;
    end;

    local procedure HasInternalContent(var DocumentAttachment: Record "Document Attachment"): Boolean
    var
        TenantMedia: Record "Tenant Media";
    begin
        if not DocumentAttachment."Document Reference ID".HasValue() then
            exit(false);

        // Marking empty media as stored internally would disable restoring the file from external storage.
        // The content is only loaded for attachments with an external copy, to avoid reading every file.
        if not DocumentAttachment."Stored Externally" then
            exit(true);

        if not TenantMedia.Get(DocumentAttachment."Document Reference ID".MediaId()) then
            exit(false);

        TenantMedia.CalcFields(Content);
        exit(TenantMedia.Content.Length() > 0);
    end;

    internal procedure GetStoredInternallyUpgradeTag(): Code[250]
    begin
        exit('MS-14873-DocumentAttachmentStoredInternally-20261207');
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Upgrade Tag", 'OnGetPerCompanyUpgradeTags', '', false, false)]
    local procedure RegisterPerCompanyUpgradeTags(var PerCompanyUpgradeTags: List of [Code[250]])
    begin
        PerCompanyUpgradeTags.Add(GetStoredInternallyUpgradeTag());
    end;
}
