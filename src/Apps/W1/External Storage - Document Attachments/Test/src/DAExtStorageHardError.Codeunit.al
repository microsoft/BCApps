// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.ExternalStorage.DocumentAttachments.Test;

using Microsoft.ExternalStorage.DocumentAttachments;
using Microsoft.Foundation.Attachment;

codeunit 136821 "DA Ext. Storage Hard Error"
{
    EventSubscriberInstance = Manual;

    var
        FailureRecordId: RecordId;
        FailureMessage: Text;
        Enabled: Boolean;
        NonEmptyRootFolderValidations: Integer;

    /// <summary>
    /// Returns how often "Root Folder" was validated with a non-empty value while this codeunit was bound.
    /// The field's OnValidate trigger logs the Root Folder Configured telemetry for exactly these validations.
    /// </summary>
    procedure GetNonEmptyRootFolderValidations(): Integer
    begin
        exit(NonEmptyRootFolderValidations);
    end;

    procedure FailOnModify(DocumentAttachment: Record "Document Attachment"; NewFailureMessage: Text)
    begin
        FailureRecordId := DocumentAttachment.RecordId();
        FailureMessage := NewFailureMessage;
        Enabled := true;
    end;

    [EventSubscriber(ObjectType::Table, Database::"Document Attachment", OnBeforeModifyEvent, '', false, false)]
    local procedure DocumentAttachmentOnBeforeModify(var Rec: Record "Document Attachment"; RunTrigger: Boolean)
    begin
        if not Enabled then
            exit;
        if Rec.RecordId() <> FailureRecordId then
            exit;

        Enabled := false;
        Error(FailureMessage);
    end;

    [EventSubscriber(ObjectType::Table, Database::"DA External Storage Setup", OnAfterValidateEvent, 'Root Folder', false, false)]
    local procedure DAExternalStorageSetupOnAfterValidateRootFolder(var Rec: Record "DA External Storage Setup"; var xRec: Record "DA External Storage Setup"; CurrFieldNo: Integer)
    begin
        if Rec."Root Folder" <> '' then
            NonEmptyRootFolderValidations += 1;
    end;
}
