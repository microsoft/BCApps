// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.ExternalStorage.DocumentAttachments.Test;

using Microsoft.ExternalStorage.DocumentAttachments;
using Microsoft.Foundation.Attachment;
using Microsoft.Purchases.History;
using System.Environment;
using System.ExternalFileStorage;
using System.TestLibraries.ExternalFileStorage;
using System.TestLibraries.Upgrade;
using System.TestLibraries.Utilities;
using System.Text;
using System.Upgrade;
using System.Utilities;

codeunit 136820 "DA Ext. Storage Impl. Tests"
{
    Subtype = Test;
    TestPermissions = Disabled;
    Permissions = tabledata "Document Attachment" = rimd,
                  tabledata "Tenant Media" = rmd,
                  tabledata "DA External Storage Setup" = rimd,
                  tabledata "Error Message" = rd,
                  tabledata "Error Message Register" = rd;

    var
        Any: Codeunit Any;
        FileConnectorMock: Codeunit "File Connector Mock";
        FileScenarioMock: Codeunit "File Scenario Mock";
        Assert: Codeunit "Library Assert";
        ExpectedSyncSummary: Text;
        SyncToInternalStorage: Boolean;
        MoveAttachments: Boolean;
        SyncMaxRecordsToProcess: Integer;
        CannotRetrieveExternalFileErr: Label 'could not be retrieved from external storage', Locked = true;
        DialogErrorCodeTok: Label 'Dialog', Locked = true;
        FeatureDisabledErr: Label 'External storage is not enabled.', Locked = true;
        NoInternalContentErr: Label 'The attachment has no file content in internal storage.', Locked = true;
        AlreadyUploadedErr: Label 'The attachment already references a file in external storage.', Locked = true;
        NotStoredExternallyErr: Label 'The attachment is not stored in external storage.', Locked = true;
        NoFileAccountErr: Label 'No file account is assigned to the Document Attachments - External Storage file scenario.', Locked = true;
        RetirementFeatureDisabledErr: Label 'Enable External Storage before retiring an external reference.', Locked = true;
        HardSyncFailureErr: Label 'Simulated attachment persistence failure.', Locked = true;
        WorkerNotInitializedErr: Label 'The External Storage synchronization worker can only be run by the External Storage Sync report.', Locked = true;

    #region Successful Operations Tests

    [Test]
    [HandlerFunctions('SelectRootFolderHandler')]
    procedure RootFolderAssistEditSavesSelectedFolder()
    var
        DAExternalStorageSetup: Record "DA External Storage Setup";
        ExternalStorageSetup: TestPage "DA External Storage Setup";
    begin
        // [SCENARIO] Select a root folder on the first visit to setup.
        Initialize();
        SetupFileScenarioWithTestConnector();
        Commit();

        ExternalStorageSetup.OpenEdit();
        ExternalStorageSetup."Root Folder".AssistEdit();
        ExternalStorageSetup.Close();

        DAExternalStorageSetup.Get();
        Assert.AreEqual('Test Folder', DAExternalStorageSetup."Root Folder", 'Setup should persist the selected root folder.');
    end;

    [Test]
    [HandlerFunctions('ConfirmYesHandler')]
    procedure UploadSucceedsWithValidSetup()
    var
        DocumentAttachment: Record "Document Attachment";
        DAExternalStorageImpl: Codeunit "DA External Storage Impl.";
        Result: Boolean;
    begin
        // [SCENARIO] Upload should succeed when feature is enabled and document has content
        Initialize();
        SetupFileScenarioWithTestConnector();
        EnableFeature();

        // [GIVEN] A document attachment with content
        CreateDocumentAttachmentWithContent(DocumentAttachment);

        // [WHEN] Upload is attempted
        Result := DAExternalStorageImpl.UploadToExternalStorage(DocumentAttachment);

        // [THEN] Upload should succeed
        Assert.IsTrue(Result, 'Upload should succeed with valid setup');

        // [THEN] Document should be marked as stored externally
        DocumentAttachment.SetRecFilter();
        DocumentAttachment.FindFirst();
        Assert.IsTrue(DocumentAttachment."Stored Externally", 'Document should be marked as stored externally');
        Assert.AreNotEqual('', DocumentAttachment."External File Path", 'External file path should be set');
    end;

    [Test]
    [HandlerFunctions('ConfirmYesHandler')]
    procedure UploadMarksAttachmentAsStoredInternally()
    var
        DocumentAttachment: Record "Document Attachment";
        DAExternalStorageImpl: Codeunit "DA External Storage Impl.";
        Result: Boolean;
    begin
        // [SCENARIO 14873] Copying an attachment to external storage corrects a missing stored-internal flag
        Initialize();
        SetupFileScenarioWithTestConnector();
        EnableFeature();

        // [GIVEN] An attachment with internal content that is not marked as stored internally
        CreateDocumentAttachmentWithContent(DocumentAttachment);
        ClearStoredInternally(DocumentAttachment);

        // [WHEN] The attachment is copied to external storage
        Result := DAExternalStorageImpl.UploadToExternalStorage(DocumentAttachment);

        // [THEN] The attachment is marked as stored internally and externally
        Assert.IsTrue(Result, 'Upload should succeed');
        RefreshAttachment(DocumentAttachment);
        Assert.IsTrue(DocumentAttachment."Stored Internally", 'The attachment should be marked as stored internally');
        Assert.IsTrue(DocumentAttachment."Stored Externally", 'The attachment should be marked as stored externally');
    end;

    [Test]
    [HandlerFunctions('ConfirmYesHandler')]
    procedure UploadSetsCorrectMetadata()
    var
        DocumentAttachment: Record "Document Attachment";
        DAExternalStorageImpl: Codeunit "DA External Storage Impl.";
        EnvironmentHash: Text[32];
    begin
        // [SCENARIO] Upload should set all required metadata fields
        Initialize();
        SetupFileScenarioWithTestConnector();
        EnableFeature();

        // [GIVEN] A document attachment with content
        CreateDocumentAttachmentWithContent(DocumentAttachment);
        EnvironmentHash := DAExternalStorageImpl.GetCurrentEnvironmentHash();

        // [WHEN] Upload is performed
        DAExternalStorageImpl.UploadToExternalStorage(DocumentAttachment);

        // [THEN] All metadata fields should be set correctly
        DocumentAttachment.SetRecFilter();
        DocumentAttachment.FindFirst();
        Assert.IsTrue(DocumentAttachment."Stored Externally", 'Should be marked as externally stored');
        Assert.AreNotEqual(0DT, DocumentAttachment."External Upload Date", 'Upload date should be set');
        Assert.AreEqual(EnvironmentHash, DocumentAttachment."Source Environment Hash", 'Environment hash should match');
    end;

    [Test]
    [HandlerFunctions('ConfirmYesHandler')]
    procedure RetireUploadedExternalReferenceKeepsInternalContent()
    var
        DocumentAttachment: Record "Document Attachment";
        OriginalDocumentAttachment: Record "Document Attachment";
        DAExternalStorageImpl: Codeunit "DA External Storage Impl.";
        Result: Boolean;
    begin
        // [SCENARIO] Verified local retirement removes only external metadata and keeps both local and remote bytes.
        Initialize();
        SetupFileScenarioWithTestConnector();
        EnableFeatureWithDelete();

        // [GIVEN] A document that has been uploaded to external storage
        CreateDocumentAttachmentWithContent(DocumentAttachment);
        DAExternalStorageImpl.UploadToExternalStorage(DocumentAttachment);
        DocumentAttachment.SetRecFilter();
        DocumentAttachment.FindFirst();
        OriginalDocumentAttachment := DocumentAttachment;

        // [WHEN] Delete is attempted
        Result := DAExternalStorageImpl.DeleteFromExternalStorage(DocumentAttachment);

        Assert.IsTrue(Result, 'The legacy entry point must retire a verified local reference');
        VerifyExternalReferenceRetired(DocumentAttachment, OriginalDocumentAttachment);
    end;

    [Test]
    [HandlerFunctions('ConfirmYesHandler')]
    procedure DeleteFromInternalSucceedsAfterExternalUpload()
    var
        DocumentAttachment: Record "Document Attachment";
        DAExternalStorageImpl: Codeunit "DA External Storage Impl.";
        Result: Boolean;
    begin
        // [SCENARIO] Delete from internal should succeed after file is uploaded externally
        Initialize();
        SetupFileScenarioWithTestConnector();
        EnableFeature();

        // [GIVEN] A document that has been uploaded to external storage
        CreateDocumentAttachmentWithContent(DocumentAttachment);
        DAExternalStorageImpl.UploadToExternalStorage(DocumentAttachment);
        DocumentAttachment.SetRecFilter();
        DocumentAttachment.FindFirst();

        // [WHEN] Delete from internal is attempted
        Result := DAExternalStorageImpl.DeleteFromInternalStorage(DocumentAttachment);

        // [THEN] Delete should succeed
        Assert.IsTrue(Result, 'Delete from internal should succeed');

        // [THEN] Document should be marked as not stored internally
        DocumentAttachment.SetRecFilter();
        DocumentAttachment.FindFirst();
        Assert.IsFalse(DocumentAttachment."Stored Internally", 'Document should not be marked as stored internally');

        // [THEN] Document should still be marked as stored externally
        Assert.IsTrue(DocumentAttachment."Stored Externally", 'Document should still be marked as stored externally');
    end;

    [Test]
    [HandlerFunctions('ConfirmYesHandler')]
    procedure MultipleUploadsCreateUniqueFiles()
    var
        DocumentAttachment1: Record "Document Attachment";
        DocumentAttachment2: Record "Document Attachment";
        DAExternalStorageImpl: Codeunit "DA External Storage Impl.";
        Result1: Boolean;
        Result2: Boolean;
    begin
        // [SCENARIO] Multiple uploads should create unique file paths
        Initialize();
        SetupFileScenarioWithTestConnector();
        EnableFeature();

        // [GIVEN] Two document attachments with content
        CreateDocumentAttachmentWithContent(DocumentAttachment1);
        CreateDocumentAttachmentWithContent(DocumentAttachment2);

        // [WHEN] Both are uploaded
        Result1 := DAExternalStorageImpl.UploadToExternalStorage(DocumentAttachment1);
        Result2 := DAExternalStorageImpl.UploadToExternalStorage(DocumentAttachment2);

        // [THEN] Both uploads should succeed
        Assert.IsTrue(Result1, 'First upload should succeed');
        Assert.IsTrue(Result2, 'Second upload should succeed');

        // [THEN] Each document should have a unique path
        DocumentAttachment1.SetRecFilter();
        DocumentAttachment1.FindFirst();
        DocumentAttachment2.SetRecFilter();
        DocumentAttachment2.FindFirst();
        Assert.AreNotEqual(DocumentAttachment1."External File Path", DocumentAttachment2."External File Path",
            'Each document should have unique external path');
    end;

    #endregion

    #region Table Folder Tests

    [Test]
    procedure TableFoldersTrimPeriodsAfterTruncation()
    var
        DAExternalStorageImpl: Codeunit "DA External Storage Impl.";
        LongTableName: Text;
    begin
        Assert.AreEqual('Purch._Cr._Memo_Hdr',
            DAExternalStorageImpl.SanitizeTableNameFolder('Purch. Cr. Memo Hdr.', Database::"Purch. Cr. Memo Hdr."),
            'The posted purchase credit memo folder must not end in a period');
        Assert.AreEqual('Purch._Cr._Memo_Hdr',
            DAExternalStorageImpl.SanitizeTableNameFolder('Purch. Cr. Memo Hdr...', Database::"Purch. Cr. Memo Hdr."),
            'All trailing periods must be removed without removing internal periods');
        Assert.AreEqual('Document_Attachment',
            DAExternalStorageImpl.SanitizeTableNameFolder('Document Attachment', Database::"Document Attachment"),
            'Existing valid table folders must not change');
        Assert.AreEqual('Document_Attachment',
            DAExternalStorageImpl.SanitizeTableNameFolder('<Document>: "Attachment''/\|?*', Database::"Document Attachment"),
            'Existing reserved-character removal must be preserved');

        LongTableName := PadStr('Table', 98, 'x');
        Assert.AreEqual(LongTableName,
            DAExternalStorageImpl.SanitizeTableNameFolder(LongTableName + '..More', 124),
            'Trailing periods exposed by truncation must be removed');
        LongTableName := PadStr('Table', 100, 'x');
        Assert.AreEqual(LongTableName,
            DAExternalStorageImpl.SanitizeTableNameFolder(LongTableName + 'More', 124),
            'Valid table folders must remain limited to 100 characters');
        Assert.AreEqual('Table_124', DAExternalStorageImpl.SanitizeTableNameFolder('<>:"''/\|?*...', 124),
            'An empty normalized folder must fall back to the table ID');
        Assert.AreEqual('Table_124', DAExternalStorageImpl.SanitizeTableNameFolder('', 124),
            'An empty table name must fall back to the table ID');
    end;

    [Test]
    [HandlerFunctions('ConfirmYesHandler')]
    procedure PurchaseCreditMemoFolderRoundTrip()
    begin
        // [SCENARIO] Lookup, creation, upload and readback use the same normalized folder, with or without a root.
        Initialize();
        SetupFileScenarioWithTestConnector();
        EnableFeature();
        FileConnectorMock.SetStoreFileContent(true);

        VerifyTableFolderRoundTrip('');
        VerifyTableFolderRoundTrip('Attachments');
        VerifyTableFolderRoundTrip('Attachments/');
    end;

    [Test]
    [HandlerFunctions('ConfirmYesHandler')]
    procedure LegacyTableFolderReadbackAndMigration()
    var
        DocumentAttachment: Record "Document Attachment";
        DAExternalStorageImpl: Codeunit "DA External Storage Impl.";
        ExternalFileStorage: Codeunit "External File Storage";
        TempBlob: Codeunit "Temp Blob";
        InStream: InStream;
        OutStream: OutStream;
        OriginalContent: Text;
        OriginalPath: Text;
    begin
        // [SCENARIO] Saved paths remain readable as-is; explicit migration normalizes only the new destination.
        Initialize();
        SetupFileScenarioWithTestConnector();
        EnableFeature();
        FileConnectorMock.SetStoreFileContent(true);
        CreateDocumentAttachmentWithContent(DocumentAttachment);
        DocumentAttachment.Rename(Database::"Purch. Cr. Memo Hdr.", DocumentAttachment."No.",
            DocumentAttachment."Document Type", DocumentAttachment."Line No.", DocumentAttachment.ID);
        OriginalContent := GetAttachmentContent(DocumentAttachment);
        OriginalPath := 'previous-environment/Purch._Cr._Memo_Hdr./legacy.txt';

        TempBlob.CreateOutStream(OutStream);
        DocumentAttachment.ExportToStream(OutStream);
        TempBlob.CreateInStream(InStream);
        ExternalFileStorage.Initialize(Enum::"File Scenario"::"Doc. Attach. - External Storage");
        Assert.IsTrue(ExternalFileStorage.CreateFile(OriginalPath, InStream), 'The legacy file must exist in the mock');
        DocumentAttachment."Stored Externally" := true;
        DocumentAttachment."External File Path" := CopyStr(OriginalPath, 1, MaxStrLen(DocumentAttachment."External File Path"));
        DocumentAttachment."Source Environment Hash" := 'previous-environment';
        DocumentAttachment.Modify();
        RefreshAttachment(DocumentAttachment);

        Assert.IsTrue(DAExternalStorageImpl.DeleteFromInternalStorage(DocumentAttachment), 'Remove internal content before readback');
        Assert.IsTrue(DAExternalStorageImpl.DownloadFromExternalStorageToInternal(DocumentAttachment), 'Restore must use the saved legacy path');
        RefreshAttachment(DocumentAttachment);
        Assert.AreEqual(OriginalPath, DocumentAttachment."External File Path", 'Readback must not normalize the saved path');
        Assert.AreEqual(OriginalContent, GetAttachmentContent(DocumentAttachment), 'The legacy content must remain readable');

        Assert.IsTrue(DAExternalStorageImpl.MigrateFileToCurrentEnvironment(DocumentAttachment), 'Migration must read the old path');
        RefreshAttachment(DocumentAttachment);
        Assert.IsTrue(DocumentAttachment."External File Path".StartsWith(
            DAExternalStorageImpl.GetCurrentEnvironmentHash() + '/Purch._Cr._Memo_Hdr/'),
            'Migration must use the normalized destination folder');
        Assert.IsTrue(ExternalFileExists(OriginalPath), 'Migration must retain the original remote file');
        Assert.IsTrue(DAExternalStorageImpl.DeleteFromInternalStorage(DocumentAttachment), 'Remove internal content before migrated readback');
        Assert.IsTrue(DAExternalStorageImpl.DownloadFromExternalStorageToInternal(DocumentAttachment), 'The migrated file must be readable');
        Assert.AreEqual(OriginalContent, GetAttachmentContent(DocumentAttachment), 'Migration must preserve the content');
    end;

    #endregion

    #region File Name Migration Tests

    [Test]
    [HandlerFunctions('ConfirmYesHandler')]
    procedure InvalidFileNameCharactersRoundTrip()
    var
        InvalidCharacters: Text;
        InvalidCharacter: Char;
    begin
        // [SCENARIO] Invalid path characters, including a leading slash, do not change the attachment name or content.
        Initialize();
        SetupFileScenarioWithTestConnector();
        EnableFeature();
        FileConnectorMock.SetStoreFileContent(true);

        VerifyFileNameRoundTrip('Invoice Nov''25', 'pdf');
        InvalidCharacters := '"''<>/\|';
        foreach InvalidCharacter in InvalidCharacters do
            VerifyFileNameRoundTrip(Format(InvalidCharacter) + 'Invoice Nov25', 'pdf');
        VerifyFileNameRoundTrip('Invoice/Nov25', 'pdf');
        VerifyFileNameRoundTrip(InvalidCharacters, 'pdf');
    end;

    [Test]
    [HandlerFunctions('ConfirmYesHandler')]
    procedure InvalidFileExtensionCharactersRoundTrip()
    var
        InvalidCharacters: Text;
        InvalidCharacter: Char;
    begin
        // [SCENARIO] Only the external path is sanitized when an extension contains invalid characters.
        Initialize();
        SetupFileScenarioWithTestConnector();
        EnableFeature();
        FileConnectorMock.SetStoreFileContent(true);

        InvalidCharacters := '"''<>/\|';
        foreach InvalidCharacter in InvalidCharacters do
            VerifyFileNameRoundTrip('Invoice Nov25', 'p' + Format(InvalidCharacter) + 'df');
    end;

    [Test]
    [HandlerFunctions('ConfirmYesHandler')]
    procedure ValidFileNameRoundTrip()
    begin
        // [SCENARIO] Valid filename characters and the existing path layout remain unchanged.
        Initialize();
        SetupFileScenarioWithTestConnector();
        EnableFeature();
        FileConnectorMock.SetStoreFileContent(true);

        VerifyFileNameRoundTrip('Invoice Nov25 (final)_100%+v1', 'pdf');
        VerifyFileNameRoundTrip('Invoice #1 literal%2F (final)', 'pdf');
    end;

    [Test]
    [HandlerFunctions('ConfirmYesHandler')]
    procedure SanitizedFileNamesDoNotCollide()
    var
        FirstFilePath: Text;
        SecondFilePath: Text;
    begin
        // [SCENARIO] Names that sanitize to the same value retain distinct paths and round-trip independently.
        Initialize();
        SetupFileScenarioWithTestConnector();
        EnableFeature();
        FileConnectorMock.SetStoreFileContent(true);

        FirstFilePath := VerifyFileNameRoundTrip('Invoice Nov''25', 'pdf');
        SecondFilePath := VerifyFileNameRoundTrip('Invoice Nov25', 'pdf');

        Assert.AreNotEqual(FirstFilePath, SecondFilePath, 'Sanitized file names must not collide');
    end;

    [Test]
    [HandlerFunctions('ConfirmYesHandler')]
    procedure CompanyMigrationSanitizesFileName()
    var
        DocumentAttachment: Record "Document Attachment";
        DAExternalStorageImpl: Codeunit "DA External Storage Impl.";
        OriginalContent: Text;
        OriginalPath: Text;
    begin
        // [SCENARIO] Migration to the current environment also sanitizes the new path without renaming the attachment.
        Initialize();
        SetupFileScenarioWithTestConnector();
        EnableFeature();
        FileConnectorMock.SetStoreFileContent(true);
        CreateDocumentAttachmentWithContent(DocumentAttachment);
        OriginalContent := GetAttachmentContent(DocumentAttachment);
        Assert.IsTrue(DAExternalStorageImpl.UploadToExternalStorage(DocumentAttachment), 'Initial upload should succeed');
        OriginalPath := DocumentAttachment."External File Path";
        DocumentAttachment."File Name" := 'Invoice Nov''25';
        DocumentAttachment."Source Environment Hash" := 'previous-environment';
        DocumentAttachment.Modify();

        Assert.IsTrue(DAExternalStorageImpl.MigrateFileToCurrentEnvironment(DocumentAttachment), 'Company migration should succeed');

        RefreshAttachment(DocumentAttachment);
        Assert.AreNotEqual(OriginalPath, DocumentAttachment."External File Path", 'Migration should create a new path');
        Assert.IsTrue(DocumentAttachment."External File Path".Contains('/Invoice Nov25-'), 'The migrated path should be sanitized');
        Assert.AreEqual('Invoice Nov''25', DocumentAttachment."File Name", 'Migration must preserve the original name');
        Assert.IsTrue(DAExternalStorageImpl.DeleteFromInternalStorage(DocumentAttachment), 'Internal cleanup should succeed');
        Assert.IsTrue(DAExternalStorageImpl.DownloadFromExternalStorageToInternal(DocumentAttachment), 'The migrated file should be retrievable');
        Assert.AreEqual(OriginalContent, GetAttachmentContent(DocumentAttachment), 'Migration must preserve the file content');
    end;

    #endregion

    #region Storage Sync Report Tests

    [Test]
    [HandlerFunctions('ConfirmYesHandler,StorageSyncRequestPageHandler,SyncSummaryMessageHandler')]
    procedure SyncMovesInvalidFileNameRoundTrip()
    var
        DocumentAttachment: Record "Document Attachment";
        OriginalContent: Text;
    begin
        // [SCENARIO] Storage Sync can move an attachment with an unsafe name in both directions without renaming it.
        Initialize();
        SetupFileScenarioWithTestConnector();
        EnableFeature();
        FileConnectorMock.SetStoreFileContent(true);
        CreateNamedDocumentAttachment(DocumentAttachment, '/Invoice Nov''25', 'pdf');
        OriginalContent := GetAttachmentContent(DocumentAttachment);
        MoveAttachments := true;
        ExpectedSyncSummary := 'Processed 1 attachments successfully. 0 failed.';

        Commit();
        Report.Run(Report::"DA External Storage Sync");

        RefreshAttachment(DocumentAttachment);
        Assert.IsTrue(DocumentAttachment."Stored Externally", 'The attachment should be stored externally');
        Assert.IsFalse(DocumentAttachment."Stored Internally", 'Move should remove the internal copy');
        Assert.AreEqual('/Invoice Nov''25', DocumentAttachment."File Name", 'Upload must preserve the original name');
        Assert.AreEqual('pdf', DocumentAttachment."File Extension", 'Upload must preserve the original extension');

        SyncToInternalStorage := true;
        ExpectedSyncSummary := 'Processed 1 attachments successfully. 0 failed. Remote files for 1 attachment(s) were retained. 1 external reference(s) were retired locally; 0 retirement(s) were blocked.';
        Commit();
        Report.Run(Report::"DA External Storage Sync");

        RefreshAttachment(DocumentAttachment);
        Assert.IsTrue(DocumentAttachment."Stored Internally", 'The attachment should be restored internally');
        Assert.IsFalse(DocumentAttachment."Stored Externally", 'Move should retire only the local external reference');
        Assert.AreEqual('', FileConnectorMock.GetLastDeletedPath(), 'Move must retain the remote bytes');
        Assert.AreEqual('/Invoice Nov''25', DocumentAttachment."File Name", 'Download must preserve the original name');
        Assert.AreEqual('pdf', DocumentAttachment."File Extension", 'Download must preserve the original extension');
        Assert.AreEqual(OriginalContent, GetAttachmentContent(DocumentAttachment), 'Storage Sync must preserve the file content');
    end;

    [Test]
    [HandlerFunctions('ConfirmYesHandler,StorageSyncRequestPageHandler,SyncSummaryMessageHandler')]
    procedure SyncReportsUploadFailureWithFileName()
    var
        DocumentAttachment: Record "Document Attachment";
        ErrorMessages: TestPage "Error Messages";
    begin
        // [SCENARIO] A connector upload failure identifies the affected attachment and the actual error.
        Initialize();
        SetupFileScenarioWithTestConnector();
        EnableFeature();
        FileConnectorMock.SetStoreFileContent(true);
        FileConnectorMock.FailOnSend(true);
        CreateNamedDocumentAttachment(DocumentAttachment, 'Invoice Nov''25', 'pdf');
        ExpectedSyncSummary := 'Processed 0 attachments successfully. 1 failed.';
        ErrorMessages.Trap();

        Commit();
        Report.Run(Report::"DA External Storage Sync");

        Assert.IsTrue(ErrorMessages.First(), 'The failed attachment should be listed');
        Assert.IsTrue(StrPos(ErrorMessages.Description.Value, 'Invoice Nov''25.pdf') > 0, 'The error should identify the original filename');
        Assert.IsTrue(StrPos(ErrorMessages.Description.Value, 'Failed to create file.') > 0, 'The connector error should be reported');
        Assert.IsFalse(ErrorMessages.Next(), 'Only the failed attachment should be listed');
        ErrorMessages.Close();
        RefreshAttachment(DocumentAttachment);
        Assert.IsFalse(DocumentAttachment."Stored Externally", 'A failed upload must not mark the attachment as externally stored');
        Assert.IsTrue(DocumentAttachment."Document Reference ID".HasValue(), 'A failed upload must retain the internal content');
    end;

    [Test]
    [HandlerFunctions('ConfirmYesHandler,StorageSyncRequestPageHandler,SyncSummaryMessageHandler')]
    procedure SyncReportsDownloadFailureWithFileName()
    var
        DocumentAttachment: Record "Document Attachment";
        ErrorMessages: TestPage "Error Messages";
    begin
        // [SCENARIO] A connector download failure is reported with the attachment name rather than only a failed count.
        Initialize();
        SetupFileScenarioWithTestConnector();
        EnableFeature();
        CreateExternallyStoredOnlyDocument(DocumentAttachment);
        FileConnectorMock.SetFailOnGetFile(true);
        SyncToInternalStorage := true;
        ExpectedSyncSummary := 'Processed 0 attachments successfully. 1 failed.';
        ErrorMessages.Trap();

        Commit();
        Report.Run(Report::"DA External Storage Sync");

        Assert.IsTrue(ErrorMessages.First(), 'The failed attachment should be listed');
        Assert.IsTrue(StrPos(ErrorMessages.Description.Value, 'TestFile.txt') > 0, 'The error should identify the attachment');
        Assert.IsTrue(StrPos(ErrorMessages.Description.Value, 'Failed to get file.') > 0, 'The connector error should be reported');
        ErrorMessages.Close();
    end;

    [Test]
    [HandlerFunctions('ConfirmYesHandler,StorageSyncRequestPageHandler,SyncSummaryMessageHandler')]
    procedure SyncReportsAllFailedAttachments()
    var
        FirstAttachment: Record "Document Attachment";
        SecondAttachment: Record "Document Attachment";
        ErrorMessages: TestPage "Error Messages";
        ReportedErrors: Text;
        FailureCount: Integer;
    begin
        // [SCENARIO] Every failed attachment is diagnosed, even when the storage error includes customer-specific paths.
        Initialize();
        SetupFileScenarioWithTestConnector();
        EnableFeature();
        CreateExternallyStoredOnlyDocument(FirstAttachment);
        FirstAttachment."File Name" := 'First customer invoice';
        FirstAttachment."External File Path" := 'customer-one/Invoice Nov''25.pdf';
        FirstAttachment.Modify();
        CreateExternallyStoredOnlyDocument(SecondAttachment);
        SecondAttachment."File Name" := 'Second customer invoice';
        SecondAttachment."External File Path" := 'customer-two/Invoice Dec''25.pdf';
        SecondAttachment.Modify();
        SyncToInternalStorage := true;
        ExpectedSyncSummary := 'Processed 0 attachments successfully. 2 failed.';
        ErrorMessages.Trap();

        Commit();
        Report.Run(Report::"DA External Storage Sync");

        Assert.IsTrue(ErrorMessages.First(), 'The failed attachments should be listed');
        repeat
            FailureCount += 1;
            ReportedErrors += ErrorMessages.Description.Value;
        until not ErrorMessages.Next();
        ErrorMessages.Close();
        Assert.AreEqual(2, FailureCount, 'Each failed attachment should be diagnosed exactly once');
        Assert.IsTrue(ReportedErrors.Contains('First customer invoice.txt'), 'The first attachment should be identified to the user');
        Assert.IsTrue(ReportedErrors.Contains('Second customer invoice.txt'), 'The second attachment should be identified to the user');
        Assert.IsTrue(ReportedErrors.Contains(FirstAttachment."External File Path"), 'The user should retain the detailed first error');
        Assert.IsTrue(ReportedErrors.Contains(SecondAttachment."External File Path"), 'The user should retain the detailed second error');
    end;

    [Test]
    [HandlerFunctions('ConfirmYesHandler,StorageSyncRequestPageHandler,SyncSummaryMessageHandler')]
    procedure SyncContinuesWithoutReusingPreviousError()
    var
        FailedAttachment: Record "Document Attachment";
        SuccessfulAttachment: Record "Document Attachment";
        ErrorMessages: TestPage "Error Messages";
        PreviousFailureErr: Label 'Previous unrelated failure', Locked = true;
    begin
        // [SCENARIO] A failure without a platform error is explained, does not reuse a stale error, and does not stop other attachments.
        Initialize();
        SetupFileScenarioWithTestConnector();
        EnableFeature();
        CreateNamedDocumentAttachment(FailedAttachment, 'Missing content', 'pdf');
        Clear(FailedAttachment."Document Reference ID");
        FailedAttachment.Modify();
        CreateDocumentAttachmentWithContent(SuccessfulAttachment);
        ExpectedSyncSummary := 'Processed 1 attachments successfully. 1 failed.';
        ErrorMessages.Trap();
        Commit();
        asserterror Error(PreviousFailureErr);
        Assert.ExpectedError(PreviousFailureErr);

        Report.Run(Report::"DA External Storage Sync");

        Assert.IsTrue(ErrorMessages.First(), 'The failed attachment should be listed');
        Assert.IsTrue(StrPos(ErrorMessages.Description.Value, 'Missing content.pdf') > 0, 'The error should identify the attachment');
        Assert.IsTrue(StrPos(ErrorMessages.Description.Value, 'could not be copied') > 0, 'The failed operation should be explained');
        Assert.IsTrue(StrPos(ErrorMessages.Description.Value, NoInternalContentErr) > 0, 'The specific reason should be reported');
        Assert.AreEqual(0, StrPos(ErrorMessages.Description.Value, PreviousFailureErr), 'A stale error must not be reported');
        Assert.IsFalse(ErrorMessages.Next(), 'Successful attachments must not be listed as failures');
        ErrorMessages.Close();
        RefreshAttachment(SuccessfulAttachment);
        Assert.IsTrue(SuccessfulAttachment."Stored Externally", 'Other attachments should still be processed');
    end;

    [Test]
    [HandlerFunctions('ConfirmYesHandler,StorageSyncRequestPageHandler,SyncSummaryMessageHandler')]
    procedure SyncReportsMoveCleanupFailure()
    var
        DocumentAttachment: Record "Document Attachment";
        DAExternalStorageSetup: Record "DA External Storage Setup";
        DAExternalStorageImpl: Codeunit "DA External Storage Impl.";
        ErrorMessages: TestPage "Error Messages";
    begin
        // [SCENARIO] A successful copy with failed source cleanup is reported without discarding either copy.
        Initialize();
        SetupFileScenarioWithTestConnector();
        EnableFeature();
        FileConnectorMock.SetStoreFileContent(true);
        CreateNamedDocumentAttachment(DocumentAttachment, 'Invoice Nov25', 'pdf');
        Assert.IsTrue(DAExternalStorageImpl.UploadToExternalStorage(DocumentAttachment), 'Upload should succeed');
        Assert.IsTrue(DAExternalStorageImpl.DeleteFromInternalStorage(DocumentAttachment), 'Internal cleanup should succeed');
        DAExternalStorageSetup.Get();
        DAExternalStorageSetup.Enabled := false;
        DAExternalStorageSetup.Modify();
        SyncToInternalStorage := true;
        MoveAttachments := true;
        ExpectedSyncSummary := 'Processed 1 attachments successfully. 0 failed. Remote files for 1 attachment(s) were retained. 0 external reference(s) were retired locally; 1 retirement(s) were blocked.';
        ErrorMessages.Trap();

        Commit();
        Report.Run(Report::"DA External Storage Sync");

        Assert.IsTrue(ErrorMessages.First(), 'The failed cleanup should be listed');
        Assert.IsTrue(StrPos(ErrorMessages.Description.Value, 'Invoice Nov25.pdf') > 0, 'The error should identify the attachment');
        Assert.IsTrue(StrPos(ErrorMessages.Description.Value, 'local external reference could not be retired') > 0, 'The local retirement refusal should be explained');
        Assert.IsTrue(StrPos(ErrorMessages.Description.Value, RetirementFeatureDisabledErr) > 0, 'The specific refusal reason should be reported');
        ErrorMessages.Close();
        RefreshAttachment(DocumentAttachment);
        Assert.IsTrue(DocumentAttachment."Stored Internally", 'The restored content should be retained');
        Assert.IsTrue(DocumentAttachment."Stored Externally", 'The external reference should be retained when cleanup fails');
    end;

    [Test]
    [HandlerFunctions('ConfirmYesHandler,StorageSyncRequestPageHandler,SyncSummaryMessageHandler')]
    procedure SyncReportsUnassignedFileAccount()
    var
        DocumentAttachment: Record "Document Attachment";
        ErrorMessageRegister: Record "Error Message Register";
        ErrorMessages: TestPage "Error Messages";
    begin
        // [SCENARIO] An interactive run explains a missing file account and also records the failure in the Error Message Register.
        Initialize();
        EnableFeatureOnly();
        ErrorMessageRegister.DeleteAll(true);
        CreateNamedDocumentAttachment(DocumentAttachment, 'Invoice Nov25', 'pdf');
        ExpectedSyncSummary := 'Processed 0 attachments successfully. 1 failed.';
        ErrorMessages.Trap();

        Commit();
        Report.Run(Report::"DA External Storage Sync");

        Assert.IsTrue(ErrorMessages.First(), 'The failed attachment should be listed');
        Assert.IsTrue(StrPos(ErrorMessages.Description.Value, 'Invoice Nov25.pdf') > 0, 'The error should identify the attachment');
        Assert.IsTrue(StrPos(ErrorMessages.Description.Value, NoFileAccountErr) > 0, 'The missing file account should be reported');
        ErrorMessages.Close();
        Assert.IsTrue(ErrorMessageRegister.FindFirst(), 'Interactive failures should also be registered');
        VerifyRegisteredFailure(ErrorMessageRegister.ID, DocumentAttachment, 'Invoice Nov25.pdf', NoFileAccountErr);
    end;

    [Test]
    [HandlerFunctions('ConfirmYesHandler')]
    procedure SyncInBackgroundRegistersEveryFailure()
    var
        MissingContentAttachment: Record "Document Attachment";
        LinkedAttachment: Record "Document Attachment";
        SuccessfulAttachment: Record "Document Attachment";
        ErrorMessageRegister: Record "Error Message Register";
        DAExternalStorageSync: Report "DA External Storage Sync";
    begin
        // [SCENARIO] Without a user interface, the run completes, processes every attachment, and registers every failure with its reason.
        Initialize();
        SetupFileScenarioWithTestConnector();
        EnableFeature();
        ErrorMessageRegister.DeleteAll(true);

        // [GIVEN] Two attachments that fail for different reasons and one that can be uploaded
        CreateNamedDocumentAttachment(MissingContentAttachment, 'Missing content', 'pdf');
        Clear(MissingContentAttachment."Document Reference ID");
        MissingContentAttachment.Modify();
        CreateNamedDocumentAttachment(LinkedAttachment, 'Already linked', 'pdf');
        LinkedAttachment."External File Path" := 'existing/path.pdf';
        LinkedAttachment.Modify();
        CreateDocumentAttachmentWithContent(SuccessfulAttachment);

        // [WHEN] The report runs as it does from the job queue (no message, page, or error handler is expected)
        Commit();
        DAExternalStorageSync.SetHideDialog(true);
        DAExternalStorageSync.UseRequestPage(false);
        DAExternalStorageSync.Run();

        // [THEN] A single register records both failures
        Assert.AreEqual(1, ErrorMessageRegister.Count(), 'The run should create one Error Message Register entry');
        ErrorMessageRegister.FindFirst();
        ErrorMessageRegister.CalcFields(Errors);
        Assert.AreEqual(2, ErrorMessageRegister.Errors, 'Every failed attachment should be registered');
        Assert.AreEqual('External Storage Synchronization: 2 of 3 attachments failed.', ErrorMessageRegister."Message", 'The register should summarize the run');
        VerifyRegisteredFailure(ErrorMessageRegister.ID, MissingContentAttachment, 'Missing content.pdf', NoInternalContentErr);
        VerifyRegisteredFailure(ErrorMessageRegister.ID, LinkedAttachment, 'Already linked.pdf', AlreadyUploadedErr);

        // [THEN] The failures did not stop the remaining attachment from being processed
        RefreshAttachment(SuccessfulAttachment);
        Assert.IsTrue(SuccessfulAttachment."Stored Externally", 'Other attachments should still be processed');
    end;

    [Test]
    [HandlerFunctions('ConfirmYesHandler')]
    procedure SyncInBackgroundRegistersHardFailureAndContinues()
    var
        FailedAttachment: Record "Document Attachment";
        SuccessfulAttachment: Record "Document Attachment";
        ErrorMessageRegister: Record "Error Message Register";
        DAExternalStorageSync: Report "DA External Storage Sync";
        HardErrorSubscriber: Codeunit "DA Ext. Storage Hard Error";
        FailedExternalFilePath: Text;
    begin
        // [SCENARIO] A runtime error while processing one attachment is registered and does not stop the remaining attachments.
        Initialize();
        SetupFileScenarioWithTestConnector();
        EnableFeature();
        FileConnectorMock.SetStoreFileContent(true);
        ErrorMessageRegister.DeleteAll(true);

        CreateNamedDocumentAttachment(FailedAttachment, 'Hard failure', 'pdf');
        CreateNamedDocumentAttachment(SuccessfulAttachment, 'Still processed', 'pdf');
        HardErrorSubscriber.FailOnModify(FailedAttachment, HardSyncFailureErr);
        BindSubscription(HardErrorSubscriber);

        Commit();
        DAExternalStorageSync.SetHideDialog(true);
        DAExternalStorageSync.UseRequestPage(false);
        DAExternalStorageSync.Run();
        UnbindSubscription(HardErrorSubscriber);

        Assert.AreEqual(1, ErrorMessageRegister.Count(), 'The run should create one Error Message Register entry');
        ErrorMessageRegister.FindFirst();
        ErrorMessageRegister.CalcFields(Errors);
        Assert.AreEqual(1, ErrorMessageRegister.Errors, 'The hard failure should be registered');
        VerifyRegisteredFailure(ErrorMessageRegister.ID, FailedAttachment, 'Hard failure.pdf', HardSyncFailureErr);

        RefreshAttachment(FailedAttachment);
        Assert.IsFalse(FailedAttachment."Stored Externally", 'The failed attachment state should be rolled back');
        Assert.IsTrue(FailedAttachment."Document Reference ID".HasValue(), 'The failed upload must retain the internal content');
        Assert.AreEqual('', FileConnectorMock.GetLastDeletedPath(), 'A failed upload must not delete through a mutable storage account');
        FailedExternalFilePath := GetRetainedUploadPath(ErrorMessageRegister.ID, FailedAttachment);
        Assert.IsTrue(ExternalFileExists(FailedExternalFilePath), 'The uncertain external file should be retained');
        RefreshAttachment(SuccessfulAttachment);
        Assert.IsTrue(SuccessfulAttachment."Stored Externally", 'Other attachments should still be processed');
        Assert.AreNotEqual(FailedExternalFilePath, SuccessfulAttachment."External File Path", 'The successful attachment should use a different external file');
        Assert.IsTrue(ExternalFileExists(SuccessfulAttachment."External File Path"), 'The successful attachment external file should remain in external storage');
    end;

    [Test]
    procedure SyncWorkerErrorsWhenRunWithoutInitializedStep()
    var
        DocumentAttachment: Record "Document Attachment";
    begin
        // [SCENARIO] The isolated synchronization worker cannot be run without internal report initialization.
        Initialize();
        CreateDocumentAttachmentWithContent(DocumentAttachment);

        asserterror Codeunit.Run(Codeunit::"DA Ext. Storage Sync Worker", DocumentAttachment);

        // ErrorType::Internal sends the developer invariant to telemetry and replaces the error text with a generic platform error.
        Assert.ExpectedErrorCode(DialogErrorCodeTok);
        Assert.IsFalse(GetLastErrorText(true).Contains(WorkerNotInitializedErr), 'The internal invariant should be replaced by the generic platform error');
    end;

    [Test]
    [HandlerFunctions('ConfirmYesHandler,StorageSyncRequestPageHandler,SyncSummaryMessageHandler')]
    procedure SyncRespectsLimitAndResumesWithoutReupload()
    var
        FirstAttachment: Record "Document Attachment";
        SecondAttachment: Record "Document Attachment";
        OriginalExternalFilePath: Text;
    begin
        // [SCENARIO] A capped run persists its upload, and the next run processes only the remaining attachment.
        Initialize();
        SetupFileScenarioWithTestConnector();
        EnableFeature();
        FileConnectorMock.SetStoreFileContent(true);
        CreateNamedDocumentAttachment(FirstAttachment, 'First attachment', 'pdf');
        CreateNamedDocumentAttachment(SecondAttachment, 'Second attachment', 'pdf');
        SyncMaxRecordsToProcess := 1;
        ExpectedSyncSummary := 'Processed 1 attachments successfully. 0 failed.';

        Commit();
        Report.Run(Report::"DA External Storage Sync");

        RefreshAttachment(FirstAttachment);
        RefreshAttachment(SecondAttachment);
        Assert.AreNotEqual(FirstAttachment."Stored Externally", SecondAttachment."Stored Externally", 'Exactly one upload should be committed within the record limit');
        if not FirstAttachment."Stored Externally" then
            FirstAttachment := SecondAttachment;
        OriginalExternalFilePath := FirstAttachment."External File Path";

        Report.Run(Report::"DA External Storage Sync");

        RefreshAttachment(FirstAttachment);
        RefreshAttachment(SecondAttachment);
        Assert.AreEqual(0, CountAttachmentsPendingUpload(), 'The next run should process the remaining attachment');
        Assert.AreEqual(OriginalExternalFilePath, FirstAttachment."External File Path", 'A completed upload must not be repeated');
        Assert.IsTrue(ExternalFileExists(OriginalExternalFilePath), 'The first external file should be preserved');
    end;

    #endregion

    #region Local Reference Retirement Worker Tests

    [Test]
    [HandlerFunctions('ConfirmYesHandler')]
    procedure SyncWorkerRetiresRestoredReferenceWithoutRemoteDelete()
    var
        DocumentAttachment: Record "Document Attachment";
        DAExternalStorageImpl: Codeunit "DA External Storage Impl.";
        SyncWorker: Codeunit "DA Ext. Storage Sync Worker";
        ExternalFilePath: Text;
        OriginalContent: Text;
        WorkerStep: Option Upload,Download,DeleteInternal,RetireExternalReference;
    begin
        Initialize();
        SetupFileScenarioWithTestConnector();
        EnableFeature();
        FileConnectorMock.SetStoreFileContent(true);
        CreateNamedDocumentAttachment(DocumentAttachment, 'Local retirement', 'pdf');
        OriginalContent := GetAttachmentContent(DocumentAttachment);
        Assert.IsTrue(DAExternalStorageImpl.UploadToExternalStorage(DocumentAttachment), 'Upload should succeed');
        ExternalFilePath := DocumentAttachment."External File Path";
        FileConnectorMock.SetFailOnGetFile(true);
        FileConnectorMock.FailOnSend(true);
        Commit();

        SyncWorker.SetStep(WorkerStep::RetireExternalReference);
        Assert.IsTrue(SyncWorker.Run(DocumentAttachment), 'Local retirement should not raise a runtime error');
        Assert.IsTrue(SyncWorker.GetResult(), 'Verified internal content should allow local reference retirement');

        RefreshAttachment(DocumentAttachment);
        Assert.IsFalse(DocumentAttachment."Stored Externally", 'Only the local external reference should be retired');
        Assert.IsTrue(DocumentAttachment."Stored Internally", 'Internal content must remain available');
        Assert.AreEqual(OriginalContent, GetAttachmentContent(DocumentAttachment), 'The original internal bytes should remain');
        Assert.AreEqual('', FileConnectorMock.GetLastDeletedPath(), 'The worker must not call external DeleteFile');
        Assert.AreEqual(0, FileConnectorMock.GetFileExistsCallCount(), 'Retirement must not query the external file');
        Assert.IsTrue(ExternalFileExists(ExternalFilePath), 'Remote bytes must remain after local retirement');
    end;

    [Test]
    [HandlerFunctions('ConfirmYesHandler')]
    procedure SyncWorkerBlocksExternalOnlyReferenceRetirement()
    var
        DocumentAttachment: Record "Document Attachment";
        DAExternalStorageImpl: Codeunit "DA External Storage Impl.";
        SyncWorker: Codeunit "DA Ext. Storage Sync Worker";
        ExternalFilePath: Text;
        FailureReason: Text;
        WorkerStep: Option Upload,Download,DeleteInternal,RetireExternalReference;
    begin
        Initialize();
        SetupFileScenarioWithTestConnector();
        EnableFeature();
        CreateExternallyStoredOnlyDocument(DocumentAttachment);
        ExternalFilePath := DocumentAttachment."External File Path";
        FileConnectorMock.SetFailOnGetFile(true);
        Commit();

        SyncWorker.SetStep(WorkerStep::RetireExternalReference);
        Assert.IsTrue(SyncWorker.Run(DocumentAttachment), 'A blocked retirement should return a diagnostic');
        Assert.IsFalse(SyncWorker.GetResult(), 'External-only content must not lose its reference');
        Assert.AreNotEqual('', SyncWorker.GetFailureReason(), 'The blocked retirement must explain why');
        Assert.IsFalse(DAExternalStorageImpl.DeleteFromExternalStorage(DocumentAttachment, FailureReason), 'The diagnostic compatibility overload must not bypass the content guard');
        Assert.AreNotEqual('', FailureReason, 'The compatibility overload should explain the blocked retirement');
        Assert.IsFalse(DAExternalStorageImpl.DeleteFromExternalStorage(DocumentAttachment), 'The original compatibility entry point must not bypass the content guard');

        RefreshAttachment(DocumentAttachment);
        Assert.AreEqual(ExternalFilePath, DocumentAttachment."External File Path", 'The external reference must remain');
        Assert.IsTrue(DocumentAttachment."Stored Externally", 'The external-only attachment must remain accessible');
        Assert.AreEqual('', FileConnectorMock.GetLastDeletedPath(), 'Blocked retirement must not call external DeleteFile');
        Assert.AreEqual(0, FileConnectorMock.GetFileExistsCallCount(), 'Blocked retirement must not query external storage');
    end;

    [Test]
    [HandlerFunctions('ConfirmYesHandler')]
    procedure SyncWorkerBlocksStaleReferenceRetirement()
    var
        DocumentAttachment: Record "Document Attachment";
        StaleAttachment: Record "Document Attachment";
        DAExternalStorageImpl: Codeunit "DA External Storage Impl.";
        SyncWorker: Codeunit "DA Ext. Storage Sync Worker";
        ExternalFilePath: Text;
        FailureReason: Text;
        WorkerStep: Option Upload,Download,DeleteInternal,RetireExternalReference;
    begin
        Initialize();
        SetupFileScenarioWithTestConnector();
        EnableFeature();
        CreateDocumentAttachmentWithContent(DocumentAttachment);
        Assert.IsTrue(DAExternalStorageImpl.UploadToExternalStorage(DocumentAttachment), 'Upload should succeed');
        ExternalFilePath := DocumentAttachment."External File Path";
        StaleAttachment := DocumentAttachment;
        Clear(DocumentAttachment."Document Reference ID");
        DocumentAttachment."Stored Internally" := false;
        DocumentAttachment.Modify();
        FileConnectorMock.SetFailOnGetFile(true);
        Commit();

        SyncWorker.SetStep(WorkerStep::RetireExternalReference);
        Assert.IsTrue(SyncWorker.Run(StaleAttachment), 'A stale retirement should return a diagnostic');
        Assert.IsFalse(SyncWorker.GetResult(), 'A stale snapshot must not authorize retirement');
        Assert.AreNotEqual('', SyncWorker.GetFailureReason(), 'The stale retirement must explain why');
        Assert.IsFalse(DAExternalStorageImpl.DeleteFromExternalStorage(StaleAttachment, FailureReason), 'The diagnostic overload must reject the stale snapshot');
        Assert.AreNotEqual('', FailureReason, 'The diagnostic overload must explain the stale snapshot');
        Assert.IsFalse(DAExternalStorageImpl.DeleteFromExternalStorage(StaleAttachment), 'The original overload must reject the stale snapshot');

        RefreshAttachment(DocumentAttachment);
        Assert.AreEqual(ExternalFilePath, DocumentAttachment."External File Path", 'The current external reference must remain');
        Assert.IsTrue(DocumentAttachment."Stored Externally", 'The current external-only state must remain');
        Assert.AreEqual('', FileConnectorMock.GetLastDeletedPath(), 'Stale retirement must not call external DeleteFile');
        Assert.AreEqual(0, FileConnectorMock.GetFileExistsCallCount(), 'Stale retirement must not query external storage');
    end;

    #endregion

    #region Failure Condition Tests

    [Test]
    procedure UploadFailsWhenFeatureDisabled()
    var
        DAExternalStorageSetup: Record "DA External Storage Setup";
        DocumentAttachment: Record "Document Attachment";
        DAExternalStorageImpl: Codeunit "DA External Storage Impl.";
        FailureReason: Text;
        Result: Boolean;
    begin
        // [SCENARIO] Upload should fail when feature is disabled
        Initialize();

        // [GIVEN] Feature is disabled
        if DAExternalStorageSetup.Get() then
            DAExternalStorageSetup.Delete();

        // [GIVEN] A document attachment with content
        CreateDocumentAttachmentWithContent(DocumentAttachment);

        // [WHEN] Upload is attempted
        Result := DAExternalStorageImpl.UploadToExternalStorage(DocumentAttachment, FailureReason);

        // [THEN] Upload should fail and explain why
        Assert.IsFalse(Result, 'Upload should fail when feature is disabled');
        Assert.AreEqual(FeatureDisabledErr, FailureReason, 'The disabled feature should be reported');
    end;

    [Test]
    [HandlerFunctions('ConfirmYesHandler')]
    procedure UploadFailsForAlreadyUploadedDocument()
    var
        DocumentAttachment: Record "Document Attachment";
        DAExternalStorageImpl: Codeunit "DA External Storage Impl.";
        FailureReason: Text;
        Result: Boolean;
    begin
        // [SCENARIO] Upload should fail for already uploaded document
        Initialize();
        SetupFileScenarioWithTestConnector();
        EnableFeature();

        // [GIVEN] A document attachment already uploaded
        CreateDocumentAttachmentWithContent(DocumentAttachment);
        DocumentAttachment."External File Path" := 'existing/path.txt';
        DocumentAttachment.Modify();

        // [WHEN] Upload is attempted again
        Result := DAExternalStorageImpl.UploadToExternalStorage(DocumentAttachment, FailureReason);

        // [THEN] Upload should fail and explain why
        Assert.IsFalse(Result, 'Upload should fail for already uploaded document');
        Assert.AreEqual(AlreadyUploadedErr, FailureReason, 'The existing external reference should be reported');
    end;

    [Test]
    [HandlerFunctions('ConfirmYesHandler')]
    procedure UploadFailsWhenNoFileScenarioConfigured()
    var
        DocumentAttachment: Record "Document Attachment";
        DAExternalStorageImpl: Codeunit "DA External Storage Impl.";
        FailureReason: Text;
        Result: Boolean;
    begin
        // [SCENARIO] Upload should fail when no file scenario is configured
        Initialize();
        EnableFeatureOnly();

        // [GIVEN] No file scenario is configured (Initialize already clears all mappings)

        // [GIVEN] A document attachment with content
        CreateDocumentAttachmentWithContent(DocumentAttachment);

        // [WHEN] Upload is attempted
        Result := DAExternalStorageImpl.UploadToExternalStorage(DocumentAttachment, FailureReason);

        // [THEN] Upload should fail and explain why
        Assert.IsFalse(Result, 'Upload should fail when no file scenario is configured');
        Assert.AreEqual(NoFileAccountErr, FailureReason, 'The missing file account should be reported');
    end;

    [Test]
    procedure DeleteFailsWhenFeatureDisabled()
    var
        DAExternalStorageSetup: Record "DA External Storage Setup";
        DocumentAttachment: Record "Document Attachment";
        DAExternalStorageImpl: Codeunit "DA External Storage Impl.";
        FailureReason: Text;
        Result: Boolean;
    begin
        // [SCENARIO] Delete should fail when feature is disabled
        Initialize();

        // [GIVEN] Feature is disabled
        if DAExternalStorageSetup.Get() then
            DAExternalStorageSetup.Delete();

        // [GIVEN] A document attachment marked as externally stored
        CreateExternallyStoredDocument(DocumentAttachment);

        // [WHEN] Delete is attempted
        Result := DAExternalStorageImpl.DeleteFromExternalStorage(DocumentAttachment, FailureReason);

        // [THEN] Delete should fail and explain why
        Assert.IsFalse(Result, 'Delete should fail when feature is disabled');
        Assert.AreEqual(RetirementFeatureDisabledErr, FailureReason, 'The disabled retirement feature should be reported');
    end;

    [Test]
    [HandlerFunctions('ConfirmYesHandler')]
    procedure CopiedReferenceWithInternalContentCanRetireLocally()
    var
        DocumentAttachment: Record "Document Attachment";
        DAExternalStorageImpl: Codeunit "DA External Storage Impl.";
        FailureReason: Text;
        Result: Boolean;
    begin
        // [SCENARIO] Copy protection prevents physical deletion, not safe local retirement with actual internal bytes.
        Initialize();
        SetupFileScenarioWithTestConnector();
        EnableFeatureWithDelete();

        // [GIVEN] A document attachment with Skip Delete On Copy
        CreateExternallyStoredDocument(DocumentAttachment);
        DocumentAttachment."Skip Delete On Copy" := true;
        DocumentAttachment.Modify();
        Assert.AreNotEqual('', GetInternalAttachmentBytes(DocumentAttachment), 'The fixture must contain actual nonempty internal bytes before retirement');

        // [WHEN] Delete is attempted
        Result := DAExternalStorageImpl.DeleteFromExternalStorage(DocumentAttachment, FailureReason);

        Assert.IsTrue(Result, 'A copied reference with confirmed internal bytes can retire locally. Failure reason: ' + FailureReason);
        Assert.AreEqual('', FailureReason, 'Successful local retirement should have no refusal reason');

        // [THEN] Only local external metadata is retired.
        DocumentAttachment.SetRecFilter();
        DocumentAttachment.FindFirst();
        Assert.IsFalse(DocumentAttachment."Stored Externally", 'Retire only local external metadata');
        Assert.IsFalse(DocumentAttachment."Skip Delete On Copy", 'Retirement must clear stale copy metadata');
        Assert.IsTrue(DocumentAttachment."Document Reference ID".HasValue(), 'Copied internal content must remain');
        Assert.AreEqual('', FileConnectorMock.GetLastDeletedPath(), 'Copy retirement must not send a remote DELETE');
    end;

    [Test]
    procedure DeleteFromInternalStorageSucceeds()
    var
        DocumentAttachment: Record "Document Attachment";
        DAExternalStorageImpl: Codeunit "DA External Storage Impl.";
        Result: Boolean;
    begin
        // [SCENARIO] Delete from internal storage should succeed for externally stored docs
        Initialize();

        // [GIVEN] A document attachment with content and marked as externally stored
        CreateDocumentAttachmentWithContent(DocumentAttachment);
        DocumentAttachment."Stored Externally" := true;
        DocumentAttachment.Modify();

        // [WHEN] Delete from internal is attempted
        Result := DAExternalStorageImpl.DeleteFromInternalStorage(DocumentAttachment);

        // [THEN] Delete should succeed
        Assert.IsTrue(Result, 'Delete from internal should succeed');

        // [THEN] Document should be marked as not stored internally
        DocumentAttachment.SetRecFilter();
        DocumentAttachment.FindFirst();
        Assert.IsFalse(DocumentAttachment."Stored Internally", 'Document should not be marked as stored internally');
    end;

    [Test]
    procedure DeleteFromInternalFailsForNonExternalDocument()
    var
        DocumentAttachment: Record "Document Attachment";
        DAExternalStorageImpl: Codeunit "DA External Storage Impl.";
        FailureReason: Text;
        Result: Boolean;
    begin
        // [SCENARIO] Delete from internal should fail for non-external document
        Initialize();

        // [GIVEN] A document attachment not stored externally
        CreateDocumentAttachmentWithContent(DocumentAttachment);

        // [WHEN] Delete from internal is attempted
        Result := DAExternalStorageImpl.DeleteFromInternalStorage(DocumentAttachment, FailureReason);

        // [THEN] Delete should fail and explain why
        Assert.IsFalse(Result, 'Delete from internal should fail for non-external document');
        Assert.AreEqual(NotStoredExternallyErr, FailureReason, 'The missing external copy should be reported');
    end;

    #endregion

    #region OnAfterDelete Subscriber Tests

    [Test]
    [HandlerFunctions('ConfirmYesHandler')]
    procedure RecordDeleteRetainsLoneExternalFile()
    var
        DocumentAttachment: Record "Document Attachment";
        DAExternalStorageImpl: Codeunit "DA External Storage Impl.";
        ExternalFilePath: Text;
    begin
        // [SCENARIO] Even a lone external file is retained when its attachment row is deleted.
        Initialize();
        SetupFileScenarioWithTestConnector();
        EnableFeatureWithDelete();

        // [GIVEN] A document attachment that has been uploaded to external storage
        CreateDocumentAttachmentWithContent(DocumentAttachment);
        DAExternalStorageImpl.UploadToExternalStorage(DocumentAttachment);
        DocumentAttachment.SetRecFilter();
        DocumentAttachment.FindFirst();
        ExternalFilePath := DocumentAttachment."External File Path";
        Assert.AreNotEqual('', ExternalFilePath, 'Precondition: upload should set the External File Path');

        // [WHEN] The Document Attachment row is deleted (fires OnAfterDeleteEvent)
        DocumentAttachment.Delete(true);

        Assert.IsTrue(DocumentAttachment.IsEmpty(), 'The attachment row must still be deleted');
        Assert.AreEqual('', FileConnectorMock.GetLastDeletedPath(), 'Lone external files must also be retained');
    end;

    [Test]
    [HandlerFunctions('ConfirmYesHandler')]
    procedure RecordDeleteKeepsBlobWhenSkipDeleteOnCopyIsSet()
    var
        DocumentAttachment: Record "Document Attachment";
        DAExternalStorageImpl: Codeunit "DA External Storage Impl.";
        ExternalFilePath: Text;
    begin
        // [SCENARIO] When the row was created by an attachment copy, the blob is shared with the source
        // and must NOT be deleted when the copy is removed.
        Initialize();
        SetupFileScenarioWithTestConnector();
        EnableFeatureWithDelete();

        // [GIVEN] An externally-stored attachment flagged as a copy
        CreateDocumentAttachmentWithContent(DocumentAttachment);
        DAExternalStorageImpl.UploadToExternalStorage(DocumentAttachment);
        DocumentAttachment.SetRecFilter();
        DocumentAttachment.FindFirst();
        DocumentAttachment."Skip Delete On Copy" := true;
        DocumentAttachment.Modify();
        ExternalFilePath := DocumentAttachment."External File Path";

        // [WHEN] The row is deleted
        DocumentAttachment.Delete(true);

        // [THEN] The subscriber must NOT invoke DeleteFile for this path
        Assert.AreNotEqual(ExternalFilePath, FileConnectorMock.GetLastDeletedPath(),
            'External connector DeleteFile should not be invoked when Skip Delete On Copy is set');
    end;

    [Test]
    [HandlerFunctions('ConfirmYesHandler')]
    procedure RecordDeleteKeepsBlobWhenFileIsFromAnotherEnvironment()
    var
        DocumentAttachment: Record "Document Attachment";
        DAExternalStorageImpl: Codeunit "DA External Storage Impl.";
        ExternalFilePath: Text;
    begin
        // [SCENARIO] Files owned by another environment or company must not be deleted
        // when the local attachment row is removed - the owning environment is responsible
        // for the blob's lifecycle.
        Initialize();
        SetupFileScenarioWithTestConnector();
        EnableFeatureWithDelete();

        // [GIVEN] An externally-stored attachment carrying a foreign source environment hash
        CreateDocumentAttachmentWithContent(DocumentAttachment);
        DAExternalStorageImpl.UploadToExternalStorage(DocumentAttachment);
        DocumentAttachment.SetRecFilter();
        DocumentAttachment.FindFirst();
        DocumentAttachment."Source Environment Hash" := 'DIFFERENTHASH123';
        DocumentAttachment.Modify();
        ExternalFilePath := DocumentAttachment."External File Path";

        // [WHEN] The row is deleted
        DocumentAttachment.Delete(true);

        // [THEN] The subscriber must NOT invoke DeleteFile for this path
        Assert.AreNotEqual(ExternalFilePath, FileConnectorMock.GetLastDeletedPath(),
            'External connector DeleteFile should not be invoked when the file belongs to another environment or company');
    end;

    [Test]
    [HandlerFunctions('ConfirmYesHandler')]
    procedure RecordDeleteKeepsBlobWhenDeleteFromExternalStorageDisabled()
    var
        DocumentAttachment: Record "Document Attachment";
        DAExternalStorageImpl: Codeunit "DA External Storage Impl.";
        ExternalFilePath: Text;
    begin
        // [SCENARIO] When the user opted out of automatic deletion, the blob must stay even if the row is deleted.
        Initialize();
        SetupFileScenarioWithTestConnector();
        EnableFeature(); // "Delete from External Storage" = false

        // [GIVEN] An uploaded externally-stored attachment
        CreateDocumentAttachmentWithContent(DocumentAttachment);
        DAExternalStorageImpl.UploadToExternalStorage(DocumentAttachment);
        DocumentAttachment.SetRecFilter();
        DocumentAttachment.FindFirst();
        ExternalFilePath := DocumentAttachment."External File Path";

        // [WHEN] The row is deleted
        DocumentAttachment.Delete(true);

        // [THEN] The subscriber must NOT invoke DeleteFile when the feature setting opts out
        Assert.AreNotEqual(ExternalFilePath, FileConnectorMock.GetLastDeletedPath(),
            'External connector DeleteFile should not be invoked when Delete from External Storage is disabled');
    end;

    #endregion

    #region MIME Type Tests

    [Test]
    procedure FileExtensionToContentMimeTypeReturnsPdfForPdf()
    var
        DocumentAttachment: Record "Document Attachment";
        DAExternalStorageImpl: Codeunit "DA External Storage Impl.";
        ContentType: Text[100];
    begin
        // [SCENARIO] Should return correct MIME type for PDF
        Initialize();

        // [GIVEN] A document attachment with PDF extension
        DocumentAttachment.Init();
        DocumentAttachment."File Extension" := 'pdf';

        // [WHEN] Content type is requested
        DAExternalStorageImpl.FileExtensionToContentMimeType(DocumentAttachment, ContentType);

        // [THEN] Should return PDF MIME type
        Assert.AreEqual('application/pdf', ContentType, 'Should return PDF MIME type');
    end;

    [Test]
    procedure FileExtensionToContentMimeTypeReturnsJpegForJpg()
    var
        DocumentAttachment: Record "Document Attachment";
        DAExternalStorageImpl: Codeunit "DA External Storage Impl.";
        ContentType: Text[100];
    begin
        // [SCENARIO] Should return correct MIME type for JPG
        Initialize();

        // [GIVEN] A document attachment with JPG extension
        DocumentAttachment.Init();
        DocumentAttachment."File Extension" := 'jpg';

        // [WHEN] Content type is requested
        DAExternalStorageImpl.FileExtensionToContentMimeType(DocumentAttachment, ContentType);

        // [THEN] Should return JPEG MIME type
        Assert.AreEqual('image/jpeg', ContentType, 'Should return JPEG MIME type');
    end;

    [Test]
    procedure FileExtensionToContentMimeTypeReturnsOctetStreamForUnknown()
    var
        DocumentAttachment: Record "Document Attachment";
        DAExternalStorageImpl: Codeunit "DA External Storage Impl.";
        ContentType: Text[100];
    begin
        // [SCENARIO] Should return octet-stream for unknown extensions
        Initialize();

        // [GIVEN] A document attachment with unknown extension
        DocumentAttachment.Init();
        DocumentAttachment."File Extension" := 'xyz123';

        // [WHEN] Content type is requested
        DAExternalStorageImpl.FileExtensionToContentMimeType(DocumentAttachment, ContentType);

        // [THEN] Should return octet-stream
        Assert.AreEqual('application/octet-stream', ContentType, 'Should return octet-stream for unknown extension');
    end;

    [Test]
    procedure FileExtensionToContentMimeTypeReturnsDocxMimeType()
    var
        DocumentAttachment: Record "Document Attachment";
        DAExternalStorageImpl: Codeunit "DA External Storage Impl.";
        ContentType: Text[100];
    begin
        // [SCENARIO] Should return correct MIME type for DOCX
        Initialize();

        // [GIVEN] A document attachment with DOCX extension
        DocumentAttachment.Init();
        DocumentAttachment."File Extension" := 'docx';

        // [WHEN] Content type is requested
        DAExternalStorageImpl.FileExtensionToContentMimeType(DocumentAttachment, ContentType);

        // [THEN] Should return DOCX MIME type
        Assert.AreEqual('application/vnd.openxmlformats-officedocument.wordprocessingml.document', ContentType,
            'Should return DOCX MIME type');
    end;

    [Test]
    procedure FileExtensionToContentMimeTypeReturnsXlsxMimeType()
    var
        DocumentAttachment: Record "Document Attachment";
        DAExternalStorageImpl: Codeunit "DA External Storage Impl.";
        ContentType: Text[100];
    begin
        // [SCENARIO] Should return correct MIME type for XLSX
        Initialize();

        // [GIVEN] A document attachment with XLSX extension
        DocumentAttachment.Init();
        DocumentAttachment."File Extension" := 'xlsx';

        // [WHEN] Content type is requested
        DAExternalStorageImpl.FileExtensionToContentMimeType(DocumentAttachment, ContentType);

        // [THEN] Should return XLSX MIME type
        Assert.AreEqual('application/vnd.openxmlformats-officedocument.spreadsheetml.sheet', ContentType,
            'Should return XLSX MIME type');
    end;

    #endregion

    #region Environment Hash Tests

    [Test]
    procedure GetCurrentEnvironmentHashReturnsConsistentValue()
    var
        DAExternalStorageImpl: Codeunit "DA External Storage Impl.";
        Hash1: Text[32];
        Hash2: Text[32];
    begin
        // [SCENARIO] Environment hash should be consistent
        Initialize();

        // [WHEN] Hash is generated twice
        Hash1 := DAExternalStorageImpl.GetCurrentEnvironmentHash();
        Hash2 := DAExternalStorageImpl.GetCurrentEnvironmentHash();

        // [THEN] Both hashes should be equal
        Assert.AreEqual(Hash1, Hash2, 'Environment hash should be consistent');

        // [THEN] Hash should not be empty
        Assert.AreNotEqual('', Hash1, 'Hash should not be empty');
    end;

    [Test]
    procedure IsFileFromAnotherEnvironmentReturnsFalseForCurrentEnvironment()
    var
        DocumentAttachment: Record "Document Attachment";
        DAExternalStorageImpl: Codeunit "DA External Storage Impl.";
        Result: Boolean;
    begin
        // [SCENARIO] Should return false for files from current environment
        Initialize();

        // [GIVEN] A document with current environment hash
        CreateDocumentAttachmentWithContent(DocumentAttachment);
        DocumentAttachment."Source Environment Hash" := DAExternalStorageImpl.GetCurrentEnvironmentHash();
        DocumentAttachment.Modify();

        // [WHEN] Checking if from another environment
        Result := DAExternalStorageImpl.IsFileFromAnotherEnvironmentOrCompany(DocumentAttachment);

        // [THEN] Should return false
        Assert.IsFalse(Result, 'Should return false for current environment');
    end;

    [Test]
    procedure IsFileFromAnotherEnvironmentReturnsTrueForDifferentEnvironment()
    var
        DocumentAttachment: Record "Document Attachment";
        DAExternalStorageImpl: Codeunit "DA External Storage Impl.";
        Result: Boolean;
    begin
        // [SCENARIO] Should return true for files from different environment
        Initialize();

        // [GIVEN] A document with different environment hash
        CreateDocumentAttachmentWithContent(DocumentAttachment);
        DocumentAttachment."Source Environment Hash" := 'DIFFERENTHASH123';
        DocumentAttachment.Modify();

        // [WHEN] Checking if from another environment
        Result := DAExternalStorageImpl.IsFileFromAnotherEnvironmentOrCompany(DocumentAttachment);

        // [THEN] Should return true
        Assert.IsTrue(Result, 'Should return true for different environment');
    end;

    [Test]
    procedure IsFileFromAnotherEnvironmentReturnsFalseForEmptyHash()
    var
        DocumentAttachment: Record "Document Attachment";
        DAExternalStorageImpl: Codeunit "DA External Storage Impl.";
        Result: Boolean;
    begin
        // [SCENARIO] Should return false when source hash is empty
        Initialize();

        // [GIVEN] A document without source environment hash
        CreateDocumentAttachmentWithContent(DocumentAttachment);
        DocumentAttachment."Source Environment Hash" := '';
        DocumentAttachment.Modify();

        // [WHEN] Checking if from another environment
        Result := DAExternalStorageImpl.IsFileFromAnotherEnvironmentOrCompany(DocumentAttachment);

        // [THEN] Should return false (assumes current environment)
        Assert.IsFalse(Result, 'Should return false when hash is empty');
    end;

    #endregion

    #region External File Status Tests

    [Test]
    procedure IsFileUploadedExternallyAndDeletedInternallyChecksAllConditions()
    var
        DocumentAttachment: Record "Document Attachment";
        DAExternalStorageImpl: Codeunit "DA External Storage Impl.";
        Result: Boolean;
    begin
        // [SCENARIO] Should correctly identify externally stored and internally deleted files
        Initialize();

        // [GIVEN] A document that is externally stored but not internally stored
        CreateExternallyStoredOnlyDocument(DocumentAttachment);

        // [WHEN] Checking if uploaded externally and deleted internally
        Result := DAExternalStorageImpl.IsFileUploadedToExternalStorageAndDeletedInternally(DocumentAttachment);

        // [THEN] Should return true
        Assert.IsTrue(Result, 'Should return true for externally stored and internally deleted file');
    end;

    [Test]
    procedure HasContentUsesExternalStorageMetadataWithFileAccount()
    var
        DocumentAttachment: Record "Document Attachment";
    begin
        // [SCENARIO] Checking attachment content should not contact external storage
        Initialize();
        SetupFileScenarioWithTestConnector();

        // [GIVEN] An externally stored attachment with a configured file account
        CreateExternallyStoredOnlyDocument(DocumentAttachment);

        // [WHEN] Checking if the attachment has content
        // [THEN] The external storage metadata indicates content is available
        Assert.IsTrue(DocumentAttachment.HasContent(), 'Externally stored attachment should report content from its metadata');
        Assert.AreEqual(0, FileConnectorMock.GetFileExistsCallCount(), 'Checking content should not call the external file connector');
    end;

    [Test]
    procedure HasContentUsesExternalStorageMetadataWithoutFileAccount()
    var
        DocumentAttachment: Record "Document Attachment";
    begin
        // [SCENARIO] External attachment metadata remains available when the file account mapping is missing
        Initialize();

        // [GIVEN] An externally stored attachment without a configured file account
        CreateExternallyStoredOnlyDocument(DocumentAttachment);

        // [WHEN] Checking if the attachment has content
        // [THEN] The external storage metadata indicates content is available
        Assert.IsTrue(DocumentAttachment.HasContent(), 'Externally stored attachment should report content without a file account mapping');
    end;

    [Test]
    procedure HasContentUsesInternalStorageWithoutExternalCall()
    var
        DocumentAttachment: Record "Document Attachment";
    begin
        // [SCENARIO] Internally stored attachments continue to use the document reference
        Initialize();
        SetupFileScenarioWithTestConnector();

        // [GIVEN] An internally stored attachment
        CreateDocumentAttachmentWithContent(DocumentAttachment);

        // [WHEN] Checking if the attachment has content
        // [THEN] The internal content is available without calling external storage
        Assert.IsTrue(DocumentAttachment.HasContent(), 'Internally stored attachment should report content from its document reference');
        Assert.AreEqual(0, FileConnectorMock.GetFileExistsCallCount(), 'Internal content checks should not call the external file connector');
    end;

    [Test]
    procedure ExportToStreamErrorsWhenExternalFileCannotBeRetrieved()
    var
        DocumentAttachment: Record "Document Attachment";
        TempBlob: Codeunit "Temp Blob";
        AttachmentOutStream: OutStream;
    begin
        // [SCENARIO] Exporting an unavailable external attachment surfaces an error
        Initialize();
        SetupFileScenarioWithTestConnector();
        FileConnectorMock.SetFailOnGetFile(true);

        // [GIVEN] An externally stored attachment that the connector cannot retrieve
        CreateExternallyStoredOnlyDocument(DocumentAttachment);
        TempBlob.CreateOutStream(AttachmentOutStream);

        // [WHEN] Exporting the attachment to a stream
        asserterror DocumentAttachment.ExportToStream(AttachmentOutStream);

        // [THEN] The retrieval failure is surfaced
        Assert.ExpectedErrorCode(DialogErrorCodeTok);
        Assert.ExpectedError(CannotRetrieveExternalFileErr);
    end;

    [Test]
    procedure GetAsTempBlobErrorsWhenExternalFileCannotBeRetrieved()
    var
        DocumentAttachment: Record "Document Attachment";
        TempBlob: Codeunit "Temp Blob";
    begin
        // [SCENARIO] Previewing an unavailable external attachment surfaces an error
        Initialize();
        SetupFileScenarioWithTestConnector();
        FileConnectorMock.SetFailOnGetFile(true);

        // [GIVEN] An externally stored attachment that the connector cannot retrieve
        CreateExternallyStoredOnlyDocument(DocumentAttachment);

        // [WHEN] Loading the attachment into a temporary blob
        asserterror DocumentAttachment.GetAsTempBlob(TempBlob);

        // [THEN] The retrieval failure is surfaced
        Assert.ExpectedErrorCode(DialogErrorCodeTok);
        Assert.ExpectedError(CannotRetrieveExternalFileErr);
    end;

    [Test]
    procedure GetAsTempBlobErrorsWithoutFileAccount()
    var
        DocumentAttachment: Record "Document Attachment";
        TempBlob: Codeunit "Temp Blob";
    begin
        // [SCENARIO] Previewing an external attachment without a file account mapping surfaces an error
        Initialize();

        // [GIVEN] An externally stored attachment without a configured file account
        CreateExternallyStoredOnlyDocument(DocumentAttachment);

        // [WHEN] Loading the attachment into a temporary blob
        asserterror DocumentAttachment.GetAsTempBlob(TempBlob);

        // [THEN] The missing configuration is surfaced
        Assert.ExpectedErrorCode(DialogErrorCodeTok);
        Assert.ExpectedError(CannotRetrieveExternalFileErr);
    end;

    [Test]
    procedure ExportToStreamErrorsWithoutFileAccount()
    var
        DocumentAttachment: Record "Document Attachment";
        TempBlob: Codeunit "Temp Blob";
        AttachmentOutStream: OutStream;
    begin
        // [SCENARIO] Exporting an external attachment without a file account mapping surfaces an error
        Initialize();

        // [GIVEN] An externally stored attachment without a configured file account
        CreateExternallyStoredOnlyDocument(DocumentAttachment);
        TempBlob.CreateOutStream(AttachmentOutStream);

        // [WHEN] Exporting the attachment to a stream
        asserterror DocumentAttachment.ExportToStream(AttachmentOutStream);

        // [THEN] The missing configuration is surfaced
        Assert.ExpectedErrorCode(DialogErrorCodeTok);
        Assert.ExpectedError(CannotRetrieveExternalFileErr);
    end;

    [Test]
    procedure IsFileUploadedExternallyReturnsFalseWhenStoredInternally()
    var
        DocumentAttachment: Record "Document Attachment";
        DAExternalStorageImpl: Codeunit "DA External Storage Impl.";
        Result: Boolean;
    begin
        // [SCENARIO] Should return false when file is still stored internally
        Initialize();

        // [GIVEN] A document that is externally stored AND internally stored
        CreateDocumentAttachmentWithContent(DocumentAttachment);
        DocumentAttachment."Stored Externally" := true;
        DocumentAttachment."External File Path" := 'test/path/file.txt';
        DocumentAttachment.Modify();

        // [WHEN] Checking if uploaded externally and deleted internally
        Result := DAExternalStorageImpl.IsFileUploadedToExternalStorageAndDeletedInternally(DocumentAttachment);

        // [THEN] Should return false (still has internal copy)
        Assert.IsFalse(Result, 'Should return false when file is still stored internally');
    end;

    #endregion

    #region Shared Tenant Media Tests

    [Test]
    procedure DeleteFromInternalKeepsMediaSharedWithCopiedAttachment()
    var
        DocumentAttachment: Record "Document Attachment";
        CopiedDocumentAttachment: Record "Document Attachment";
        TenantMedia: Record "Tenant Media";
        DAExternalStorageImpl: Codeunit "DA External Storage Impl.";
        SharedMediaId: Guid;
    begin
        // [SCENARIO] Deleting an attachment from internal storage must not remove the Tenant Media
        // while a copied attachment still references it.
        Initialize();

        // [GIVEN] An attachment with content that has been copied to another document
        CreateDocumentAttachmentWithContent(DocumentAttachment);
        SharedMediaId := DocumentAttachment."Document Reference ID".MediaId();
        CreateCopyOfDocumentAttachment(DocumentAttachment, CopiedDocumentAttachment);

        // [GIVEN] The original attachment is stored externally
        DocumentAttachment."Stored Externally" := true;
        DocumentAttachment.Modify();

        // [WHEN] The original is deleted from internal storage
        Assert.IsTrue(DAExternalStorageImpl.DeleteFromInternalStorage(DocumentAttachment), 'Delete from internal should succeed');

        // [THEN] The shared Tenant Media is kept
        Assert.IsTrue(TenantMedia.Get(SharedMediaId), 'Shared Tenant Media should not be deleted');

        // [THEN] The copied attachment still has its content
        RefreshAttachment(CopiedDocumentAttachment);
        Assert.IsTrue(CopiedDocumentAttachment."Document Reference ID".HasValue(), 'Copied attachment should still have content');

        // [THEN] The original has released its own reference
        RefreshAttachment(DocumentAttachment);
        Assert.IsFalse(DocumentAttachment."Document Reference ID".HasValue(), 'Original attachment should have released its media reference');
        Assert.IsFalse(DocumentAttachment."Stored Internally", 'Original should not be marked as stored internally');
    end;

    [Test]
    procedure DeleteFromInternalRemovesMediaWhenNotShared()
    var
        DocumentAttachment: Record "Document Attachment";
        TenantMedia: Record "Tenant Media";
        DAExternalStorageImpl: Codeunit "DA External Storage Impl.";
        MediaId: Guid;
    begin
        // [SCENARIO] Database space is still reclaimed when the attachment is the only owner
        Initialize();

        // [GIVEN] An attachment with content that is not shared and is stored externally
        CreateDocumentAttachmentWithContent(DocumentAttachment);
        MediaId := DocumentAttachment."Document Reference ID".MediaId();
        DocumentAttachment."Stored Externally" := true;
        DocumentAttachment.Modify();

        // [WHEN] It is deleted from internal storage
        Assert.IsTrue(DAExternalStorageImpl.DeleteFromInternalStorage(DocumentAttachment), 'Delete from internal should succeed');

        // [THEN] The Tenant Media is removed
        Assert.IsFalse(TenantMedia.Get(MediaId), 'Tenant Media should be deleted when no other attachment references it');
    end;

    [Test]
    [HandlerFunctions('ConfirmYesHandler')]
    procedure UploadSucceedsForCopiedAttachmentAfterSourceIsMigrated()
    var
        DocumentAttachment: Record "Document Attachment";
        CopiedDocumentAttachment: Record "Document Attachment";
        DAExternalStorageImpl: Codeunit "DA External Storage Impl.";
    begin
        // [SCENARIO] A copied attachment can still be migrated after the attachment it was copied from
        // has been moved to external storage. The shared Tenant Media used to be deleted together with
        // the source, which left the copy with neither internal content nor an external file.
        Initialize();
        SetupFileScenarioWithTestConnector();
        EnableFeature();

        // [GIVEN] An attachment that has been copied to another document
        CreateDocumentAttachmentWithContent(DocumentAttachment);
        CreateCopyOfDocumentAttachment(DocumentAttachment, CopiedDocumentAttachment);

        // [GIVEN] The source attachment has been moved to external storage
        Assert.IsTrue(DAExternalStorageImpl.UploadToExternalStorage(DocumentAttachment), 'Upload of the source should succeed');
        RefreshAttachment(DocumentAttachment);
        Assert.IsTrue(DAExternalStorageImpl.DeleteFromInternalStorage(DocumentAttachment), 'Delete from internal should succeed for the source');

        // [WHEN] The copied attachment is uploaded
        RefreshAttachment(CopiedDocumentAttachment);
        Assert.IsTrue(CopiedDocumentAttachment."Document Reference ID".HasValue(), 'Copied attachment should still have content');

        // [THEN] The upload succeeds
        Assert.IsTrue(DAExternalStorageImpl.UploadToExternalStorage(CopiedDocumentAttachment), 'Upload of the copied attachment should succeed');

        // [THEN] Both attachments are stored externally, each in its own file
        RefreshAttachment(DocumentAttachment);
        RefreshAttachment(CopiedDocumentAttachment);
        Assert.IsTrue(CopiedDocumentAttachment."Stored Externally", 'Copied attachment should be marked as stored externally');
        Assert.AreNotEqual(DocumentAttachment."External File Path", CopiedDocumentAttachment."External File Path", 'Each attachment should have its own external file');
    end;

    #endregion

    #region Shared External File Tests

    [Test]
    [HandlerFunctions('ConfirmYesHandler')]
    procedure RecordDeleteKeepsSharedExternalFile()
    var
        DocumentAttachment: Record "Document Attachment";
        CopiedDocumentAttachment: Record "Document Attachment";
        ExternalFilePath: Text;
    begin
        // [SCENARIO] Deleting an unflagged source retains the file referenced by a protected copy.
        Initialize();
        SetupFileScenarioWithTestConnector();
        EnableFeatureWithDelete();
        CreateUploadedExternalOnlyAttachment(DocumentAttachment);
        CreateCopyOfDocumentAttachment(DocumentAttachment, CopiedDocumentAttachment);
        CopiedDocumentAttachment."Skip Delete On Copy" := true;
        CopiedDocumentAttachment.Modify(false);
        ExternalFilePath := DocumentAttachment."External File Path";

        DocumentAttachment.Delete(true);

        VerifySharedExternalFileRetained(CopiedDocumentAttachment, ExternalFilePath);
    end;

    [Test]
    [HandlerFunctions('ConfirmYesHandler')]
    procedure DirectDeleteRetainsSharedExternalMetadata()
    var
        DocumentAttachment: Record "Document Attachment";
        CopiedDocumentAttachment: Record "Document Attachment";
        OriginalDocumentAttachment: Record "Document Attachment";
        OriginalCopiedDocumentAttachment: Record "Document Attachment";
        DAExternalStorageImpl: Codeunit "DA External Storage Impl.";
        ExternalFilePath: Text;
    begin
        // [SCENARIO] Explicit deletion keeps both shared references and the external file.
        Initialize();
        SetupFileScenarioWithTestConnector();
        EnableFeatureWithDelete();
        CreateUploadedExternalOnlyAttachment(DocumentAttachment);
        CreateCopyOfDocumentAttachment(DocumentAttachment, CopiedDocumentAttachment);
        ExternalFilePath := DocumentAttachment."External File Path";
        OriginalDocumentAttachment := DocumentAttachment;
        RefreshAttachment(CopiedDocumentAttachment);
        OriginalCopiedDocumentAttachment := CopiedDocumentAttachment;

        Assert.IsFalse(DAExternalStorageImpl.DeleteFromExternalStorage(DocumentAttachment), 'Shared cleanup must be blocked');
        Assert.IsFalse(DAExternalStorageImpl.DeleteFromExternalStorage(DocumentAttachment), 'Repeated cleanup must remain blocked');

        VerifyExternalMetadataRetained(DocumentAttachment, OriginalDocumentAttachment);
        VerifySharedExternalFileRetained(CopiedDocumentAttachment, ExternalFilePath);
        Assert.IsFalse(DAExternalStorageImpl.DeleteFromExternalStorage(CopiedDocumentAttachment), 'The other shared reference must also be blocked');
        VerifyExternalMetadataRetained(CopiedDocumentAttachment, OriginalCopiedDocumentAttachment);
    end;

    [Test]
    [HandlerFunctions('ConfirmYesHandler')]
    procedure LastEligibleReferenceRetainsExternalFile()
    var
        DocumentAttachment: Record "Document Attachment";
        CopiedDocumentAttachment: Record "Document Attachment";
        ExternalFilePath: Text;
    begin
        // [SCENARIO] Removing the final unflagged reference still retains the external file.
        Initialize();
        SetupFileScenarioWithTestConnector();
        EnableFeatureWithDelete();
        CreateUploadedExternalOnlyAttachment(DocumentAttachment);
        CreateCopyOfDocumentAttachment(DocumentAttachment, CopiedDocumentAttachment);
        CopiedDocumentAttachment."Skip Delete On Copy" := true;
        CopiedDocumentAttachment.Modify(false);
        CopiedDocumentAttachment.Delete(true);
        ExternalFilePath := DocumentAttachment."External File Path";
        Assert.AreEqual('', FileConnectorMock.GetLastDeletedPath(), 'Removing the copy must not delete the file');

        DocumentAttachment.Delete(true);

        Assert.AreNotEqual('', ExternalFilePath, 'The test must have an external file');
        Assert.AreEqual('', FileConnectorMock.GetLastDeletedPath(), 'The final eligible reference must also retain its file');
    end;

    [Test]
    [HandlerFunctions('ConfirmYesHandler')]
    procedure SourceDeletionDoesNotTransferOwnershipToCopy()
    var
        DocumentAttachment: Record "Document Attachment";
        CopiedDocumentAttachment: Record "Document Attachment";
        DAExternalStorageImpl: Codeunit "DA External Storage Impl.";
    begin
        // [SCENARIO] Removing the source must not promote a protected copy into a deletion owner.
        Initialize();
        SetupFileScenarioWithTestConnector();
        EnableFeatureWithDelete();
        CreateUploadedExternalOnlyAttachment(DocumentAttachment);
        CreateCopyOfDocumentAttachment(DocumentAttachment, CopiedDocumentAttachment);
        CopiedDocumentAttachment."Skip Delete On Copy" := true;
        CopiedDocumentAttachment.Modify(false);

        DocumentAttachment.Delete(true);
        RefreshAttachment(CopiedDocumentAttachment);
        Assert.IsTrue(CopiedDocumentAttachment."Skip Delete On Copy", 'Copy policy must not change');
        Assert.IsFalse(DAExternalStorageImpl.DeleteFromExternalStorage(CopiedDocumentAttachment), 'Explicit deletion must still respect the copy policy');
        CopiedDocumentAttachment.Delete(true);

        Assert.AreEqual('', FileConnectorMock.GetLastDeletedPath(), 'Even the last protected copy must retain the file');
    end;

    [Test]
    [HandlerFunctions('ConfirmYesHandler')]
    procedure ForeignExternalReferenceKeepsMetadata()
    var
        DocumentAttachment: Record "Document Attachment";
        OriginalDocumentAttachment: Record "Document Attachment";
        DAExternalStorageImpl: Codeunit "DA External Storage Impl.";
    begin
        // [SCENARIO] Explicit foreign deletion retains both file and reference metadata.
        Initialize();
        SetupFileScenarioWithTestConnector();
        EnableFeatureWithDelete();
        CreateUploadedExternalOnlyAttachment(DocumentAttachment);
        DocumentAttachment."Source Environment Hash" := 'FOREIGN';
        DocumentAttachment.Modify(false);
        RefreshAttachment(DocumentAttachment);
        OriginalDocumentAttachment := DocumentAttachment;

        Assert.IsFalse(DAExternalStorageImpl.DeleteFromExternalStorage(DocumentAttachment), 'Foreign cleanup must be blocked');

        VerifyExternalMetadataRetained(DocumentAttachment, OriginalDocumentAttachment);
        Assert.AreEqual('', FileConnectorMock.GetLastDeletedPath(), 'Foreign files must never be physically deleted');
    end;

    [Test]
    [HandlerFunctions('ConfirmYesHandler')]
    procedure SharedDeletionDoesNotDependOnReadback()
    var
        DocumentAttachment: Record "Document Attachment";
        CopiedDocumentAttachment: Record "Document Attachment";
        OriginalDocumentAttachment: Record "Document Attachment";
        DAExternalStorageImpl: Codeunit "DA External Storage Impl.";
    begin
        // [SCENARIO] Failed retrieval is not permission to delete a shared file.
        Initialize();
        SetupFileScenarioWithTestConnector();
        EnableFeatureWithDelete();
        CreateUploadedExternalOnlyAttachment(DocumentAttachment);
        CreateCopyOfDocumentAttachment(DocumentAttachment, CopiedDocumentAttachment);
        OriginalDocumentAttachment := DocumentAttachment;
        FileConnectorMock.SetFailOnGetFile(true);

        Assert.IsFalse(DAExternalStorageImpl.DeleteFromExternalStorage(DocumentAttachment), 'A retrieval failure must not bypass blocked cleanup');

        VerifyExternalMetadataRetained(DocumentAttachment, OriginalDocumentAttachment);
        RefreshAttachment(CopiedDocumentAttachment);
        Assert.IsTrue(CopiedDocumentAttachment."Stored Externally", 'The other reference must remain');
        Assert.AreEqual('', FileConnectorMock.GetLastDeletedPath(), 'A retrieval failure must not cause physical deletion');
        Assert.AreEqual(0, FileConnectorMock.GetFileExistsCallCount(), 'Shared deletion must not probe external storage');
    end;

    [Test]
    [HandlerFunctions('ConfirmYesHandler')]
    procedure RecordDeleteWithoutTriggersKeepsExternalFile()
    var
        DocumentAttachment: Record "Document Attachment";
    begin
        // [SCENARIO] Delete(false) keeps the existing automatic-deletion guard.
        Initialize();
        SetupFileScenarioWithTestConnector();
        EnableFeatureWithDelete();
        CreateUploadedExternalOnlyAttachment(DocumentAttachment);

        DocumentAttachment.Delete(false);

        Assert.AreEqual('', FileConnectorMock.GetLastDeletedPath(), 'Trigger-disabled deletion must not delete an external file');
    end;

    [Test]
    [HandlerFunctions('ConfirmYesHandler')]
    procedure TemporaryRecordDeletionKeepsExternalFile()
    var
        DocumentAttachment: Record "Document Attachment";
        TempDocumentAttachment: Record "Document Attachment" temporary;
    begin
        // [SCENARIO] Deleting a temporary row cannot delete a persistent attachment's file.
        Initialize();
        SetupFileScenarioWithTestConnector();
        EnableFeatureWithDelete();
        CreateUploadedExternalOnlyAttachment(DocumentAttachment);
        TempDocumentAttachment.TransferFields(DocumentAttachment);
        TempDocumentAttachment.Insert(false);

        TempDocumentAttachment.Delete(true);

        Assert.AreEqual('', FileConnectorMock.GetLastDeletedPath(), 'Temporary rows must never cause physical deletion');
    end;

    #endregion

    #region External Retention Tests

    [Test]
    [HandlerFunctions('ConfirmYesHandler')]
    procedure StaleInternalDeleteCannotRemoveLocallyRetiredContent()
    var
        DocumentAttachment: Record "Document Attachment";
        StaleDocumentAttachment: Record "Document Attachment";
        OriginalDocumentAttachment: Record "Document Attachment";
        DAExternalStorageImpl: Codeunit "DA External Storage Impl.";
        FailureReason: Text;
    begin
        // [SCENARIO] A cached pre-retirement row must not delete the remaining internal bytes after retirement commits.
        Initialize();
        SetupFileScenarioWithTestConnector();
        EnableFeatureWithDelete();
        CreateDocumentAttachmentWithContent(DocumentAttachment);
        UploadDocumentAttachment(DocumentAttachment);
        OriginalDocumentAttachment := DocumentAttachment;
        StaleDocumentAttachment := DocumentAttachment;
        Assert.IsTrue(DAExternalStorageImpl.RetireExternalReference(DocumentAttachment, FailureReason), 'The valid reference must retire');

        Assert.IsFalse(DAExternalStorageImpl.DeleteFromInternalStorage(StaleDocumentAttachment), 'A stale release must recheck the retired current row');

        VerifyExternalReferenceRetired(DocumentAttachment, OriginalDocumentAttachment);
    end;

    [Test]
    [HandlerFunctions('ConfirmYesHandler')]
    procedure CopiedEnvironmentReferenceRetiresWithoutRemoteContact()
    var
        DocumentAttachment: Record "Document Attachment";
        OriginalDocumentAttachment: Record "Document Attachment";
        DAExternalStorageImpl: Codeunit "DA External Storage Impl.";
        FailureReason: Text;
    begin
        // [SCENARIO] Foreign/copy metadata does not prevent local retirement when actual internal bytes are present.
        Initialize();
        SetupFileScenarioWithTestConnector();
        EnableFeatureWithDelete();
        CreateDocumentAttachmentWithContent(DocumentAttachment);
        UploadDocumentAttachment(DocumentAttachment);
        DocumentAttachment."Source Environment Hash" := 'COPIEDENVIRONMENT';
        DocumentAttachment."Skip Delete On Copy" := true;
        DocumentAttachment.Modify(false);
        RefreshAttachment(DocumentAttachment);
        OriginalDocumentAttachment := DocumentAttachment;
        FileConnectorMock.SetFailOnGetFile(true);
        FileScenarioMock.DeleteAllMappings();

        Assert.IsTrue(DAExternalStorageImpl.DeleteFromExternalStorage(DocumentAttachment, FailureReason), 'Local retirement must not depend on a configured or accessible remote account');
        Assert.AreEqual('', FailureReason, 'Successful retirement must not report a failure');

        VerifyExternalReferenceRetired(DocumentAttachment, OriginalDocumentAttachment);
    end;

    [Test]
    [HandlerFunctions('ConfirmYesHandler')]
    procedure SharedInternalReferenceRetiresWithoutChangingExternalOnlyCopy()
    var
        DocumentAttachment: Record "Document Attachment";
        CopiedDocumentAttachment: Record "Document Attachment";
        OriginalDocumentAttachment: Record "Document Attachment";
        OriginalCopiedDocumentAttachment: Record "Document Attachment";
        DAExternalStorageImpl: Codeunit "DA External Storage Impl.";
        FailureReason: Text;
    begin
        // [SCENARIO] Retiring one valid local reference must not modify another external-only reference or its remote file.
        Initialize();
        SetupFileScenarioWithTestConnector();
        EnableFeatureWithDelete();
        CreateDocumentAttachmentWithContent(DocumentAttachment);
        UploadDocumentAttachment(DocumentAttachment);
        OriginalDocumentAttachment := DocumentAttachment;
        CreateCopyOfDocumentAttachment(DocumentAttachment, CopiedDocumentAttachment);
        Clear(CopiedDocumentAttachment."Document Reference ID");
        CopiedDocumentAttachment."Stored Internally" := false;
        CopiedDocumentAttachment.Modify(false);
        RefreshAttachment(CopiedDocumentAttachment);
        OriginalCopiedDocumentAttachment := CopiedDocumentAttachment;

        Assert.IsTrue(DAExternalStorageImpl.RetireExternalReference(DocumentAttachment, FailureReason), 'The selected internal reference should retire');

        VerifyExternalReferenceRetired(DocumentAttachment, OriginalDocumentAttachment);
        VerifyExternalMetadataRetained(CopiedDocumentAttachment, OriginalCopiedDocumentAttachment);
    end;

    [Test]
    [HandlerFunctions('ConfirmYesHandler')]
    procedure MissingMediaDoesNotRetireExternalReference()
    var
        DocumentAttachment: Record "Document Attachment";
        OriginalDocumentAttachment: Record "Document Attachment";
        TenantMedia: Record "Tenant Media";
        DAExternalStorageImpl: Codeunit "DA External Storage Impl.";
        FailureReason: Text;
    begin
        // [SCENARIO] A media GUID and stored-internal flag are not proof that bytes exist.
        Initialize();
        SetupFileScenarioWithTestConnector();
        EnableFeatureWithDelete();
        CreateDocumentAttachmentWithContent(DocumentAttachment);
        UploadDocumentAttachment(DocumentAttachment);
        OriginalDocumentAttachment := DocumentAttachment;
        TenantMedia.Get(DocumentAttachment."Document Reference ID".MediaId());
        TenantMedia.Delete(false);

        Assert.IsFalse(DAExternalStorageImpl.RetireExternalReference(DocumentAttachment, FailureReason), 'Missing media must block local retirement');
        Assert.AreNotEqual('', FailureReason, 'Blocked retirement must explain the missing content');

        VerifyExternalMetadataRetained(DocumentAttachment, OriginalDocumentAttachment);
    end;

    [Test]
    [HandlerFunctions('ConfirmYesHandler')]
    procedure EmptyMediaDoesNotRetireExternalReference()
    var
        DocumentAttachment: Record "Document Attachment";
        OriginalDocumentAttachment: Record "Document Attachment";
        TenantMedia: Record "Tenant Media";
        DAExternalStorageImpl: Codeunit "DA External Storage Impl.";
        FailureReason: Text;
    begin
        // [SCENARIO] An existing media row with empty content is not a safe internal copy.
        Initialize();
        SetupFileScenarioWithTestConnector();
        EnableFeatureWithDelete();
        CreateDocumentAttachmentWithContent(DocumentAttachment);
        UploadDocumentAttachment(DocumentAttachment);
        OriginalDocumentAttachment := DocumentAttachment;
        TenantMedia.Get(DocumentAttachment."Document Reference ID".MediaId());
        TenantMedia.CalcFields(Content);
        Clear(TenantMedia.Content);
        TenantMedia.Modify(false);

        Assert.IsFalse(DAExternalStorageImpl.RetireExternalReference(DocumentAttachment, FailureReason), 'Empty media must block local retirement');
        Assert.AreNotEqual('', FailureReason, 'Blocked retirement must explain the empty content');

        VerifyExternalMetadataRetained(DocumentAttachment, OriginalDocumentAttachment);
    end;

    [Test]
    [HandlerFunctions('ConfirmYesHandler')]
    procedure MissingInternalFlagDoesNotRetireEvenWithMedia()
    var
        DocumentAttachment: Record "Document Attachment";
        OriginalDocumentAttachment: Record "Document Attachment";
        DAExternalStorageImpl: Codeunit "DA External Storage Impl.";
        FailureReason: Text;
    begin
        // [SCENARIO] Present media cannot override an inconsistent stored-internal flag.
        Initialize();
        SetupFileScenarioWithTestConnector();
        EnableFeatureWithDelete();
        CreateDocumentAttachmentWithContent(DocumentAttachment);
        UploadDocumentAttachment(DocumentAttachment);
        DocumentAttachment."Stored Internally" := false;
        DocumentAttachment.Modify(false);
        RefreshAttachment(DocumentAttachment);
        OriginalDocumentAttachment := DocumentAttachment;

        Assert.IsFalse(DAExternalStorageImpl.RetireExternalReference(DocumentAttachment, FailureReason), 'Both actual content and its stored-internal flag are required');

        VerifyExternalMetadataRetained(DocumentAttachment, OriginalDocumentAttachment);
    end;

    [Test]
    [HandlerFunctions('ConfirmYesHandler')]
    procedure StaleExternalReferenceDoesNotRetireCurrentRow()
    var
        DocumentAttachment: Record "Document Attachment";
        StaleDocumentAttachment: Record "Document Attachment";
        OriginalDocumentAttachment: Record "Document Attachment";
        DAExternalStorageImpl: Codeunit "DA External Storage Impl.";
        FailureReason: Text;
    begin
        // [SCENARIO] A stale selection cannot retire a different external path on the same attachment.
        Initialize();
        SetupFileScenarioWithTestConnector();
        EnableFeatureWithDelete();
        CreateDocumentAttachmentWithContent(DocumentAttachment);
        UploadDocumentAttachment(DocumentAttachment);
        StaleDocumentAttachment := DocumentAttachment;
        DocumentAttachment."External File Path" := 'changed/current/path.txt';
        DocumentAttachment.Modify(false);
        RefreshAttachment(DocumentAttachment);
        OriginalDocumentAttachment := DocumentAttachment;

        Assert.IsFalse(DAExternalStorageImpl.RetireExternalReference(StaleDocumentAttachment, FailureReason), 'Changed source state must block retirement');
        Assert.IsTrue(StrPos(FailureReason, 'changed') > 0, 'The refusal must explain stale state');

        VerifyExternalMetadataRetained(DocumentAttachment, OriginalDocumentAttachment);
    end;

    [Test]
    [HandlerFunctions('ConfirmYesHandler')]
    procedure TemporaryReferenceCannotRetirePersistentMetadata()
    var
        DocumentAttachment: Record "Document Attachment";
        OriginalDocumentAttachment: Record "Document Attachment";
        TempDocumentAttachment: Record "Document Attachment" temporary;
        DAExternalStorageImpl: Codeunit "DA External Storage Impl.";
        FailureReason: Text;
    begin
        // [SCENARIO] A temporary copy must not clear the persistent source's external metadata.
        Initialize();
        SetupFileScenarioWithTestConnector();
        EnableFeatureWithDelete();
        CreateDocumentAttachmentWithContent(DocumentAttachment);
        UploadDocumentAttachment(DocumentAttachment);
        OriginalDocumentAttachment := DocumentAttachment;
        TempDocumentAttachment.TransferFields(DocumentAttachment);
        TempDocumentAttachment.Insert(false);

        Assert.IsFalse(DAExternalStorageImpl.RetireExternalReference(TempDocumentAttachment, FailureReason), 'Temporary records cannot retire persistent references');

        VerifyExternalMetadataRetained(DocumentAttachment, OriginalDocumentAttachment);
    end;

    [Test]
    [HandlerFunctions('ConfirmYesHandler')]
    procedure MissingAttachmentCannotRetireStaleReference()
    var
        DocumentAttachment: Record "Document Attachment";
        DAExternalStorageImpl: Codeunit "DA External Storage Impl.";
        OriginalExternalPath: Text;
        FailureReason: Text;
    begin
        // [SCENARIO] An attachment already removed from the database cannot authorize local metadata mutation.
        Initialize();
        SetupFileScenarioWithTestConnector();
        EnableFeatureWithDelete();
        CreateDocumentAttachmentWithContent(DocumentAttachment);
        UploadDocumentAttachment(DocumentAttachment);
        OriginalExternalPath := DocumentAttachment."External File Path";
        DocumentAttachment.Delete(false);

        Assert.IsFalse(DAExternalStorageImpl.RetireExternalReference(DocumentAttachment, FailureReason), 'The permanent source row must still exist');
        Assert.IsTrue(StrPos(FailureReason, 'no longer exists') > 0, 'The refusal must explain the missing row');
        Assert.AreEqual(OriginalExternalPath, DocumentAttachment."External File Path", 'The stale caller snapshot must not be silently cleared');
        Assert.AreEqual('', FileConnectorMock.GetLastDeletedPath(), 'A missing row cannot authorize any remote DELETE');
    end;

    [Test]
    [HandlerFunctions('ConfirmYesHandler,RetirementBlockedMessageHandler')]
    procedure RetirementPageBlocksInternalFlagWithoutActualMedia()
    var
        DocumentAttachment: Record "Document Attachment";
        OriginalDocumentAttachment: Record "Document Attachment";
        DocumentAttachmentExternal: TestPage "Document Attachment - External";
    begin
        // [SCENARIO] The page refuses a stored-internal flag with no media and reports that metadata was retained.
        Initialize();
        SetupFileScenarioWithTestConnector();
        EnableFeatureWithDelete();
        CreateUploadedExternalOnlyAttachment(DocumentAttachment);
        DocumentAttachment."Stored Internally" := true;
        DocumentAttachment.Modify(false);
        RefreshAttachment(DocumentAttachment);
        OriginalDocumentAttachment := DocumentAttachment;

        DocumentAttachmentExternal.OpenView();
        DocumentAttachmentExternal.GoToRecord(DocumentAttachment);
        DocumentAttachmentExternal."Delete from External".Invoke();
        DocumentAttachmentExternal.Close();

        VerifyExternalMetadataRetained(DocumentAttachment, OriginalDocumentAttachment);
    end;

    [Test]
    [HandlerFunctions('ConfirmYesHandler,CopyToInternalRequestPageHandler,SyncCopyMessageHandler')]
    procedure CopyToInternalKeepsBothReferences()
    var
        DocumentAttachment: Record "Document Attachment";
        DAExternalStorageImpl: Codeunit "DA External Storage Impl.";
        OriginalExternalPath: Text;
        OriginalUploadDate: DateTime;
        OriginalSourceEnvironmentHash: Text[32];
        OriginalBytes: Text;
    begin
        // [SCENARIO] Copy restores internal bytes without retiring any external metadata.
        Initialize();
        SetupFileScenarioWithTestConnector();
        EnableFeatureWithDelete();
        FileConnectorMock.SetStoreFileContent(true);
        CreateDocumentAttachmentWithContent(DocumentAttachment);
        OriginalBytes := GetInternalAttachmentBytes(DocumentAttachment);
        UploadDocumentAttachment(DocumentAttachment);
        Assert.IsTrue(DAExternalStorageImpl.DeleteFromInternalStorage(DocumentAttachment), 'The source must become external-only before round-trip restore');
        RefreshAttachment(DocumentAttachment);
        Assert.IsFalse(DocumentAttachment."Document Reference ID".HasValue(), 'Internal media must not mask the mock restore');
        OriginalExternalPath := DocumentAttachment."External File Path";
        OriginalUploadDate := DocumentAttachment."External Upload Date";
        OriginalSourceEnvironmentHash := DocumentAttachment."Source Environment Hash";
        DocumentAttachment.SetRecFilter();

        Commit();
        Report.RunModal(Report::"DA External Storage Sync", true, false, DocumentAttachment);

        RefreshAttachment(DocumentAttachment);
        Assert.IsTrue(DocumentAttachment."Stored Internally", 'Copy must restore internal content');
        Assert.IsTrue(DocumentAttachment."Stored Externally", 'Copy must keep the external reference');
        Assert.AreEqual(OriginalExternalPath, DocumentAttachment."External File Path", 'Copy must preserve the external path');
        Assert.AreEqual(OriginalUploadDate, DocumentAttachment."External Upload Date", 'Copy must preserve upload metadata');
        Assert.AreEqual(OriginalSourceEnvironmentHash, DocumentAttachment."Source Environment Hash", 'Copy must preserve origin metadata');
        Assert.AreEqual(OriginalBytes, GetInternalAttachmentBytes(DocumentAttachment), 'Copy must restore the exact uploaded bytes');
        Assert.AreEqual('', FileConnectorMock.GetLastDeletedPath(), 'Copy must not send a remote DELETE');
    end;

    [Test]
    [HandlerFunctions('ConfirmYesHandler,MoveToInternalRequestPageHandler,SyncRetirementMessageHandler')]
    procedure MoveWithExistingInternalContentDoesNotReadRemote()
    var
        DocumentAttachment: Record "Document Attachment";
        OriginalDocumentAttachment: Record "Document Attachment";
    begin
        // [SCENARIO] Move can retire an already valid internal copy even when its remote account is unavailable.
        Initialize();
        SetupFileScenarioWithTestConnector();
        EnableFeatureWithDelete();
        CreateDocumentAttachmentWithContent(DocumentAttachment);
        UploadDocumentAttachment(DocumentAttachment);
        OriginalDocumentAttachment := DocumentAttachment;
        FileConnectorMock.SetFailOnGetFile(true);
        FileScenarioMock.DeleteAllMappings();
        DocumentAttachment.SetRecFilter();

        Commit();
        Report.RunModal(Report::"DA External Storage Sync", true, false, DocumentAttachment);

        VerifyExternalReferenceRetired(DocumentAttachment, OriginalDocumentAttachment);
    end;

    [Test]
    [HandlerFunctions('ConfirmYesHandler,ReferenceRetiredMessageHandler')]
    procedure RetirementPageRetiresVerifiedInternalReference()
    var
        DocumentAttachment: Record "Document Attachment";
        OriginalDocumentAttachment: Record "Document Attachment";
        DocumentAttachmentExternal: TestPage "Document Attachment - External";
        ExternalStorageSetup: TestPage "DA External Storage Setup";
    begin
        // [SCENARIO] The explicit action reports local reference retirement and retained remote bytes.
        Initialize();
        SetupFileScenarioWithTestConnector();
        EnableFeatureWithDelete();
        CreateDocumentAttachmentWithContent(DocumentAttachment);
        UploadDocumentAttachment(DocumentAttachment);
        OriginalDocumentAttachment := DocumentAttachment;

        ExternalStorageSetup.OpenEdit();
        Assert.IsFalse(ExternalStorageSetup."Delete from External Storage".Enabled(), 'The saved policy must not allow cleanup to be re-enabled');
        ExternalStorageSetup.Close();
        DocumentAttachmentExternal.OpenView();
        DocumentAttachmentExternal.GoToRecord(DocumentAttachment);
        Assert.IsTrue(DocumentAttachmentExternal."Delete from External".Enabled(), 'Local retirement should be offered for internally stored rows');
        DocumentAttachmentExternal."Delete from External".Invoke();
        DocumentAttachmentExternal.Close();

        VerifyExternalReferenceRetired(DocumentAttachment, OriginalDocumentAttachment);
    end;

    [Test]
    [HandlerFunctions('LifecycleConfirmHandler,MoveToInternalRequestPageHandler,SyncRetirementMessageHandler')]
    procedure MoveToInternalRetiresReferenceAndAllowsConfigurationChanges()
    var
        DocumentAttachment: Record "Document Attachment";
        ExternalStorageSetup: Record "DA External Storage Setup";
        DAExternalStorageImpl: Codeunit "DA External Storage Impl.";
        OriginalBytes: Text;
    begin
        // [SCENARIO] Move restores actual bytes and locally retires the external reference, allowing lifecycle changes.
        Initialize();
        SetupFileScenarioWithTestConnector();
        EnableFeatureWithDelete();
        FileConnectorMock.SetStoreFileContent(true);
        CreateDocumentAttachmentWithContent(DocumentAttachment);
        OriginalBytes := GetInternalAttachmentBytes(DocumentAttachment);
        UploadDocumentAttachment(DocumentAttachment);
        Assert.IsTrue(DAExternalStorageImpl.DeleteFromInternalStorage(DocumentAttachment), 'The source must become external-only before round-trip restore');
        RefreshAttachment(DocumentAttachment);
        Assert.IsFalse(DocumentAttachment."Document Reference ID".HasValue(), 'Internal media must not mask the mock restore');
        DocumentAttachment.SetRecFilter();

        Commit();
        Report.RunModal(Report::"DA External Storage Sync", true, false, DocumentAttachment);

        RefreshAttachment(DocumentAttachment);
        Assert.IsTrue(DocumentAttachment."Document Reference ID".HasValue(), 'The external file must be restored internally');
        Assert.IsTrue(DocumentAttachment."Stored Internally", 'Restore must succeed');
        Assert.AreEqual(OriginalBytes, GetInternalAttachmentBytes(DocumentAttachment), 'Move must restore the exact uploaded bytes before local retirement');
        Assert.IsFalse(DocumentAttachment."Stored Externally", 'The local external reference must be retired');
        Assert.AreEqual('', DocumentAttachment."External File Path", 'Clear the locally retired path');
        Assert.AreEqual(0DT, DocumentAttachment."External Upload Date", 'Clear the locally retired upload date');
        Assert.AreEqual('', DocumentAttachment."Source Environment Hash", 'Clear the locally retired source environment');
        Assert.AreEqual('', FileConnectorMock.GetLastDeletedPath(), 'Move to internal must not send a remote DELETE');
        ExternalStorageSetup.Get();
        ExternalStorageSetup.CalcFields("Has Uploaded Files");
        Assert.IsFalse(ExternalStorageSetup."Has Uploaded Files", 'Locally retired references must not block lifecycle changes');
        Assert.IsFalse(DAExternalStorageImpl.BeforeReassignFileScenarioCheck(Enum::"File Scenario"::"Doc. Attach. - External Storage"), 'Reassignment guard must no longer block');
        Assert.IsFalse(DAExternalStorageImpl.BeforeDeleteFileScenarioCheck(Enum::"File Scenario"::"Doc. Attach. - External Storage", Enum::"Ext. File Storage Connector"::"Test File Storage Connector"), 'Unassignment guard must no longer block');
        Assert.IsFalse(DAExternalStorageImpl.BeforeAddOrModifyFileScenarioCheck(Enum::"File Scenario"::"Doc. Attach. - External Storage", Enum::"Ext. File Storage Connector"::"Test File Storage Connector"), 'Account replacement guard must no longer block');
        ExternalStorageSetup.Validate(Enabled, false);
        ExternalStorageSetup.Modify();
        Assert.IsFalse(ExternalStorageSetup.Enabled, 'Feature disablement must succeed after local retirement');
    end;

    [Test]
    [HandlerFunctions('ConfirmYesHandler')]
    procedure FailedMigrationPreservesExternalMetadata()
    var
        DocumentAttachment: Record "Document Attachment";
        OriginalDocumentAttachment: Record "Document Attachment";
        DAExternalStorageImpl: Codeunit "DA External Storage Impl.";
    begin
        // [SCENARIO] A failed migration cannot delete content or clear the external reference.
        Initialize();
        SetupFileScenarioWithTestConnector();
        EnableFeatureWithDelete();
        CreateUploadedExternalOnlyAttachment(DocumentAttachment);
        OriginalDocumentAttachment := DocumentAttachment;
        FileConnectorMock.SetFailOnGetFile(true);

        Assert.IsFalse(DAExternalStorageImpl.MigrateFileToCurrentEnvironment(DocumentAttachment), 'Migration must fail when retrieval fails');

        VerifyExternalMetadataRetained(DocumentAttachment, OriginalDocumentAttachment);
    end;

    [Test]
    [HandlerFunctions('ConfirmYesHandler')]
    procedure LongSharedExternalPathIsRetained()
    var
        DocumentAttachment: Record "Document Attachment";
        CopiedDocumentAttachment: Record "Document Attachment";
        ExternalFilePath: Text[2048];
    begin
        // [SCENARIO] Maximum-length paths are protected without a wide SQL index.
        Initialize();
        SetupFileScenarioWithTestConnector();
        EnableFeatureWithDelete();
        CreateExternallyStoredOnlyDocument(DocumentAttachment);
        ExternalFilePath := PadStr('long/path/', MaxStrLen(ExternalFilePath), 'x');
        DocumentAttachment."External File Path" := ExternalFilePath;
        DocumentAttachment.Modify(false);
        CreateCopyOfDocumentAttachment(DocumentAttachment, CopiedDocumentAttachment);
        Assert.AreEqual(2048, StrLen(ExternalFilePath), 'Exercise the full path length');

        DocumentAttachment.Delete(true);

        VerifySharedExternalFileRetained(CopiedDocumentAttachment, ExternalFilePath);
    end;

    [Test]
    [HandlerFunctions('ConfirmYesHandler')]
    procedure DistinctLongExternalPathsAreRetained()
    var
        DocumentAttachment: Record "Document Attachment";
        OtherDocumentAttachment: Record "Document Attachment";
        ExternalFilePath: Text[2048];
    begin
        // [SCENARIO] Retention does not depend on matching even the last character of a long path.
        Initialize();
        SetupFileScenarioWithTestConnector();
        EnableFeatureWithDelete();
        CreateExternallyStoredOnlyDocument(DocumentAttachment);
        ExternalFilePath := PadStr('long/path/', MaxStrLen(ExternalFilePath) - 1, 'x') + 'a';
        DocumentAttachment."External File Path" := ExternalFilePath;
        DocumentAttachment.Modify(false);
        CreateCopyOfDocumentAttachment(DocumentAttachment, OtherDocumentAttachment);
        OtherDocumentAttachment."External File Path" := CopyStr(ExternalFilePath, 1, 2047) + 'b';
        OtherDocumentAttachment.Modify(false);
        Assert.AreNotEqual(DocumentAttachment."External File Path", OtherDocumentAttachment."External File Path", 'The paths must differ');

        DocumentAttachment.Delete(true);

        Assert.AreEqual('', FileConnectorMock.GetLastDeletedPath(), 'Distinct long paths must also be retained');
    end;

    [Test]
    [HandlerFunctions('ConfirmYesHandler')]
    procedure InternalOnlyMetadataDoesNotAuthorizeExternalDeletion()
    var
        DocumentAttachment: Record "Document Attachment";
        OtherDocumentAttachment: Record "Document Attachment";
        ExternalFilePath: Text;
    begin
        // [SCENARIO] An internal-only copy must not authorize cleanup of its external source.
        Initialize();
        SetupFileScenarioWithTestConnector();
        EnableFeatureWithDelete();
        CreateExternallyStoredOnlyDocument(DocumentAttachment);
        CreateCopyOfDocumentAttachment(DocumentAttachment, OtherDocumentAttachment);
        OtherDocumentAttachment."Stored Externally" := false;
        OtherDocumentAttachment.Modify(false);
        ExternalFilePath := DocumentAttachment."External File Path";

        DocumentAttachment.Delete(true);

        Assert.AreNotEqual('', ExternalFilePath, 'The source must have an external file');
        Assert.AreEqual('', FileConnectorMock.GetLastDeletedPath(), 'An internal-only copy cannot enable external cleanup');
    end;

    #endregion

    #region Existing Attachments Tests

    [Test]
    procedure ExistingAttachmentWithInternalContentIsMarkedStoredInternally()
    var
        DocumentAttachment: Record "Document Attachment";
        DAExtStorageUpgrade: Codeunit "DA Ext. Storage Upgrade";
    begin
        // [SCENARIO 14873] An attachment that existed before the app was installed is marked as stored internally
        Initialize();

        // [GIVEN] An existing attachment with internal content that is not marked as stored internally
        CreateDocumentAttachmentWithContent(DocumentAttachment);
        ClearStoredInternally(DocumentAttachment);

        // [WHEN] Existing attachments are updated
        DAExtStorageUpgrade.SetStoredInternallyForExistingAttachments();

        // [THEN] The attachment is marked as stored internally only
        RefreshAttachment(DocumentAttachment);
        Assert.IsTrue(DocumentAttachment."Stored Internally", 'An attachment with internal content should be marked as stored internally');
        Assert.IsFalse(DocumentAttachment."Stored Externally", 'The attachment should not be marked as stored externally');
    end;

    [Test]
    [HandlerFunctions('ConfirmYesHandler')]
    procedure ExistingAttachmentCopiedToExternalStorageKeepsExternalReference()
    var
        DocumentAttachment: Record "Document Attachment";
        OriginalDocumentAttachment: Record "Document Attachment";
        DAExtStorageUpgrade: Codeunit "DA Ext. Storage Upgrade";
    begin
        // [SCENARIO 14873] An existing attachment that was copied to external storage is marked as stored in both places
        Initialize();
        SetupFileScenarioWithTestConnector();
        EnableFeature();

        // [GIVEN] An existing attachment that was copied to external storage and is not marked as stored internally
        CreateDocumentAttachmentWithContent(DocumentAttachment);
        UploadDocumentAttachment(DocumentAttachment);
        ClearStoredInternally(DocumentAttachment);
        OriginalDocumentAttachment := DocumentAttachment;

        // [WHEN] Existing attachments are updated
        DAExtStorageUpgrade.SetStoredInternallyForExistingAttachments();

        // [THEN] The attachment is marked as stored internally and externally
        RefreshAttachment(DocumentAttachment);
        Assert.IsTrue(DocumentAttachment."Stored Internally", 'An attachment with internal content should be marked as stored internally');
        Assert.IsTrue(DocumentAttachment."Stored Externally", 'The attachment should stay marked as stored externally');

        // [THEN] The external reference is unchanged
        Assert.AreEqual(OriginalDocumentAttachment."External File Path", DocumentAttachment."External File Path", 'The external file path should not change');
        Assert.AreEqual(OriginalDocumentAttachment."External Upload Date", DocumentAttachment."External Upload Date", 'The external upload date should not change');
        Assert.AreEqual(OriginalDocumentAttachment."Source Environment Hash", DocumentAttachment."Source Environment Hash", 'The source environment hash should not change');
    end;

    [Test]
    [HandlerFunctions('ConfirmYesHandler')]
    procedure ExistingExternalOnlyAttachmentIsNotMarkedStoredInternally()
    var
        DocumentAttachment: Record "Document Attachment";
        DAExtStorageUpgrade: Codeunit "DA Ext. Storage Upgrade";
        ExpectedContent: Text;
    begin
        // [SCENARIO 14873] An attachment that was moved to external storage is still read from external storage
        Initialize();
        SetupFileScenarioWithTestConnector();
        EnableFeature();
        FileConnectorMock.SetStoreFileContent(true);

        // [GIVEN] An attachment that only exists in external storage
        CreateUploadedExternalOnlyAttachment(DocumentAttachment);
        ExpectedContent := GetAttachmentContent(DocumentAttachment);

        // [WHEN] Existing attachments are updated
        DAExtStorageUpgrade.SetStoredInternallyForExistingAttachments();

        // [THEN] The attachment is not marked as stored internally and its content is still available
        RefreshAttachment(DocumentAttachment);
        Assert.IsFalse(DocumentAttachment."Stored Internally", 'An external-only attachment should not be marked as stored internally');
        Assert.AreNotEqual('', ExpectedContent, 'The external file should have content');
        Assert.AreEqual(ExpectedContent, GetAttachmentContent(DocumentAttachment), 'The content should still be read from external storage');
    end;

    [Test]
    [HandlerFunctions('ConfirmYesHandler')]
    procedure ExistingAttachmentWithMissingMediaIsNotMarkedStoredInternally()
    var
        DocumentAttachment: Record "Document Attachment";
        TenantMedia: Record "Tenant Media";
        DAExtStorageUpgrade: Codeunit "DA Ext. Storage Upgrade";
        ExpectedContent: Text;
    begin
        // [SCENARIO 14873] An attachment whose internal media no longer exists is still read from external storage
        Initialize();
        SetupFileScenarioWithTestConnector();
        EnableFeature();
        FileConnectorMock.SetStoreFileContent(true);

        // [GIVEN] An existing attachment that was copied to external storage and is not marked as stored internally
        CreateDocumentAttachmentWithContent(DocumentAttachment);
        ExpectedContent := GetAttachmentContent(DocumentAttachment);
        UploadDocumentAttachment(DocumentAttachment);
        ClearStoredInternally(DocumentAttachment);

        // [GIVEN] The media that the attachment references no longer exists
        TenantMedia.Get(DocumentAttachment."Document Reference ID".MediaId());
        TenantMedia.Delete(false);

        // [WHEN] Existing attachments are updated
        DAExtStorageUpgrade.SetStoredInternallyForExistingAttachments();

        // [THEN] The attachment is not marked as stored internally and its content is still available
        RefreshAttachment(DocumentAttachment);
        Assert.IsFalse(DocumentAttachment."Stored Internally", 'An attachment without existing media should not be marked as stored internally');
        Assert.AreEqual(ExpectedContent, GetAttachmentContent(DocumentAttachment), 'The content should be read from external storage');
    end;

    [Test]
    [HandlerFunctions('ConfirmYesHandler')]
    procedure ExistingAttachmentWithEmptyMediaIsNotMarkedStoredInternally()
    var
        DocumentAttachment: Record "Document Attachment";
        TenantMedia: Record "Tenant Media";
        DAExtStorageUpgrade: Codeunit "DA Ext. Storage Upgrade";
    begin
        // [SCENARIO 14873] An attachment whose internal media is empty can still be restored from external storage
        Initialize();
        SetupFileScenarioWithTestConnector();
        EnableFeature();

        // [GIVEN] An existing attachment that was copied to external storage and is not marked as stored internally
        CreateDocumentAttachmentWithContent(DocumentAttachment);
        UploadDocumentAttachment(DocumentAttachment);
        ClearStoredInternally(DocumentAttachment);

        // [GIVEN] The media that the attachment references exists but has no content
        TenantMedia.Get(DocumentAttachment."Document Reference ID".MediaId());
        TenantMedia.CalcFields(Content);
        Clear(TenantMedia.Content);
        TenantMedia.Modify(false);

        // [WHEN] Existing attachments are updated
        DAExtStorageUpgrade.SetStoredInternallyForExistingAttachments();

        // [THEN] The attachment is only marked as stored externally
        RefreshAttachment(DocumentAttachment);
        Assert.IsFalse(DocumentAttachment."Stored Internally", 'An attachment with empty media should not be marked as stored internally');
        Assert.IsTrue(DocumentAttachment."Stored Externally", 'The attachment should stay marked as stored externally');
    end;

    [Test]
    procedure ExistingAttachmentsSharingMediaAreAllMarkedStoredInternally()
    var
        DocumentAttachment: Record "Document Attachment";
        CopiedDocumentAttachment: Record "Document Attachment";
        DAExtStorageUpgrade: Codeunit "DA Ext. Storage Upgrade";
    begin
        // [SCENARIO 14873] Existing attachments that share the same media are all marked as stored internally
        Initialize();

        // [GIVEN] An existing attachment and a copy that shares its media, neither marked as stored internally
        CreateDocumentAttachmentWithContent(DocumentAttachment);
        ClearStoredInternally(DocumentAttachment);
        CreateCopyOfDocumentAttachment(DocumentAttachment, CopiedDocumentAttachment);

        // [WHEN] Existing attachments are updated
        DAExtStorageUpgrade.SetStoredInternallyForExistingAttachments();

        // [THEN] Both attachments are marked as stored internally
        RefreshAttachment(DocumentAttachment);
        Assert.IsTrue(DocumentAttachment."Stored Internally", 'The original attachment should be marked as stored internally');
        RefreshAttachment(CopiedDocumentAttachment);
        Assert.IsTrue(CopiedDocumentAttachment."Stored Internally", 'The copied attachment should be marked as stored internally');
    end;

    [Test]
    procedure UpdatingExistingAttachmentsAgainDoesNotModifyThem()
    var
        DocumentAttachment: Record "Document Attachment";
        DAExtStorageUpgrade: Codeunit "DA Ext. Storage Upgrade";
        OriginalRowVersion: BigInteger;
    begin
        // [SCENARIO 14873] Attachments that are already marked correctly are not modified again, for example on reinstall
        Initialize();

        // [GIVEN] An existing attachment that has already been updated
        CreateDocumentAttachmentWithContent(DocumentAttachment);
        ClearStoredInternally(DocumentAttachment);
        DAExtStorageUpgrade.SetStoredInternallyForExistingAttachments();
        RefreshAttachment(DocumentAttachment);
        OriginalRowVersion := DocumentAttachment.SystemRowVersion;

        // [WHEN] Existing attachments are updated again
        DAExtStorageUpgrade.SetStoredInternallyForExistingAttachments();

        // [THEN] The attachment is still marked as stored internally and was not modified
        RefreshAttachment(DocumentAttachment);
        Assert.IsTrue(DocumentAttachment."Stored Internally", 'The attachment should stay marked as stored internally');
        Assert.AreEqual(OriginalRowVersion, DocumentAttachment.SystemRowVersion, 'The attachment should not be modified again');
    end;

    [Test]
    procedure StoredInternallyUpgradeRunsOnlyOnce()
    var
        DocumentAttachment: Record "Document Attachment";
        UpgradedDocumentAttachment: Record "Document Attachment";
        DAExtStorageUpgrade: Codeunit "DA Ext. Storage Upgrade";
        UpgradeTag: Codeunit "Upgrade Tag";
    begin
        // [SCENARIO 14873] The upgrade records its completion and does not run again
        Initialize();
        DeleteStoredInternallyUpgradeTag();

        // [GIVEN] The upgrade has been completed and marked an existing attachment as stored internally
        CreateDocumentAttachmentWithContent(UpgradedDocumentAttachment);
        ClearStoredInternally(UpgradedDocumentAttachment);
        DAExtStorageUpgrade.UpgradeStoredInternally();
        RefreshAttachment(UpgradedDocumentAttachment);
        Assert.IsTrue(UpgradedDocumentAttachment."Stored Internally", 'The first upgrade should mark the attachment as stored internally');
        Assert.IsTrue(UpgradeTag.HasUpgradeTag(DAExtStorageUpgrade.GetStoredInternallyUpgradeTag()), 'The upgrade should set its upgrade tag');

        // [GIVEN] Another attachment with internal content that is not marked as stored internally
        CreateDocumentAttachmentWithContent(DocumentAttachment);
        ClearStoredInternally(DocumentAttachment);

        // [WHEN] The upgrade is started again
        DAExtStorageUpgrade.UpgradeStoredInternally();

        // [THEN] The attachment is not changed
        RefreshAttachment(DocumentAttachment);
        Assert.IsFalse(DocumentAttachment."Stored Internally", 'A completed upgrade should not run again');
    end;

    [Test]
    procedure StoredInternallyUpgradeTagIsRegisteredForNewCompanies()
    var
        DAExtStorageUpgrade: Codeunit "DA Ext. Storage Upgrade";
        UpgradeTag: Codeunit "Upgrade Tag";
        PerCompanyUpgradeTags: List of [Code[250]];
    begin
        // [SCENARIO 14873] The upgrade tag is registered, so that the upgrade does not run in new companies

        // [WHEN] The per-company upgrade tags are retrieved
        UpgradeTag.GetPerCompanyUpgradeTags(PerCompanyUpgradeTags);

        // [THEN] The upgrade tag is included
        Assert.IsTrue(PerCompanyUpgradeTags.Contains(DAExtStorageUpgrade.GetStoredInternallyUpgradeTag()), 'The upgrade tag should be registered');
    end;

    [Test]
    procedure ReinstallMarksAttachmentsAddedWhileUninstalled()
    var
        DocumentAttachment: Record "Document Attachment";
        DAExtStorageInstall: Codeunit "DA Ext. Storage Install";
        DAExtStorageUpgrade: Codeunit "DA Ext. Storage Upgrade";
        UpgradeTag: Codeunit "Upgrade Tag";
    begin
        // [SCENARIO 14873] Reinstalling the app marks attachments that were added while the app was uninstalled
        Initialize();
        DeleteStoredInternallyUpgradeTag();

        // [GIVEN] The app has been installed before
        DAExtStorageInstall.InitializeStoredInternally();
        Assert.IsTrue(UpgradeTag.HasUpgradeTag(DAExtStorageUpgrade.GetStoredInternallyUpgradeTag()), 'The installation should set the upgrade tag');

        // [GIVEN] An attachment that was added while the app was uninstalled
        CreateDocumentAttachmentWithContent(DocumentAttachment);
        ClearStoredInternally(DocumentAttachment);

        // [WHEN] The app is installed again
        DAExtStorageInstall.InitializeStoredInternally();

        // [THEN] The attachment is marked as stored internally
        RefreshAttachment(DocumentAttachment);
        Assert.IsTrue(DocumentAttachment."Stored Internally", 'The attachment should be marked as stored internally on reinstall');
    end;

    #endregion

    #region Helper Functions

    local procedure GetInternalAttachmentBytes(DocumentAttachment: Record "Document Attachment"): Text
    var
        TenantMedia: Record "Tenant Media";
        Base64Convert: Codeunit "Base64 Convert";
        ContentStream: InStream;
    begin
        Assert.IsTrue(DocumentAttachment."Stored Internally", 'Byte comparison requires a stored-internal attachment');
        Assert.IsTrue(TenantMedia.Get(DocumentAttachment."Document Reference ID".MediaId()), 'Byte comparison requires the actual media row');
        TenantMedia.CalcFields(Content);
        Assert.IsTrue(TenantMedia.Content.HasValue() and (TenantMedia.Content.Length() > 0), 'Byte comparison requires actual nonempty media content');
        TenantMedia.Content.CreateInStream(ContentStream);
        exit(Base64Convert.ToBase64(ContentStream));
    end;

    local procedure CreateUploadedExternalOnlyAttachment(var DocumentAttachment: Record "Document Attachment")
    var
        DAExternalStorageImpl: Codeunit "DA External Storage Impl.";
    begin
        CreateDocumentAttachmentWithContent(DocumentAttachment);
        UploadDocumentAttachment(DocumentAttachment);
        Assert.IsTrue(DAExternalStorageImpl.DeleteFromInternalStorage(DocumentAttachment), 'The attachment must become external-only');
        RefreshAttachment(DocumentAttachment);
        Assert.IsFalse(DocumentAttachment."Stored Internally", 'The external-only fixture must release internal storage');
        Assert.IsFalse(DocumentAttachment."Document Reference ID".HasValue(), 'Internal media must not mask external file loss in the fixture');
        Assert.IsFalse(DocumentAttachment."Skip Delete On Copy", 'The source must be eligible for deletion');
    end;

    local procedure VerifySharedExternalFileRetained(var DocumentAttachment: Record "Document Attachment"; ExternalFilePath: Text)
    var
        ExternalFileStorage: Codeunit "External File Storage";
        AttachmentInStream: InStream;
    begin
        RefreshAttachment(DocumentAttachment);
        Assert.IsTrue(DocumentAttachment."Stored Externally", 'The remaining attachment must stay external');
        Assert.AreEqual(ExternalFilePath, DocumentAttachment."External File Path", 'The shared path must remain unchanged');
        Assert.IsFalse(DocumentAttachment."Document Reference ID".HasValue(), 'Internal media must not mask external file loss');
        Assert.AreEqual('', FileConnectorMock.GetLastDeletedPath(), 'Do not delete a file while another attachment references it');
        Assert.IsTrue(DocumentAttachment.HasContent(), 'The remaining attachment must report content');
        ExternalFileStorage.Initialize(Enum::"File Scenario"::"Doc. Attach. - External Storage");
        Assert.IsTrue(ExternalFileStorage.GetFile(ExternalFilePath, AttachmentInStream), 'The remaining path must be readable through the mock connector');
    end;

    local procedure VerifyExternalMetadataRetained(var DocumentAttachment: Record "Document Attachment"; OriginalDocumentAttachment: Record "Document Attachment")
    begin
        RefreshAttachment(DocumentAttachment);
        Assert.AreEqual(OriginalDocumentAttachment."Stored Externally", DocumentAttachment."Stored Externally", 'Retain the external storage flag');
        Assert.AreEqual(OriginalDocumentAttachment."External File Path", DocumentAttachment."External File Path", 'Retain the exact external path');
        Assert.AreEqual(OriginalDocumentAttachment."External Upload Date", DocumentAttachment."External Upload Date", 'Retain the upload date');
        Assert.AreEqual(OriginalDocumentAttachment."Source Environment Hash", DocumentAttachment."Source Environment Hash", 'Retain source environment metadata');
        Assert.AreEqual(OriginalDocumentAttachment."Stored Internally", DocumentAttachment."Stored Internally", 'Do not alter internal storage');
        Assert.AreEqual(OriginalDocumentAttachment."Document Reference ID".MediaId(), DocumentAttachment."Document Reference ID".MediaId(), 'Do not alter internal media');
        Assert.AreEqual(OriginalDocumentAttachment.SystemModifiedAt, DocumentAttachment.SystemModifiedAt, 'Blocked cleanup must not modify the row');
        Assert.AreEqual('', FileConnectorMock.GetLastDeletedPath(), 'Blocked cleanup must not send a remote DELETE');
    end;

    local procedure VerifyExternalReferenceRetired(var DocumentAttachment: Record "Document Attachment"; OriginalDocumentAttachment: Record "Document Attachment")
    var
        TenantMedia: Record "Tenant Media";
    begin
        RefreshAttachment(DocumentAttachment);
        Assert.IsFalse(DocumentAttachment."Stored Externally", 'Retire the local external flag');
        Assert.AreEqual('', DocumentAttachment."External File Path", 'Clear the local external path');
        Assert.AreEqual(0DT, DocumentAttachment."External Upload Date", 'Clear the local upload date');
        Assert.AreEqual('', DocumentAttachment."Source Environment Hash", 'Clear local origin metadata');
        Assert.IsFalse(DocumentAttachment."Skip Delete On Copy", 'Clear stale copy metadata');
        Assert.IsTrue(DocumentAttachment."Stored Internally", 'Internal storage must remain valid');
        Assert.AreEqual(OriginalDocumentAttachment."Document Reference ID".MediaId(), DocumentAttachment."Document Reference ID".MediaId(), 'Retirement must preserve the exact internal media reference');
        TenantMedia.Get(DocumentAttachment."Document Reference ID".MediaId());
        TenantMedia.CalcFields(Content);
        Assert.IsTrue(TenantMedia.Content.HasValue(), 'Actual internal bytes must remain');
        Assert.IsTrue(TenantMedia.Content.Length() > 0, 'Internal content must be nonempty');
        Assert.AreEqual('', FileConnectorMock.GetLastDeletedPath(), 'Local retirement must never send a remote DELETE');
    end;

    local procedure UploadDocumentAttachment(var DocumentAttachment: Record "Document Attachment")
    var
        DAExternalStorageImpl: Codeunit "DA External Storage Impl.";
    begin
        Assert.IsTrue(DAExternalStorageImpl.UploadToExternalStorage(DocumentAttachment), 'Upload must succeed');
        RefreshAttachment(DocumentAttachment);
    end;

    local procedure Initialize()
    var
        DAExternalStorageSetup: Record "DA External Storage Setup";
        DocumentAttachment: Record "Document Attachment";
    begin
        Clear(ExpectedSyncSummary);
        Clear(SyncToInternalStorage);
        Clear(MoveAttachments);
        Clear(SyncMaxRecordsToProcess);

        // Clean up test data
        DocumentAttachment.DeleteAll();
        if DAExternalStorageSetup.Get() then
            DAExternalStorageSetup.Delete();

        // Clean up file scenario mappings using mock
        FileScenarioMock.DeleteAllMappings();

        // Initialize file connector mock
        FileConnectorMock.Initialize();
    end;

    local procedure SetupFileScenarioWithTestConnector()
    var
        AccountId: Guid;
    begin
        // Add a test account
        FileConnectorMock.AddAccount(AccountId);

        // Set up file scenario to use test connector using the mock
        FileScenarioMock.AddMapping(
            Enum::"File Scenario"::"Doc. Attach. - External Storage",
            AccountId,
            Enum::"Ext. File Storage Connector"::"Test File Storage Connector"
        );
    end;

    local procedure EnableFeature()
    var
        DAExternalStorageSetup: Record "DA External Storage Setup";
    begin
        if not DAExternalStorageSetup.Get() then begin
            DAExternalStorageSetup.Init();
            DAExternalStorageSetup.Insert();
        end;
        DAExternalStorageSetup.Validate(Enabled, true);
        DAExternalStorageSetup.Validate("Delete from External Storage", false);
        DAExternalStorageSetup.Modify();
    end;

    local procedure EnableFeatureOnly()
    var
        DAExternalStorageSetup: Record "DA External Storage Setup";
    begin
        // Enable with confirm handler
        if not DAExternalStorageSetup.Get() then begin
            DAExternalStorageSetup.Init();
            DAExternalStorageSetup.Insert();
        end;
        DAExternalStorageSetup.Validate(Enabled, true);
        DAExternalStorageSetup.Validate("Delete from External Storage", false);
        DAExternalStorageSetup.Modify();
    end;

    local procedure EnableFeatureWithDelete()
    var
        DAExternalStorageSetup: Record "DA External Storage Setup";
    begin
        if not DAExternalStorageSetup.Get() then begin
            DAExternalStorageSetup.Init();
            DAExternalStorageSetup.Insert();
        end;
        DAExternalStorageSetup.Validate(Enabled, true);
        DAExternalStorageSetup.Validate("Delete from External Storage", true);
        DAExternalStorageSetup.Modify();
    end;

    local procedure CreateDocumentAttachmentWithContent(var DocumentAttachment: Record "Document Attachment")
    var
        TempBlob: Codeunit "Temp Blob";
        InStream: InStream;
        OutStream: OutStream;
    begin
        TempBlob.CreateOutStream(OutStream, TextEncoding::UTF8);
        OutStream.WriteText('Test content for attachment ' + Any.AlphanumericText(10));
        TempBlob.CreateInStream(InStream);

        DocumentAttachment.Init();
        DocumentAttachment.ID := Any.IntegerInRange(10000, 99999);
        DocumentAttachment."Table ID" := Database::"Document Attachment";
        DocumentAttachment."No." := CopyStr(Any.AlphanumericText(20), 1, 20);
        DocumentAttachment."File Name" := 'TestFile_' + CopyStr(Any.AlphanumericText(5), 1, 5);
        DocumentAttachment."File Extension" := 'txt';
        DocumentAttachment."Stored Internally" := true;
        DocumentAttachment.Insert(false);
        DocumentAttachment.ImportAttachment(InStream, DocumentAttachment."File Name" + '.txt');
        DocumentAttachment.Modify(false);
    end;

    local procedure ClearStoredInternally(var DocumentAttachment: Record "Document Attachment")
    begin
        // Mirrors attachments that existed before the app was installed. InitValue does not apply to them.
        DocumentAttachment."Stored Internally" := false;
        DocumentAttachment.Modify(false);
        RefreshAttachment(DocumentAttachment);
    end;

    local procedure DeleteStoredInternallyUpgradeTag()
    var
        DAExtStorageUpgrade: Codeunit "DA Ext. Storage Upgrade";
        UpgradeTag: Codeunit "Upgrade Tag";
        UpgradeTagLibrary: Codeunit "Upgrade Tag Library";
    begin
        if UpgradeTag.HasUpgradeTag(DAExtStorageUpgrade.GetStoredInternallyUpgradeTag()) then
            UpgradeTagLibrary.DeleteUpgradeTag(DAExtStorageUpgrade.GetStoredInternallyUpgradeTag(), CopyStr(CompanyName(), 1, 30));
    end;

    local procedure CreateNamedDocumentAttachment(var DocumentAttachment: Record "Document Attachment"; FileName: Text; FileExtension: Text)
    begin
        CreateDocumentAttachmentWithContent(DocumentAttachment);
        DocumentAttachment."File Name" := CopyStr(FileName, 1, MaxStrLen(DocumentAttachment."File Name"));
        DocumentAttachment."File Extension" := CopyStr(FileExtension, 1, MaxStrLen(DocumentAttachment."File Extension"));
        DocumentAttachment.Modify();
    end;

    local procedure GetAttachmentContent(DocumentAttachment: Record "Document Attachment") Content: Text
    var
        TempBlob: Codeunit "Temp Blob";
        InStream: InStream;
        OutStream: OutStream;
    begin
        TempBlob.CreateOutStream(OutStream);
        DocumentAttachment.ExportToStream(OutStream);
        TempBlob.CreateInStream(InStream, TextEncoding::UTF8);
        InStream.ReadText(Content);
    end;

    local procedure VerifyTableFolderRoundTrip(RootFolder: Text)
    var
        DocumentAttachment: Record "Document Attachment";
        DAExternalStorageSetup: Record "DA External Storage Setup";
        DAExternalStorageImpl: Codeunit "DA External Storage Impl.";
        ExpectedFolder: Text;
        OriginalContent: Text;
        SavedPath: Text;
    begin
        DAExternalStorageSetup.Get();
        DAExternalStorageSetup."Root Folder" := CopyStr(RootFolder, 1, MaxStrLen(DAExternalStorageSetup."Root Folder"));
        DAExternalStorageSetup.Modify();
        CreateDocumentAttachmentWithContent(DocumentAttachment);
        DocumentAttachment.Rename(Database::"Purch. Cr. Memo Hdr.", DocumentAttachment."No.",
            DocumentAttachment."Document Type", DocumentAttachment."Line No.", DocumentAttachment.ID);
        OriginalContent := GetAttachmentContent(DocumentAttachment);
        ExpectedFolder := DAExternalStorageImpl.GetCurrentEnvironmentHash() + '/Purch._Cr._Memo_Hdr';
        if RootFolder <> '' then
            ExpectedFolder := DelChr(RootFolder, '>', '/') + '/' + ExpectedFolder;

        Assert.IsTrue(DAExternalStorageImpl.UploadToExternalStorage(DocumentAttachment), 'The posted credit memo attachment must upload');
        RefreshAttachment(DocumentAttachment);
        SavedPath := DocumentAttachment."External File Path";
        Assert.AreEqual(ExpectedFolder, FileConnectorMock.GetLastDirectoryExistsPath(), 'Lookup must use the normalized folder');
        Assert.AreEqual(ExpectedFolder, FileConnectorMock.GetLastCreatedDirectoryPath(), 'Creation must use the normalized folder');
        Assert.IsTrue(SavedPath.StartsWith(ExpectedFolder + '/'), 'Upload must use the same normalized folder');
        Assert.IsTrue(DAExternalStorageImpl.DeleteFromInternalStorage(DocumentAttachment), 'Remove internal content before readback');
        Assert.IsTrue(DAExternalStorageImpl.DownloadFromExternalStorageToInternal(DocumentAttachment), 'Readback must use the uploaded path');
        RefreshAttachment(DocumentAttachment);
        Assert.AreEqual(SavedPath, DocumentAttachment."External File Path", 'Readback must preserve the saved path');
        Assert.AreEqual(OriginalContent, GetAttachmentContent(DocumentAttachment), 'The uploaded content must round-trip');
    end;

    local procedure VerifyFileNameRoundTrip(FileName: Text; FileExtension: Text): Text
    var
        DocumentAttachment: Record "Document Attachment";
        DAExternalStorageImpl: Codeunit "DA External Storage Impl.";
        OriginalContent: Text;
        PathParts: List of [Text];
        FileNamePart: Text;
    begin
        CreateNamedDocumentAttachment(DocumentAttachment, FileName, FileExtension);
        OriginalContent := GetAttachmentContent(DocumentAttachment);

        Assert.IsTrue(DAExternalStorageImpl.UploadToExternalStorage(DocumentAttachment), 'Upload should succeed for ' + FileName);

        RefreshAttachment(DocumentAttachment);
        Assert.AreEqual(FileName, DocumentAttachment."File Name", 'Upload must preserve the original filename');
        Assert.AreEqual(FileExtension, DocumentAttachment."File Extension", 'Upload must preserve the original extension');
        PathParts := DocumentAttachment."External File Path".Split('/');
        Assert.AreEqual(3, PathParts.Count(), 'A filename must not add path segments');
        Assert.AreEqual(DAExternalStorageImpl.GetCurrentEnvironmentHash(), PathParts.Get(1), 'The path must start with the environment folder');
        Assert.AreEqual('Document_Attachment', PathParts.Get(2), 'The table folder should be unchanged');
        FileNamePart := PathParts.Get(3);
        Assert.AreEqual(FileNamePart, DelChr(FileNamePart, '=', '"''<>/\|'), 'The filename must contain no invalid path characters');
        Assert.IsTrue(FileNamePart.StartsWith(DelChr(FileName, '=', '"''<>/\|') + '-'), 'The safe filename should retain the original valid characters');
        Assert.IsTrue(FileNamePart.EndsWith('.' + DelChr(FileExtension, '=', '"''<>/\|')), 'The safe extension should retain the original valid characters');

        Assert.IsTrue(DAExternalStorageImpl.DeleteFromInternalStorage(DocumentAttachment), 'Internal cleanup should succeed');
        Assert.IsFalse(DocumentAttachment."Document Reference ID".HasValue(), 'The round-trip must retrieve the external content');
        Assert.IsTrue(DAExternalStorageImpl.DownloadFromExternalStorageToInternal(DocumentAttachment), 'The attachment should be restored from its stored path');

        RefreshAttachment(DocumentAttachment);
        Assert.AreEqual(FileName, DocumentAttachment."File Name", 'Download must preserve the original filename');
        Assert.AreEqual(FileExtension, DocumentAttachment."File Extension", 'Download must preserve the original extension');
        Assert.IsTrue(DocumentAttachment."Stored Internally", 'The attachment should be restored internally');
        Assert.AreEqual(OriginalContent, GetAttachmentContent(DocumentAttachment), 'The original file content should survive the round-trip');
        exit(DocumentAttachment."External File Path");
    end;

    local procedure CreateCopyOfDocumentAttachment(var DocumentAttachment: Record "Document Attachment"; var CopiedDocumentAttachment: Record "Document Attachment")
    begin
        // Mirrors Document Attachment Mgmt, which copies attachments onto posted documents with
        // TransferFields. That copies the media reference itself, so both records end up sharing
        // a single Tenant Media row.
        CopiedDocumentAttachment.Init();
        CopiedDocumentAttachment.TransferFields(DocumentAttachment);
        CopiedDocumentAttachment.ID := DocumentAttachment.ID + 1;
        CopiedDocumentAttachment."No." := CopyStr(Any.AlphanumericText(20), 1, 20);
        CopiedDocumentAttachment.Insert(false);

        Assert.AreEqual(
            DocumentAttachment."Document Reference ID".MediaId(),
            CopiedDocumentAttachment."Document Reference ID".MediaId(),
            'The copied attachment is expected to share the media of the attachment it was copied from');
    end;

    local procedure CreateExternallyStoredDocument(var DocumentAttachment: Record "Document Attachment")
    begin
        CreateDocumentAttachmentWithContent(DocumentAttachment);
        DocumentAttachment."Stored Externally" := true;
        DocumentAttachment."External File Path" := 'test/environment/Document_Attachment/file-' + Format(CreateGuid()) + '.txt';
        DocumentAttachment."External Upload Date" := CurrentDateTime();
        DocumentAttachment.Modify();
        RefreshAttachment(DocumentAttachment);
    end;

    local procedure CreateExternallyStoredOnlyDocument(var DocumentAttachment: Record "Document Attachment")
    begin
        DocumentAttachment.Init();
        DocumentAttachment.ID := Any.IntegerInRange(10000, 99999);
        DocumentAttachment."Table ID" := Database::"Document Attachment";
        DocumentAttachment."No." := CopyStr(Any.AlphanumericText(20), 1, 20);
        DocumentAttachment."File Name" := 'TestFile';
        DocumentAttachment."File Extension" := 'txt';
        DocumentAttachment."Stored Externally" := true;
        DocumentAttachment."Stored Internally" := false;
        DocumentAttachment."External File Path" := 'test/path/file.txt';
        DocumentAttachment.Insert(false);
    end;

    local procedure RefreshAttachment(var DocumentAttachment: Record "Document Attachment")
    begin
        DocumentAttachment.Get(
            DocumentAttachment."Table ID",
            DocumentAttachment."No.",
            DocumentAttachment."Document Type",
            DocumentAttachment."Line No.",
            DocumentAttachment.ID);
    end;

    local procedure ExternalFileExists(ExternalFilePath: Text): Boolean
    var
        ExternalFileStorage: Codeunit "External File Storage";
    begin
        ExternalFileStorage.Initialize(Enum::"File Scenario"::"Doc. Attach. - External Storage");
        exit(ExternalFileStorage.FileExists(ExternalFilePath));
    end;

    local procedure VerifyRegisteredFailure(RegisterID: Guid; DocumentAttachment: Record "Document Attachment"; FileName: Text; Reason: Text)
    var
        ErrorMessage: Record "Error Message";
    begin
        ErrorMessage.SetRange("Register ID", RegisterID);
        ErrorMessage.SetRange("Record ID", DocumentAttachment.RecordId());
        Assert.AreEqual(1, ErrorMessage.Count(), 'Each failed attachment should be registered exactly once');
        ErrorMessage.FindFirst();
        Assert.AreEqual(ErrorMessage."Message Type"::Error, ErrorMessage."Message Type", 'The failure should be registered as an error');
        Assert.IsTrue(ErrorMessage."Message".Contains(FileName), 'The registered failure should identify the attachment');
        Assert.IsTrue(ErrorMessage."Message".Contains(Reason), 'The registered failure should include the specific reason');
    end;

    local procedure GetRetainedUploadPath(RegisterID: Guid; DocumentAttachment: Record "Document Attachment"): Text
    var
        ErrorMessage: Record "Error Message";
        PathStart: Integer;
        PathEnd: Integer;
        PathPrefixTok: Label 'The external file at ', Locked = true;
        PathSuffixTok: Label ' was retained because the attachment update failed.', Locked = true;
    begin
        ErrorMessage.SetRange("Register ID", RegisterID);
        ErrorMessage.SetRange("Record ID", DocumentAttachment.RecordId());
        ErrorMessage.FindFirst();
        PathStart := StrPos(ErrorMessage."Message", PathPrefixTok);
        PathEnd := StrPos(ErrorMessage."Message", PathSuffixTok);
        Assert.IsTrue(PathStart > 0, 'The registered failure should explain retention and identify the created path');
        Assert.IsTrue(PathEnd > PathStart, 'The retained path should be recorded for recovery');
        PathStart += StrLen(PathPrefixTok);
        exit(CopyStr(ErrorMessage."Message", PathStart, PathEnd - PathStart));
    end;

    local procedure CountAttachmentsPendingUpload(): Integer
    var
        DocumentAttachment: Record "Document Attachment";
    begin
        DocumentAttachment.SetRange("Stored Externally", false);
        exit(DocumentAttachment.Count());
    end;

    [ModalPageHandler]
    procedure SelectRootFolderHandler(var StorageBrowser: TestPage "Storage Browser")
    begin
        Assert.IsFalse(StorageBrowser.GoToKey(Enum::"Ext. File Storage File Type"::File, 'Test.pdf'), 'The folder picker should not list files.');
        Assert.IsTrue(StorageBrowser.GoToKey(Enum::"Ext. File Storage File Type"::Directory, 'Test Folder'), 'The root should contain the test directory.');
        StorageBrowser.OK().Invoke();
    end;

    [ConfirmHandler]
    procedure ConfirmYesHandler(Question: Text[1024]; var Reply: Boolean)
    begin
        Reply := true;
    end;

    [MessageHandler]
    procedure RetirementBlockedMessageHandler(Message: Text[1024])
    begin
        Assert.IsTrue(StrPos(Message, '0 external reference(s) retired locally') > 0, 'The action must not claim a successful retirement');
        Assert.IsTrue(StrPos(Message, '1 reference(s) could not be retired') > 0, 'The action must report blocked retirement');
        Assert.IsTrue(StrPos(Message, 'nonempty internal content') > 0, 'The action must explain missing actual internal content');
    end;

    [MessageHandler]
    procedure ReferenceRetiredMessageHandler(Message: Text[1024])
    begin
        Assert.IsTrue(StrPos(Message, '1 external reference(s) retired locally') > 0, 'The action must report local retirement');
        Assert.IsTrue(StrPos(Message, 'remote files were retained') > 0, 'The action must not claim remote deletion');
    end;

    [RequestPageHandler]
    procedure MoveToInternalRequestPageHandler(var ExternalStorageSync: TestRequestPage "DA External Storage Sync")
    begin
        ExternalStorageSync.SyncDirectionField.SetValue(1);
        ExternalStorageSync.OperationField.SetValue(1);
        ExternalStorageSync.OK().Invoke();
    end;

    [MessageHandler]
    procedure SyncRetirementMessageHandler(Message: Text[1024])
    begin
        Assert.IsTrue(StrPos(Message, 'Processed 1 attachments successfully. 0 failed.') > 0, 'External retention must not be counted as a failed internal restore');
        Assert.IsTrue(StrPos(Message, 'Remote files for 1 attachment(s) were retained') > 0, 'The report must distinguish remote safety copies');
        Assert.IsTrue(StrPos(Message, '1 external reference(s) were retired locally') > 0, 'The report must distinguish local retirement');
    end;

    [RequestPageHandler]
    procedure CopyToInternalRequestPageHandler(var ExternalStorageSync: TestRequestPage "DA External Storage Sync")
    begin
        ExternalStorageSync.SyncDirectionField.SetValue(1);
        ExternalStorageSync.OperationField.SetValue(0);
        ExternalStorageSync.OK().Invoke();
    end;

    [MessageHandler]
    procedure SyncCopyMessageHandler(Message: Text[1024])
    begin
        Assert.IsTrue(StrPos(Message, 'Processed 1 attachments successfully. 0 failed.') > 0, 'Copy must succeed without retiring the external reference');
        Assert.IsTrue(StrPos(Message, 'retired') = 0, 'Copy must not report retirement');
    end;

    [ConfirmHandler]
    procedure LifecycleConfirmHandler(Question: Text[1024]; var Reply: Boolean)
    begin
        Reply := StrPos(LowerCase(Question), 'configure external storage settings') = 0;
    end;

    [RequestPageHandler]
    procedure StorageSyncRequestPageHandler(var StorageSync: TestRequestPage "DA External Storage Sync")
    begin
        if SyncToInternalStorage then
            StorageSync.SyncDirectionField.SetValue('To Internal Storage')
        else
            StorageSync.SyncDirectionField.SetValue('To External Storage');
        if MoveAttachments then
            StorageSync.OperationField.SetValue('Move')
        else
            StorageSync.OperationField.SetValue('Copy');
        if not SyncToInternalStorage then
            StorageSync.MaxRecordsToProcessField.SetValue(SyncMaxRecordsToProcess);
        StorageSync.OK().Invoke();
    end;

    [MessageHandler]
    procedure SyncSummaryMessageHandler(Message: Text[1024])
    begin
        Assert.AreEqual(ExpectedSyncSummary, Message, 'The sync summary should count successful and failed attachments');
    end;

    #endregion
}
