// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.eServices.EDocument;

using Microsoft.Foundation.Reporting;
using Microsoft.Sales.Customer;
using System.EMail;
using System.IO;
using System.Reflection;
using System.Telemetry;
using System.Utilities;

codeunit 6188 "E-Document Emailing"
{
    InherentEntitlements = X;
    InherentPermissions = X;

    var
        GlobalTempBlobList: Codeunit "Temp Blob List";
        GlobalExtensionList: List of [Text];
        EDocumentAttachmentNameTok: Label '%1 %2', Locked = true, Comment = '%1 = Attachment name, %2 = File format';
        PDFFileTypeTok: Label '.pdf', Locked = true;
        ZipFileTypeTok: Label '.zip', Locked = true;
        FileNoTok: Label '_%1', Locked = true;

    /// <summary>
    /// Sends an e-mail with attached e-document if it exists for the specified posted sales document. 
    /// </summary>
    /// <param name="DocumentSendingProfile">Document sending profile</param>
    /// <param name="ReportUsage">Report selection usage to specify e-mail body and PDF attachment</param>
    /// <param name="RecordVariant">Document record as variant</param>
    /// <param name="DocNo">Document no.</param>
    /// <param name="DocName">Document name.</param>
    /// <param name="ToCust">Customer code.</param>
    /// <param name="ShowDialog">Indicates if dialog will be shown on e-mail sending</param>
    procedure SendEDocumentEmail(
       DocumentSendingProfile: Record "Document Sending Profile";
       ReportUsage: Enum "Report Selection Usage";
       RecordVariant: Variant;
       DocNo: Code[20];
       DocName: Text[150];
       ToCust: Code[20];
       ShowDialog: Boolean)
    var
        ReportSelections: Record "Report Selections";
        DocumentMailing: Codeunit "Document-Mailing";
        TypeHelper: Codeunit "Type Helper";
        AttachmentsTempBlob: Codeunit "Temp Blob";
        EmailBodyTempBlob: Codeunit "Temp Blob";
        SourceReference: RecordRef;
        SourceTableIDs: List of [Integer];
        SourceIDs: List of [Guid];
        SourceRelationTypes: List of [Integer];
        SendToEmailAddress: Text[250];
        AttachmentFileName: Text[250];
        AttachmentFileExtension: Text;
    begin
        TypeHelper.CopyRecVariantToRecRef(RecordVariant, SourceReference);
        CreateSourceLists(ToCust, SourceReference, SourceTableIDs, SourceIDs, SourceRelationTypes);
        ReportSelections.GetEmailBodyForCust(EmailBodyTempBlob, ReportUsage, RecordVariant, ToCust, SendToEmailAddress);

        AttachmentsTempBlob := CreateAttachmentsBlob(
            DocumentSendingProfile,
            ReportUsage,
            RecordVariant,
            DocNo,
            DocName,
            ToCust,
            AttachmentFileName,
            AttachmentFileExtension);

        DocumentMailing.EmailFile(
            AttachmentsTempBlob.CreateInStream(),
            AttachmentFileName + AttachmentFileExtension,
            EmailBodyTempBlob,
            DocNo,
            SendToEmailAddress,
            DocName,
            not ShowDialog,
            ReportUsage.AsInteger(),
            SourceTableIDs,
            SourceIDs,
            SourceRelationTypes
        );
    end;

    procedure SetAttachments(Attachments: Codeunit "Temp Blob List"; ExtensionList: List of [Text])
    begin
        GlobalTempBlobList := Attachments;
        GlobalExtensionList := ExtensionList;
    end;

    local procedure CreateSourceLists(ToCust: Code[20]; var SourceReference: RecordRef; var SourceTableIDs: List of [Integer]; var SourceIDs: List of [Guid]; var SourceRelationTypes: List of [Integer])
    var
        Customer: Record Customer;
        Telemetry: Codeunit Telemetry;
        EDocumentEmailingNoCustomerErr: Label 'No customer found for email sending';
    begin
        SourceTableIDs.Add(SourceReference.Number());
        SourceIDs.Add(SourceReference.Field(SourceReference.SystemIdNo).Value());
        SourceRelationTypes.Add(Enum::"Email Relation Type"::"Primary Source".AsInteger());

        Customer.SetLoadFields("No.", SystemId);
        if Customer.Get(ToCust) then begin
            SourceTableIDs.Add(Database::Customer);
            SourceIDs.Add(Customer.SystemId);
            SourceRelationTypes.Add(Enum::"Email Relation Type"::"Related Entity".AsInteger());
        end else
            Telemetry.LogMessage('0000Q1P', EDocumentEmailingNoCustomerErr, Verbosity::Error, DataClassification::SystemMetadata, TelemetryScope::All);
    end;

    local procedure CreateZipArchiveWithEDocAttachments(var DataCompression: Codeunit "Data Compression"; var TempBlobList: Codeunit "Temp Blob List"; AttachmentFileName: Text[250])
    var
        TempBlob: Codeunit "Temp Blob";
        FileNo: Text[3];
        i: Integer;
    begin
        DataCompression.CreateZipArchive();
        if TempBlobList.Count() = 1 then begin
            TempBlobList.Get(1, TempBlob);
            DataCompression.AddEntry(TempBlob.CreateInStream(), AttachmentFileName + GlobalExtensionList.Get(1));
        end else
            for i := 1 to TempBlobList.Count() do begin
                TempBlobList.Get(i, TempBlob);
                FileNo := StrSubstNo(FileNoTok, i);
                DataCompression.AddEntry(TempBlob.CreateInStream(), AttachmentFileName + FileNo + GlobalExtensionList.Get(i));
            end;
    end;

    local procedure AddPdfAttachmentToZipArchive(var DataCompression: Codeunit "Data Compression"; ReportUsage: Enum "Report Selection Usage"; RecordVariant: Variant; ToCust: Code[20]; AttachmentFileName: Text[250])
    var
        ReportSelections: Record "Report Selections";
        TempBlob: Codeunit "Temp Blob";
    begin
        ReportSelections.GetPdfReportForCust(TempBlob, ReportUsage, RecordVariant, ToCust);
        if TempBlob.HasValue() then
            DataCompression.AddEntry(TempBlob.CreateInStream(), AttachmentFileName + PDFFileTypeTok);
    end;

    local procedure CreateAttachmentsBlob(
        DocumentSendingProfile: Record "Document Sending Profile";
        ReportUsage: Enum "Report Selection Usage";
        RecordVariant: Variant;
        DocNo: Code[20];
        DocName: Text[150];
        ToCust: Code[20];
        var AttachmentFileName: Text[250];
        var AttachmentFileExtension: Text): Codeunit "Temp Blob"
    var
        DataCompression: Codeunit "Data Compression";
        TempBlob: Codeunit "Temp Blob";
        CreateZip: Boolean;
    begin
        if GlobalTempBlobList.IsEmpty() then
            exit(TempBlob);

        // The extension of the outer attachment must be known before the attachment name is created
        CreateZip := not ((GlobalTempBlobList.Count() = 1) and (DocumentSendingProfile."E-Mail Attachment" = Enum::"Document Sending Profile Attachment Type"::"E-Document"));
        if CreateZip then
            AttachmentFileExtension := ZipFileTypeTok
        else
            AttachmentFileExtension := GlobalExtensionList.Get(1);

        AttachmentFileName := CreateAttachmentName(DocNo, DocName, ReportUsage, RecordVariant, AttachmentFileExtension);
        if not CreateZip then
            GlobalTempBlobList.Get(1, TempBlob)
        else begin
            CreateZipArchiveWithEDocAttachments(DataCompression, GlobalTempBlobList, AttachmentFileName);

            if DocumentSendingProfile."E-Mail Attachment" = Enum::"Document Sending Profile Attachment Type"::"PDF & E-Document" then
                AddPdfAttachmentToZipArchive(DataCompression, ReportUsage, RecordVariant, ToCust, AttachmentFileName);

            DataCompression.SaveZipArchive(TempBlob);
            DataCompression.CloseZipArchive();
        end;
        exit(TempBlob);
    end;

    local procedure CreateAttachmentName(PostedDocNo: Code[20]; EmailDocName: Text[250]; ReportUsage: Enum "Report Selection Usage"; RecordVariant: Variant; OuterFileExtension: Text): Text[250]
    var
        DefaultName: Text[250];
        AttachmentName: Text;
    begin
        DefaultName := CopyStr(StrSubstNo(EDocumentAttachmentNameTok, EmailDocName, PostedDocNo), 1, MaxStrLen(DefaultName));
        AttachmentName := DefaultName;

        OnCreateAttachmentNameOnBeforeNormalizeAttachmentName(RecordVariant, ReportUsage, PostedDocNo, EmailDocName, OuterFileExtension, AttachmentName);

        // Without a change by a subscriber the default name stays as it is, it can legitimately end with a document number like "INV.XML"
        if AttachmentName = DefaultName then
            exit(DefaultName);

        exit(NormalizeAttachmentName(AttachmentName, DefaultName, OuterFileExtension));
    end;

    local procedure NormalizeAttachmentName(AttachmentName: Text; DefaultName: Text[250]; OuterFileExtension: Text): Text[250]
    var
        FileManagement: Codeunit "File Management";
    begin
        // Remove invalid characters first, otherwise they can hide a trailing extension (for example "Name.xml/")
        AttachmentName := DelChr(FileManagement.GetSafeFileName(AttachmentName), '<>', ' ');
        AttachmentName := DelChr(RemoveTrailingExtension(AttachmentName, OuterFileExtension), '<>', ' ');

        // Leave room for the extension and the "_n" suffix of ZIP entries
        if (AttachmentName = '') or (StrLen(AttachmentName) > MaxStrLen(DefaultName) - 10) then
            exit(DefaultName);

        exit(CopyStr(AttachmentName, 1, MaxStrLen(DefaultName)));
    end;

    local procedure RemoveTrailingExtension(AttachmentName: Text; OuterFileExtension: Text): Text
    var
        FileExtension: Text;
    begin
        if EndsWithExtension(AttachmentName, OuterFileExtension) then
            exit(CopyStr(AttachmentName, 1, StrLen(AttachmentName) - StrLen(OuterFileExtension)));

        foreach FileExtension in GlobalExtensionList do
            if EndsWithExtension(AttachmentName, FileExtension) then
                exit(CopyStr(AttachmentName, 1, StrLen(AttachmentName) - StrLen(FileExtension)));

        exit(AttachmentName);
    end;

    local procedure EndsWithExtension(AttachmentName: Text; FileExtension: Text): Boolean
    begin
        if (FileExtension = '') or (StrLen(AttachmentName) < StrLen(FileExtension)) then
            exit(false);
        exit(LowerCase(CopyStr(AttachmentName, StrLen(AttachmentName) - StrLen(FileExtension) + 1)) = LowerCase(FileExtension));
    end;

    /// <summary>
    /// Raised when the file name of the e-mail attachment for an e-document is created.
    /// Subscribers can change the base name. The extension is not part of the name, it is appended afterwards.
    /// A name that is not changed is used as it is. A changed name is normalized after the event: characters that are
    /// invalid in file names are removed, the name is trimmed, a trailing extension is removed, and the default name is
    /// used if the result is empty or too long.
    /// </summary>
    /// <param name="RecordVariant">The posted document that is sent.</param>
    /// <param name="ReportUsage">Report selection usage of the document.</param>
    /// <param name="PostedDocNo">Document number.</param>
    /// <param name="EmailDocName">Document type text, for example "Sales Invoice".</param>
    /// <param name="OuterFileExtension">Extension that is appended to the name, including the dot. Informational, do not append it.</param>
    /// <param name="AttachmentName">Base name without extension. Defaults to the document type text followed by the document number.</param>
    [IntegrationEvent(false, false)]
    local procedure OnCreateAttachmentNameOnBeforeNormalizeAttachmentName(RecordVariant: Variant; ReportUsage: Enum "Report Selection Usage"; PostedDocNo: Code[20]; EmailDocName: Text[250]; OuterFileExtension: Text; var AttachmentName: Text)
    begin
    end;
}
