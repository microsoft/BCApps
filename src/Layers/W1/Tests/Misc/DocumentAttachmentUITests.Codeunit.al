codeunit 134787 "Document Attachment UI Tests"
{
    Subtype = Test;
    TestPermissions = Disabled;

    var
        Assert: Codeunit Assert;
        LibraryERM: Codeunit "Library - ERM";
        LibraryTestInitialize: Codeunit "Library - Test Initialize";
        LibraryVariableStorage: Codeunit "Library - Variable Storage";
        isInitialized: Boolean;
        FirstAttachmentFileNameMismatchErr: Label 'First file name not equal to saved attachment.';
        OpenInDetailNotEnabledErr: Label 'OpenInDetail button must be enabled in FactBox %1 of page %2', Comment = '%1=FactBox PageName, %2= PageName';
        SecondAttachmentFileNameMismatchErr: Label 'Second file name not equal to saved attachment.';

    [Test]
    procedure BankAccountCardAttachedDocumentsFactbox()
    var
        BankAccount: Record "Bank Account";
        RecRef: RecordRef;
        BankAccountCard: TestPage "Bank Account Card";
    begin
        // [FEATURE] [Document Attachment] [UI]
        // [SCENARIO 14733] The Documents factbox on the Bank Account Card shows the attachments of the Bank Account
        Initialize();

        // [GIVEN] Bank Account with two attachments
        LibraryERM.CreateBankAccount(BankAccount);
        RecRef.GetTable(BankAccount);
        CreateDocAttach(RecRef, 'ba1.jpeg');
        CreateDocAttach(RecRef, 'ba2.jpeg');

        // [WHEN] The Bank Account Card is opened
        BankAccountCard.OpenView();
        BankAccountCard.GoToRecord(BankAccount);

        // [THEN] The factbox lists both attachments, and the actions are available
        Assert.IsTrue(BankAccountCard."Attached Documents List".OpenInDetail.Enabled(), StrSubstNo(OpenInDetailNotEnabledErr, BankAccountCard."Attached Documents List".Caption, BankAccountCard.Caption));
        Assert.IsTrue(BankAccountCard."Attached Documents List".First(), 'Move to first record failed.');
        Assert.AreEqual('ba1', BankAccountCard."Attached Documents List".Name.Value(), FirstAttachmentFileNameMismatchErr);
        Assert.AreEqual('jpeg', BankAccountCard."Attached Documents List"."File Extension".Value(), 'Unexpected file extension');
        Assert.IsTrue(BankAccountCard."Attached Documents List".DownloadInRepeater.Enabled(), 'DownloadInRepeater button must be enabled');
        Assert.IsTrue(BankAccountCard."Attached Documents List".Next(), 'Move to second record failed.');
        Assert.AreEqual('ba2', BankAccountCard."Attached Documents List".Name.Value(), SecondAttachmentFileNameMismatchErr);
        Assert.IsFalse(BankAccountCard."Attached Documents List".Next(), 'Only two attachments were expected.');
    end;

    [Test]
    procedure BankAccountListAttachedDocumentsFactbox()
    var
        BankAccount: Record "Bank Account";
        OtherBankAccount: Record "Bank Account";
        RecRef: RecordRef;
        BankAccountList: TestPage "Bank Account List";
    begin
        // [FEATURE] [Document Attachment] [UI]
        // [SCENARIO 14733] The Documents factbox on the Bank Account List follows the selected Bank Account
        Initialize();

        // [GIVEN] Two Bank Accounts with one attachment each
        LibraryERM.CreateBankAccount(BankAccount);
        RecRef.GetTable(BankAccount);
        CreateDocAttach(RecRef, 'ba1.jpeg');
        LibraryERM.CreateBankAccount(OtherBankAccount);
        RecRef.GetTable(OtherBankAccount);
        CreateDocAttach(RecRef, 'bb1.jpeg');

        // [WHEN] The Bank Account List is opened and each Bank Account is selected
        BankAccountList.OpenView();
        BankAccountList.GoToRecord(BankAccount);

        // [THEN] The factbox shows only the attachment of the selected Bank Account
        Assert.IsTrue(BankAccountList."Attached Documents List".First(), 'Move to first record failed.');
        Assert.AreEqual('ba1', BankAccountList."Attached Documents List".Name.Value(), FirstAttachmentFileNameMismatchErr);
        Assert.IsFalse(BankAccountList."Attached Documents List".Next(), 'Only one attachment was expected.');

        BankAccountList.GoToRecord(OtherBankAccount);
        Assert.IsTrue(BankAccountList."Attached Documents List".First(), 'Move to first record failed.');
        Assert.AreEqual('bb1', BankAccountList."Attached Documents List".Name.Value(), FirstAttachmentFileNameMismatchErr);
        Assert.IsFalse(BankAccountList."Attached Documents List".Next(), 'Only one attachment was expected.');
    end;

    [Test]
    [HandlerFunctions('DocumentAttachmentDetailsMPH')]
    procedure BankAccountShowDetailsOpensAttachedDocuments()
    var
        BankAccount: Record "Bank Account";
        RecRef: RecordRef;
        BankAccountCard: TestPage "Bank Account Card";
    begin
        // [FEATURE] [Document Attachment] [UI]
        // [SCENARIO 14733] "Show details" on the Documents factbox opens the attachments of the Bank Account
        Initialize();

        // [GIVEN] Bank Account with an attachment, shown on the Bank Account Card
        LibraryERM.CreateBankAccount(BankAccount);
        RecRef.GetTable(BankAccount);
        CreateDocAttach(RecRef, 'ba1.jpeg');
        BankAccountCard.OpenView();
        BankAccountCard.GoToRecord(BankAccount);

        // [WHEN] Show details is invoked on the Documents factbox
        BankAccountCard."Attached Documents List".OpenInDetail.Invoke();
        BankAccountCard.Close();

        // [THEN] The details page opens on the attachment of the Bank Account
        Assert.AreEqual('ba1', LibraryVariableStorage.DequeueText(), 'The details page must open on the attachment of the Bank Account.');
    end;

    local procedure Initialize()
    var
        LibraryERMCountryData: Codeunit "Library - ERM Country Data";
    begin
        LibraryTestInitialize.OnTestInitialize(Codeunit::"Document Attachment UI Tests");

        LibraryVariableStorage.Clear();
        if isInitialized then
            exit;

        LibraryERMCountryData.CreateVATData();
        LibraryERMCountryData.UpdateGeneralLedgerSetup();
        isInitialized := true;
        Commit();
    end;

    local procedure CreateDocAttach(RecRef: RecordRef; FileName: Text[250])
    var
        DocumentAttachment: Record "Document Attachment";
        TempBlob: Codeunit "Temp Blob";
    begin
        CreateTempBLOBWithJpegImage(TempBlob);
        DocumentAttachment.Init();
        DocumentAttachment.SaveAttachment(RecRef, FileName, TempBlob);
    end;

    local procedure CreateTempBLOBWithJpegImage(var TempBlob: Codeunit "Temp Blob")
    var
        ImageFormat: DotNet ImageFormat;
        Bitmap: DotNet Bitmap;
        InStr: InStream;
    begin
        TempBlob.CreateInStream(InStr);
        Bitmap := Bitmap.Bitmap(1, 1);
        Bitmap.Save(InStr, ImageFormat.Jpeg);
        Bitmap.Dispose();
    end;

    [ModalPageHandler]
    [Scope('OnPrem')]
    procedure DocumentAttachmentDetailsMPH(var DocumentAttachmentDetails: TestPage "Document Attachment Details")
    begin
        LibraryVariableStorage.Enqueue(Format(DocumentAttachmentDetails.Name));
        DocumentAttachmentDetails.OK().Invoke();
    end;
}
