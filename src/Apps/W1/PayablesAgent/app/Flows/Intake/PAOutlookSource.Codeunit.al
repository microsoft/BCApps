// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Agent.PayablesAgent;

using System.Email;
using System.IO;
using System.Utilities;

codeunit 3319 "PA Outlook Source" implements "PA Source", "PA Source Stored Data", "PA Sender Review", "PA Source Configuration", "PA Source Retrieval", "PA Source Receipt"
{
    Access = Internal;
    InherentEntitlements = X;
    InherentPermissions = X;
    Permissions = tabledata "Email Inbox" = R, tabledata "PA Outlook Setup" = R;

    var
        InvalidLinkErr: Label 'The saved link must point to an Email Inbox record.';
        MissingEmailErr: Label 'This email is no longer available.';
        OpenRetainedPdfQst: Label 'This email is no longer available. Open the saved PDF for this work item instead?';
        MissingEmailLbl: Label 'The stored email is no longer available. Check Outlook and manually upload any outstanding invoices.';
        NoPdfLbl: Label 'No PDF attachment';
        TooLargeLbl: Label 'Attachment too large';
        TooLongLbl: Label 'PDF over 10 pages';
        PasswordLbl: Label 'The PDF requires a password.';
        DamagedLbl: Label 'The PDF is damaged.';
        TooManyLbl: Label 'This email contains %1 usable PDFs. The limit is %2. Split the files across emails and resend all files.', Comment = '%1 = number of usable PDFs, %2 = limit per email';
        ReadFailedErr: Label 'Could not read the complete PDF attachment %1.', Comment = '%1 = attachment name';
        ProcessedCategoryTok: Label 'Processed by Payables Agent', Locked = true;
        AccountRequiredErr: Label 'Select a Microsoft 365 email account before enabling this source.';
        ConsentRequiredErr: Label 'Confirm monitoring consent before enabling this source.';

    internal procedure VerifyLocation(var Settings: Record "PA Outlook Setup")
    var
        Helper: Codeunit "Email - Outlook API Helper";
    begin
        Settings.TestField("Email Account Id");
        Settings.TestField("Email Connector", "Email Connector"::"Microsoft 365");
        Settings."Inbox Folder Id" := Helper.GetInboxFolderId(Settings."Email Account Id");
    end;

    procedure OpenConfiguration(Source: Record "PA Source Setup")
    var
        Settings: Record "PA Outlook Setup";
    begin
        Source.CheckPageAccess();
        Source.CheckAdministrator();
        Source.TestField(Type, "PA Source Type"::Email);
        if not Settings.Get(Source.Id) then begin
            Settings.Init();
            Settings."Source Id" := Source.Id;
            Settings.Insert(true);
            Commit();
        end;
        Page.RunModal(Page::"PA Outlook Setup", Settings);
    end;

    procedure CheckReadyToEnable(Source: Record "PA Source Setup")
    var
        Settings: Record "PA Outlook Setup";
        ReviewRequiredErr: Label 'Choose a review policy before enabling this source.';
        PreviousInboxId: Text[2048];
    begin
        Source.TestField(Type, "PA Source Type"::Email);
        Source.TestField(Name);
        if Source."Review Policy" = "PA Email Review Policy"::Unset then
            Error(ReviewRequiredErr);
        Settings.ReadIsolation := IsolationLevel::ReadCommitted;
        if not Settings.Get(Source.Id) or IsNullGuid(Settings."Email Account Id") then
            Error(AccountRequiredErr);
        if not Settings."Monitoring Consent" then
            Error(ConsentRequiredErr);
        PreviousInboxId := Settings."Inbox Folder Id";
        VerifyLocation(Settings);
        if (PreviousInboxId <> Settings."Inbox Folder Id") or (Settings."Folder Kind" = "PA Folder Kind"::Unknown) then
            Settings.Modify(true);
    end;

    internal procedure HasBacklog(SourceId: Guid): Boolean
    var
        Source: Record "PA Source Setup";
        Settings: Record "PA Outlook Setup";
        TempFilters: Record "Email Retrieval Filters" temporary;
        Helper: Codeunit "Email - Outlook API Helper";
    begin
        Source.ReadIsolation := IsolationLevel::ReadCommitted;
        Source.Get(SourceId);
        Settings.ReadIsolation := IsolationLevel::ReadCommitted;
        Settings.Get(SourceId);
        SetFilters(TempFilters, Settings, Source."Start Date", 1);
        exit(Helper.HasMatchingEmails(Settings."Email Account Id", TempFilters));
    end;

    local procedure SetFilters(var TempFilters: Record "Email Retrieval Filters" temporary; Settings: Record "PA Outlook Setup"; StartDate: DateTime; Limit: Integer)
    begin
        TempFilters."Folder Id" := Settings."Folder Id";
        if TempFilters."Folder Id" = '' then
            TempFilters."Folder Id" := 'inbox';
        TempFilters."Earliest Email" := StartDate;
        TempFilters."Max No. of Emails" := Limit;
        TempFilters."Load Attachments" := true;
        TempFilters."Load Headers" := true;
        TempFilters."Unread Emails" := false;
        TempFilters."Category Filter Type" := TempFilters."Category Filter Type"::Exclude;
        TempFilters.AddCategoryFilter(ProcessedCategoryTok);
    end;

    procedure FindItems(Context: Codeunit "PA Find Items Context")
    var
        Settings: Record "PA Outlook Setup";
        TempFilters: Record "Email Retrieval Filters" temporary;
        Inbox: Record "Email Inbox";
        Email: Codeunit Email;
    begin
        GetMailbox(Context.GetSourceId(), Settings);
        SetFilters(TempFilters, Settings, Context.GetStartDate(), Context.GetRemainingItemLimit());
        Context.SetReadingMailbox(true);
        Email.RetrieveEmails(Settings."Email Account Id", Settings."Email Connector", Inbox, TempFilters);
        Context.SetReadingMailbox(false);
        if Inbox.FindSet() then
            repeat
                Inbox.TestField("External Message Id");
                Context.AddItem(Inbox."External Message Id", Inbox.RecordId());
                Context.SetMetadata(Inbox."Sender Address", Inbox."Sender Name", Inbox.Description, Inbox."Received DateTime", AttachmentCount(Inbox."Message Id"));
            until Inbox.Next() = 0;
    end;

    local procedure AttachmentCount(MessageId: Guid) Total: Integer
    var
        EmailMessage: Codeunit "Email Message";
    begin
        if not EmailMessage.Get(MessageId) then
            Error(MissingEmailErr);
        if EmailMessage.Attachments_First() then
            repeat
                Total += 1;
            until EmailMessage.Attachments_Next() = 0;
    end;

    procedure MarkReceived(Source: Record "PA Source Setup"; ItemId: Text[2048])
    var
        Settings: Record "PA Outlook Setup";
        Helper: Codeunit "Email - Outlook API Helper";
        Categories: List of [Text];
    begin
        GetMailbox(Source.Id, Settings);
        Categories.Add(ProcessedCategoryTok);
        Helper.ApplyEmailCategoryStrict(Settings."Email Account Id", ItemId, Categories);
    end;

    internal procedure MarkReadAfterConfirmation(SourceId: Guid; ItemId: Text[2048])
    var
        Settings: Record "PA Outlook Setup";
        Email: Codeunit Email;
    begin
        GetMailbox(SourceId, Settings);
        if Settings."Mark Email as Read" then
            Email.MarkAsRead(Settings."Email Account Id", Settings."Email Connector", ItemId);
    end;

    local procedure GetMailbox(SourceId: Guid; var Settings: Record "PA Outlook Setup")
    begin
        Settings.ReadIsolation := IsolationLevel::ReadCommitted;
        Settings.Get(SourceId);
        Settings.TestField("Email Account Id");
        Settings.TestField("Email Connector", "Email Connector"::"Microsoft 365");
        Settings.TestField("Monitoring Consent");
        if Settings."Folder Kind" = "PA Folder Kind"::Unknown then
            Error(AccountRequiredErr);
    end;

    procedure GetFolderKind(SourceId: Guid): Enum "PA Folder Kind"
    var
        OutlookSetup: Record "PA Outlook Setup";
    begin
        OutlookSetup.ReadIsolation := IsolationLevel::ReadCommitted;
        if OutlookSetup.Get(SourceId) then
            exit(OutlookSetup."Folder Kind");
        exit("PA Folder Kind"::Unknown);
    end;

    procedure GetSenderAuthentication(LinkedRecord: RecordId): Enum "PA Sender Authentication"
    var
        EmailMessage: Codeunit "Email Message";
        Header: Text;
    begin
        if LinkedRecord.TableNo() <> Database::"Email Inbox" then
            exit("PA Sender Authentication"::Unverified);
        if not GetOriginal(LinkedRecord, EmailMessage) then
            exit("PA Sender Authentication"::Unverified);
        if EmailMessage.GetHeader('X-MS-Exchange-Organization-AuthAs', Header) then
            if Header.Trim().ToLower() = 'internal' then
                exit("PA Sender Authentication"::"Internal");
        if EmailMessage.GetHeader('Authentication-Results', Header) then
            if Header.ToLower().Contains('compauth=pass') then
                exit("PA Sender Authentication"::VerifiedExternal);
        exit("PA Sender Authentication"::Unverified);
    end;

    procedure GetDocuments(Context: Codeunit "PA Get Documents Context")
    var
        TempFiles: Record "PA Source Result" temporary;
        EmailMessage: Codeunit "Email Message";
        Pdf: InStream;
        UsableCount: Integer;
    begin
        if not GetOriginal(Context.GetLinkedRecord(), EmailMessage) then begin
            Context.Reject(MissingEmailLbl);
            exit;
        end;

        if EmailMessage.Attachments_First() then
            repeat
                if IsPdf(EmailMessage.Attachments_GetContentType(), EmailMessage.Attachments_GetName()) then
                    ClassifyAttachment(EmailMessage, TempFiles, UsableCount);
            until EmailMessage.Attachments_Next() = 0;

        if UsableCount > MaxPdfs() then begin
            Context.Reject(StrSubstNo(TooManyLbl, UsableCount, MaxPdfs()));
            exit;
        end;
        if not TempFiles.FindSet() then begin
            Context.Reject(NoPdfLbl);
            exit;
        end;
        if UsableCount = 0 then begin
            Context.Reject(TempFiles."Rejection Reason");
            exit;
        end;

        repeat
            if TempFiles."Rejection Reason" <> '' then
                Context.RejectFile(TempFiles."File Name", TempFiles."Rejection Reason")
            else begin
                TempFiles.GetPdfStream(Pdf);
                Context.AddPdf(TempFiles."File Name", Pdf);
            end;
        until TempFiles.Next() = 0;
    end;

    procedure OpenOriginal(WorkItem: Codeunit "PA Work Item")
    var
        EmailMessage: Codeunit "Email Message";
        Presentation: Codeunit "PA Work Item Presentation";
    begin
        if not GetOriginal(WorkItem.GetLinkedRecord(), EmailMessage) then begin
            if not WorkItem.HasPdf() then
                Error(MissingEmailErr);
            if Confirm(OpenRetainedPdfQst, false) then
                Presentation.OpenSourcePdf(WorkItem);
            exit;
        end;
        Presentation.OpenSourceEmail(WorkItem);
    end;

    procedure DeleteStoredData(WorkItem: Codeunit "PA Work Item")
    var
        Inbox: Record "Email Inbox";
    begin
        if WorkItem.GetSourceType() <> "PA Source Type"::Email then
            Error(InvalidLinkErr);
        Inbox.ReadIsolation := IsolationLevel::UpdLock;
        if GetInbox(WorkItem.GetLinkedRecord(), Inbox) then
            Codeunit.Run(Codeunit::"PA Email Inbox Row Delete", Inbox);
    end;

    local procedure GetInbox(Link: RecordId; var Inbox: Record "Email Inbox"): Boolean
    begin
        if Link.TableNo() <> Database::"Email Inbox" then
            Error(InvalidLinkErr);
        exit(Inbox.Get(Link));
    end;

    local procedure GetOriginal(Link: RecordId; var EmailMessage: Codeunit "Email Message"): Boolean
    var
        Inbox: Record "Email Inbox";
    begin
        // Deleting the inbox row also deletes the message and its attachments.
        Inbox.ReadIsolation := IsolationLevel::RepeatableRead;
        if not GetInbox(Link, Inbox) then
            exit(false);
        Inbox.TestField("Message Id");
        exit(EmailMessage.Get(Inbox."Message Id"));
    end;

    local procedure IsPdf(ContentType: Text; FileName: Text): Boolean
    begin
        case ContentType.ToLower() of
            'application/pdf':
                exit(true);
            'application/octet-stream':
                exit(FileName.ToLower().EndsWith('.pdf'));
        end;
        exit(false);
    end;

    local procedure MaxPdfs(): Integer
    begin
        exit(10);
    end;

    local procedure ClassifyAttachment(EmailMessage: Codeunit "Email Message"; var TempFiles: Record "PA Source Result" temporary; var UsableCount: Integer)
    begin
        TempFiles.Init();
        TempFiles.Ordinal := TempFiles.Count() + 1;
        TempFiles."File Name" := EmailMessage.Attachments_GetName();
        TempFiles."Rejection Reason" := ReadPdf(EmailMessage, TempFiles);
        if TempFiles."Rejection Reason" = '' then
            UsableCount += 1
        else
            Clear(TempFiles.Content);

        // Continue counting, but release the buffered files once the whole email must be rejected.
        if UsableCount > MaxPdfs() then begin
            TempFiles.DeleteAll();
            exit;
        end;
        TempFiles.Insert();
    end;

    local procedure ReadPdf(EmailMessage: Codeunit "Email Message"; var TempFile: Record "PA Source Result" temporary): Text[250]
    var
        Content: InStream;
        Destination: OutStream;
        PageCount: Integer;
        MaxBytes: Integer;
    begin
        MaxBytes := 20 * 1024 * 1024;
        if EmailMessage.Attachments_GetLength() <= 0 then
            Error(ReadFailedErr, TempFile."File Name");
        if EmailMessage.Attachments_GetLength() > MaxBytes then
            exit(TooLargeLbl);
        EmailMessage.Attachments_GetContent(Content);
        if Content.Length() > MaxBytes then
            exit(TooLargeLbl);
        TempFile.Content.CreateOutStream(Destination);
        CopyStream(Destination, Content);
        if not TempFile.Content.HasValue() or (TempFile.Content.Length() <> EmailMessage.Attachments_GetLength()) then
            Error(ReadFailedErr, TempFile."File Name");

        TempFile.Content.CreateInStream(Content);
        ClearLastError();
        if not TryGetPageCount(Content, PageCount) then
            exit(ClassifyPdfError());
        if PageCount > 10 then
            exit(TooLongLbl);
        if PageCount < 1 then
            Error(ReadFailedErr, TempFile."File Name");
        exit('');
    end;

    [TryFunction]
    local procedure TryGetPageCount(Content: InStream; var PageCount: Integer)
    var
        PdfDocument: Codeunit "PDF Document";
    begin
        PageCount := PdfDocument.GetPdfPageCount(Content);
    end;

    local procedure ClassifyPdfError(): Text[250]
    var
        Handler: Codeunit "DotNet Exception Handler";
        Failure: Text;
    begin
        // The parser uses the same error code for password and format errors. Retry unknown failures.
        Failure := GetLastErrorText();
        if GetLastErrorCode() = 'DotNetInvoke:InvalidOperation' then begin
            Handler.Collect();
            case Handler.GetMessage() of
                'Invalid password':
                    exit(PasswordLbl);
                'Startxref not found', 'PDF header signature not found', 'Incorrect file header':
                    exit(DamagedLbl);
            end;
        end;
        Error(Failure);
    end;
}
