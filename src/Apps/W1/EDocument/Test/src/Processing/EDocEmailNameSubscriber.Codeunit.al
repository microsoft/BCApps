// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.eServices.EDocument.Test;

using Microsoft.eServices.EDocument;

codeunit 133505 "E-Doc. Email Name Subscriber"
{
    EventSubscriberInstance = Manual;
    Access = Internal;

    var
        NewAttachmentName: Text;
        KeepDefaultName: Boolean;
        CapturedOuterFileExtension: Text;
        CapturedDefaultName: Text;

    procedure SetAttachmentName(Name: Text)
    begin
        NewAttachmentName := Name;
        KeepDefaultName := false;
    end;

    procedure SetKeepDefaultName()
    begin
        KeepDefaultName := true;
    end;

    procedure GetCapturedOuterFileExtension(): Text
    begin
        exit(CapturedOuterFileExtension);
    end;

    procedure GetCapturedDefaultName(): Text
    begin
        exit(CapturedDefaultName);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"E-Document Emailing", 'OnCreateAttachmentNameOnBeforeNormalizeAttachmentName', '', false, false)]
    local procedure OnCreateAttachmentNameOnBeforeNormalizeAttachmentName(OuterFileExtension: Text; var AttachmentName: Text)
    begin
        CapturedOuterFileExtension := OuterFileExtension;
        CapturedDefaultName := AttachmentName;
        if not KeepDefaultName then
            AttachmentName := NewAttachmentName;
    end;
}
