codeunit 134787 "Pstd. Sales Inv. Attach. Tests"
{
    Subtype = Test;
    TestPermissions = Disabled;
    EventSubscriberInstance = Manual;

    trigger OnRun()
    begin
        // [FEATURE] [Document Attachment] [Posted Sales Invoice]
    end;

    var
        Assert: Codeunit Assert;
        LibraryUtility: Codeunit "Library - Utility";
        DownloadedContent: Text;
        DownloadedFileName: Text;
        AttachmentNotAvailableErr: Label 'The attachment is no longer available.', Locked = true;

    [Test]
    procedure ListShowsHeaderAttachmentsOfAllInvoicesInUserFilters()
    var
        Customer: array[2] of Code[20];
        InvoiceNo: array[3] of Code[20];
        PostedSalesInvoices: TestPage "Posted Sales Invoices";
        PostedSalesInvAttachments: TestPage "Posted Sales Inv. Attachments";
    begin
        // [SCENARIO 15308] The list shows the header attachments of every invoice in the filtered list, not only of the selected one.
        Initialize();

        // [GIVEN] Two invoices of customer "A" and one of customer "B", each with an attachment
        Customer[1] := CreateCustomerNo();
        Customer[2] := CreateCustomerNo();
        InvoiceNo[1] := CreateInvoiceWithAttachment(Customer[1], 'first');
        InvoiceNo[2] := CreateInvoiceWithAttachment(Customer[1], 'second');
        InvoiceNo[3] := CreateInvoiceWithAttachment(Customer[2], 'other');

        // [GIVEN] Attachments of an invoice line, of a customer and of an invoice that does not exist, all with the same "No."
        CreateAttachment(Database::"Sales Invoice Line", InvoiceNo[1], 'line', 'pdf');
        CreateAttachment(Database::Customer, InvoiceNo[1], 'customer', 'pdf');
        CreateAttachment(Database::"Sales Invoice Header", CopyStr(Customer[1] + '-X', 1, 20), 'orphan', 'pdf');

        // [WHEN] The list is filtered on customer "A" and one invoice is selected
        PostedSalesInvoices.OpenView();
        PostedSalesInvoices.Filter.SetFilter("Sell-to Customer No.", Customer[1]);
        PostedSalesInvoices.First();
        PostedSalesInvAttachments.Trap();
        PostedSalesInvoices.ViewRelatedAttachments.Invoke();

        // [THEN] Only the header attachments of both invoices of customer "A" are listed
        VerifyListedFiles(PostedSalesInvAttachments, InvoiceNo[1] + '|first;' + InvoiceNo[2] + '|second');
    end;

    [Test]
    procedure ListWithoutUserFiltersShowsAttachmentsOfEveryInvoiceInPage()
    var
        InvoiceNo: array[2] of Code[20];
        PostedSalesInvoices: TestPage "Posted Sales Invoices";
        PostedSalesInvAttachments: TestPage "Posted Sales Inv. Attachments";
    begin
        // [SCENARIO 15308] Without user filters the list shows the attachments of the invoices in the page, never orphans.
        Initialize();
        InvoiceNo[1] := CreateInvoiceWithAttachment(CreateCustomerNo(), 'first');
        InvoiceNo[2] := CreateInvoiceWithAttachment(CreateCustomerNo(), 'second');
        CreateAttachment(Database::"Sales Invoice Header", CreateCustomerNo(), 'orphan', 'pdf');

        PostedSalesInvoices.OpenView();
        PostedSalesInvAttachments.Trap();
        PostedSalesInvoices.ViewRelatedAttachments.Invoke();

        VerifyListedFiles(PostedSalesInvAttachments, InvoiceNo[1] + '|first;' + InvoiceNo[2] + '|second');
    end;

    [Test]
    procedure ListOfEmptyViewIsEmpty()
    var
        PostedSalesInvoices: TestPage "Posted Sales Invoices";
        PostedSalesInvAttachments: TestPage "Posted Sales Inv. Attachments";
    begin
        // [SCENARIO 15308] An empty source view never falls back to all attachments.
        Initialize();
        CreateInvoiceWithAttachment(CreateCustomerNo(), 'first');

        PostedSalesInvoices.OpenView();
        PostedSalesInvoices.Filter.SetFilter("Sell-to Customer No.", CreateCustomerNo());
        PostedSalesInvAttachments.Trap();
        PostedSalesInvoices.ViewRelatedAttachments.Invoke();

        Assert.IsFalse(PostedSalesInvAttachments.First(), 'No attachment must be listed');
    end;

    [Test]
    procedure FiltersInOtherFilterGroupsIntersectWithUserFilters()
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        CustomerNo: Code[20];
        InvoiceNo: array[3] of Code[20];
        PaddingInvoiceNo: array[3] of Code[20];
        i: Integer;
        PostedSalesInvoices: TestPage "Posted Sales Invoices";
        PostedSalesInvAttachments: TestPage "Posted Sales Inv. Attachments";
    begin
        // [SCENARIO 15308] A filter on "No." set by a caller is neither replaced nor widened by a user filter on "No.".
        Initialize();
        CustomerNo := CreateCustomerNo();
        InvoiceNo[1] := CreateInvoiceWithAttachment(CustomerNo, 'first');
        InvoiceNo[2] := CreateInvoiceWithAttachment(CustomerNo, 'second');
        InvoiceNo[3] := CreateInvoiceWithAttachment(CustomerNo, 'third');

        // [GIVEN] The list is opened with invoices 1 and 2 in filter group 2
        SalesInvoiceHeader.FilterGroup(2);
        SalesInvoiceHeader.SetFilter("No.", '%1|%2', InvoiceNo[1], InvoiceNo[2]);
        SalesInvoiceHeader.FilterGroup(0);
        PostedSalesInvoices.Trap();
        Page.Run(Page::"Posted Sales Invoices", SalesInvoiceHeader);

        // [GIVEN] The user filters on invoices 2 and 3
        PostedSalesInvoices.Filter.SetFilter("No.", StrSubstNo('%1|%2', InvoiceNo[2], InvoiceNo[3]));

        // [WHEN] The attachment list is opened
        PostedSalesInvAttachments.Trap();
        PostedSalesInvoices.ViewRelatedAttachments.Invoke();

        // [THEN] Only the attachment of invoice 2 is listed
        VerifyListedFiles(PostedSalesInvAttachments, InvoiceNo[2] + '|second');

        // [THEN] The same holds when collecting directly, with invoices without attachments also in the two filters
        for i := 1 to 3 do
            PaddingInvoiceNo[i] := CreateInvoice(CustomerNo);
        SalesInvoiceHeader.Reset();
        SalesInvoiceHeader.FilterGroup(2);
        SalesInvoiceHeader.SetFilter(
            "No.", '%1|%2|%3|%4|%5', InvoiceNo[1], InvoiceNo[2], PaddingInvoiceNo[1], PaddingInvoiceNo[2], PaddingInvoiceNo[3]);
        SalesInvoiceHeader.FilterGroup(0);
        SalesInvoiceHeader.SetFilter(
            "No.", '%1|%2|%3|%4|%5', InvoiceNo[2], InvoiceNo[3], PaddingInvoiceNo[1], PaddingInvoiceNo[2], PaddingInvoiceNo[3]);
        VerifyCollected(SalesInvoiceHeader, InvoiceNo[2]);
    end;

    [Test]
    procedure ListRespectsResponsibilityCenter()
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        InvoiceNo: array[2] of Code[20];
        RespCenter: array[2] of Code[10];
        i: Integer;
        PostedSalesInvoices: TestPage "Posted Sales Invoices";
        PostedSalesInvAttachments: TestPage "Posted Sales Inv. Attachments";
    begin
        // [SCENARIO 15308] Invoices of other responsibility centers are excluded, also when the caller applied no restriction.
        Initialize();
        RespCenter[1] := CreateRespCenterCode();
        RespCenter[2] := CreateRespCenterCode();
        InvoiceNo[1] := CreateInvoiceWithAttachment(CreateCustomerNo(), 'own');
        InvoiceNo[2] := CreateInvoiceWithAttachment(CreateCustomerNo(), 'foreign');
        SetRespCenter(InvoiceNo[1], RespCenter[1]);
        SetRespCenter(InvoiceNo[2], RespCenter[2]);
        SetUserSalesRespCenter(RespCenter[1]);

        PostedSalesInvoices.OpenView();
        PostedSalesInvAttachments.Trap();
        PostedSalesInvoices.ViewRelatedAttachments.Invoke();
        VerifyListedFiles(PostedSalesInvAttachments, InvoiceNo[1] + '|own');

        // [THEN] A user filter on the other responsibility center gives an empty list
        PostedSalesInvoices.Filter.SetFilter("No.", InvoiceNo[2]);
        PostedSalesInvAttachments.Trap();
        PostedSalesInvoices.ViewRelatedAttachments.Invoke();
        Assert.IsFalse(PostedSalesInvAttachments.First(), 'The other responsibility center must stay hidden');

        // [THEN] The restriction is applied to a source record without it
        for i := 1 to 3 do
            SetRespCenter(CreateInvoice(CreateCustomerNo()), RespCenter[1]);
        SalesInvoiceHeader.SetFilter("Responsibility Center", '%1|%2', RespCenter[1], RespCenter[2]);
        VerifyCollected(SalesInvoiceHeader, InvoiceNo[1]);
    end;

    [Test]
    procedure ListOfMarkedViewShowsOnlyMarkedInvoices()
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        CustomerNo: Code[20];
        InvoiceNo: array[2] of Code[20];
        i: Integer;
    begin
        // [SCENARIO 15308] Marks of the source record are kept.
        Initialize();
        CustomerNo := CreateCustomerNo();
        InvoiceNo[1] := CreateInvoiceWithAttachment(CustomerNo, 'first');
        InvoiceNo[2] := CreateInvoiceWithAttachment(CustomerNo, 'second');
        SalesInvoiceHeader.Get(InvoiceNo[2]);
        SalesInvoiceHeader.Mark(true);
        for i := 1 to 2 do begin
            SalesInvoiceHeader.Get(CreateInvoice(CustomerNo));
            SalesInvoiceHeader.Mark(true);
        end;
        SalesInvoiceHeader.MarkedOnly(true);

        VerifyCollected(SalesInvoiceHeader, InvoiceNo[2]);
    end;

    [Test]
    procedure DownloadReturnsContentOfSelectedAttachment()
    var
        PstdSalesInvAttachTests: Codeunit "Pstd. Sales Inv. Attach. Tests";
        CustomerNo: Code[20];
        PostedSalesInvoices: TestPage "Posted Sales Invoices";
        PostedSalesInvAttachments: TestPage "Posted Sales Inv. Attachments";
    begin
        // [SCENARIO 15308] Download and view follow the rules of the standard attachment factbox.
        Initialize();
        CustomerNo := CreateCustomerNo();
        CreateInvoiceWithAttachment(CustomerNo, 'first');
        CreateAttachment(Database::"Sales Invoice Header", CreateInvoice(CustomerNo), 'notes', 'txt');

        PostedSalesInvoices.OpenView();
        PostedSalesInvoices.Filter.SetFilter("Sell-to Customer No.", CustomerNo);
        PostedSalesInvAttachments.Trap();
        PostedSalesInvoices.ViewRelatedAttachments.Invoke();

        // [THEN] The list is read-only and view is only enabled for file types that the viewer supports
        Assert.IsFalse(PostedSalesInvAttachments.Editable(), 'The list must be read-only');
        PostedSalesInvAttachments.Filter.SetFilter("File Extension", 'pdf');
        PostedSalesInvAttachments.First();
        Assert.IsTrue(PostedSalesInvAttachments.OpenInFileViewer.Enabled(), 'View must be enabled for pdf');
        PostedSalesInvAttachments.Filter.SetFilter("File Extension", 'txt');
        PostedSalesInvAttachments.First();
        Assert.IsFalse(PostedSalesInvAttachments.OpenInFileViewer.Enabled(), 'View must be disabled for txt');
        Assert.IsTrue(PostedSalesInvAttachments.DownloadInRepeater.Enabled(), 'Download must be enabled');

        BindSubscription(PstdSalesInvAttachTests);
        PostedSalesInvAttachments.DownloadInRepeater.Invoke();
        UnbindSubscription(PstdSalesInvAttachTests);

        Assert.AreEqual('notes.txt', PstdSalesInvAttachTests.GetDownloadedFileName(), 'Wrong file name');
        Assert.AreEqual('Content of notes', PstdSalesInvAttachTests.GetDownloadedContent(), 'Wrong content');
    end;

    [Test]
    procedure DownloadOfDeletedAttachmentFails()
    var
        DocumentAttachment: Record "Document Attachment";
        CustomerNo: Code[20];
        InvoiceNo: Code[20];
        PostedSalesInvoices: TestPage "Posted Sales Invoices";
        PostedSalesInvAttachments: TestPage "Posted Sales Inv. Attachments";
    begin
        // [SCENARIO 15308] A listed attachment that was deleted cannot be downloaded.
        Initialize();
        CustomerNo := CreateCustomerNo();
        InvoiceNo := CreateInvoiceWithAttachment(CustomerNo, 'first');

        PostedSalesInvoices.OpenView();
        PostedSalesInvoices.Filter.SetFilter("Sell-to Customer No.", CustomerNo);
        PostedSalesInvAttachments.Trap();
        PostedSalesInvoices.ViewRelatedAttachments.Invoke();
        PostedSalesInvAttachments.First();

        DocumentAttachment.SetRange("No.", InvoiceNo);
        DocumentAttachment.DeleteAll();

        asserterror PostedSalesInvAttachments.DownloadInRepeater.Invoke();
        Assert.ExpectedError(AttachmentNotAvailableErr);
    end;

    [Test]
    procedure AttachmentOfInvoiceThatLeftTheViewIsNotAvailable()
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        DocumentAttachment: Record "Document Attachment";
        TempDocumentAttachment: Record "Document Attachment" temporary;
        PostedSalesInvAttachMgt: Codeunit "Posted Sales Inv. Attach. Mgt.";
        CustomerNo: Code[20];
        InvoiceNo: Code[20];
    begin
        // [SCENARIO 15308] The source view is checked again before the content of an attachment is used.
        Initialize();
        CustomerNo := CreateCustomerNo();
        InvoiceNo := CreateInvoiceWithAttachment(CustomerNo, 'first');
        SalesInvoiceHeader.SetRange("Sell-to Customer No.", CustomerNo);
        PostedSalesInvAttachMgt.SetSourceView(SalesInvoiceHeader);
        PostedSalesInvAttachMgt.CollectAttachments(TempDocumentAttachment);
        TempDocumentAttachment.FindFirst();
        Assert.IsTrue(PostedSalesInvAttachMgt.FindAttachment(TempDocumentAttachment, DocumentAttachment), 'Must be available');

        SalesInvoiceHeader.Get(InvoiceNo);
        SalesInvoiceHeader."Sell-to Customer No." := CreateCustomerNo();
        SalesInvoiceHeader.Modify();

        asserterror PostedSalesInvAttachMgt.GetAttachmentWithContent(TempDocumentAttachment, DocumentAttachment);
        Assert.ExpectedError(AttachmentNotAvailableErr);
    end;

    [Test]
    procedure CollectingDoesNotQueryPerInvoice()
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        CustomerNo: Code[20];
        i: Integer;
        StatementsForFewInvoices: BigInteger;
        StatementsForManyInvoices: BigInteger;
    begin
        // [SCENARIO 15308] The attachments of a filtered list are read with a number of SQL statements that does not grow with the invoices.
        Initialize();
        CustomerNo := CreateCustomerNo();
        for i := 1 to 5 do
            CreateInvoiceWithAttachment(CustomerNo, 'file');
        SalesInvoiceHeader.SetRange("Sell-to Customer No.", CustomerNo);
        StatementsForFewInvoices := CountStatementsToCollect(SalesInvoiceHeader, 5);

        for i := 1 to 45 do
            CreateInvoiceWithAttachment(CustomerNo, 'file');
        StatementsForManyInvoices := CountStatementsToCollect(SalesInvoiceHeader, 50);

        Assert.AreEqual(StatementsForFewInvoices, StatementsForManyInvoices, 'The number of SQL statements must not depend on the number of invoices');
    end;

    [Test]
    procedure FlowFieldFilterLimitsAttachments()
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        CancelledDocument: Record "Cancelled Document";
        CustomerNo: Code[20];
        InvoiceNo: array[2] of Code[20];
    begin
        // [SCENARIO 15308] A filter on a FlowField of the list limits the attachments.
        Initialize();
        CustomerNo := CreateCustomerNo();
        InvoiceNo[1] := CreateInvoiceWithAttachment(CustomerNo, 'cancelled');
        InvoiceNo[2] := CreateInvoiceWithAttachment(CustomerNo, 'valid');
        CancelledDocument."Source ID" := Database::"Sales Invoice Header";
        CancelledDocument."Cancelled Doc. No." := InvoiceNo[1];
        CancelledDocument.Insert();

        SalesInvoiceHeader.SetRange("Sell-to Customer No.", CustomerNo);
        SalesInvoiceHeader.SetRange(Cancelled, true);
        VerifyCollected(SalesInvoiceHeader, InvoiceNo[1]);

        SalesInvoiceHeader.SetRange(Cancelled, false);
        VerifyCollected(SalesInvoiceHeader, InvoiceNo[2]);
    end;

    [Test]
    procedure FilterOnFieldOutsideTheListIsCheckedForAllInvoices()
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        CustomerNo: Code[20];
        City: Text[30];
        SpecialInvoiceNo: array[2] of Code[20];
        i: Integer;
    begin
        // [SCENARIO 15308] A filter that the query cannot apply is checked for more invoices than fit in one batch, and for invoice numbers with filter characters.
        Initialize();
        CustomerNo := CreateCustomerNo();
        City := CopyStr(CreateCustomerNo(), 1, MaxStrLen(City));

        // [GIVEN] 201 invoices of the customer in city "C", each with an attachment
        for i := 1 to 201 do
            SetSellToCity(CreateInvoiceWithAttachment(CustomerNo, 'in city'), City);

        // [GIVEN] Two invoices with filter characters in their numbers, one in city "C" and one outside it
        SpecialInvoiceNo[1] := CopyStr('A|B&C''D%1' + CustomerNo, 1, 20);
        SpecialInvoiceNo[2] := CopyStr('X..Y(Z)*' + CustomerNo, 1, 20);
        CreateInvoiceWithNo(SpecialInvoiceNo[1], CustomerNo);
        CreateInvoiceWithNo(SpecialInvoiceNo[2], CustomerNo);
        CreateAttachment(Database::"Sales Invoice Header", SpecialInvoiceNo[1], 'special in city', 'pdf');
        CreateAttachment(Database::"Sales Invoice Header", SpecialInvoiceNo[2], 'special outside', 'pdf');
        SetSellToCity(SpecialInvoiceNo[1], City);

        // [GIVEN] An invoice of the customer outside city "C" with an attachment
        CreateInvoiceWithAttachment(CustomerNo, 'outside');

        // [WHEN] The attachments are collected for the customer and city "C"
        SalesInvoiceHeader.SetRange("Sell-to Customer No.", CustomerNo);
        SalesInvoiceHeader.SetRange("Sell-to City", City);

        // [THEN] Exactly the attachments of the invoices in city "C" are collected, starting from the invoices of the small view
        VerifyCollectedInCity(SalesInvoiceHeader, SpecialInvoiceNo[1]);

        // [THEN] The same holds when the view has more invoices than are read first, so the collection starts from the attachments
        for i := 1 to 800 do
            SetSellToCity(CreateInvoice(CustomerNo), City);
        VerifyCollectedInCity(SalesInvoiceHeader, SpecialInvoiceNo[1]);
    end;

    local procedure VerifyCollectedInCity(var SalesInvoiceHeader: Record "Sales Invoice Header"; SpecialInvoiceNo: Code[20])
    var
        TempDocumentAttachment: Record "Document Attachment" temporary;
        PostedSalesInvAttachMgt: Codeunit "Posted Sales Inv. Attach. Mgt.";
    begin
        PostedSalesInvAttachMgt.SetSourceView(SalesInvoiceHeader);
        PostedSalesInvAttachMgt.CollectAttachments(TempDocumentAttachment);

        Assert.RecordCount(TempDocumentAttachment, 202);
        TempDocumentAttachment.SetRange("No.", SpecialInvoiceNo);
        Assert.RecordCount(TempDocumentAttachment, 1);
        TempDocumentAttachment.SetFilter("File Name", '%1|%2', 'outside', 'special outside');
        TempDocumentAttachment.SetRange("No.");
        Assert.RecordIsEmpty(TempDocumentAttachment);
    end;

    [Test]
    procedure SelectingRowsDoesNotQuery()
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempDocumentAttachment: Record "Document Attachment" temporary;
        PostedSalesInvAttachMgt: Codeunit "Posted Sales Inv. Attach. Mgt.";
        CustomerNo: Code[20];
        i: Integer;
        Statements: BigInteger;
    begin
        // [SCENARIO 15308] The content state of the rows is collected with the list, so selecting a row runs no SQL statements.
        Initialize();
        CustomerNo := CreateCustomerNo();
        for i := 1 to 3 do
            CreateInvoiceWithAttachment(CustomerNo, 'file');
        SalesInvoiceHeader.SetRange("Sell-to Customer No.", CustomerNo);
        PostedSalesInvAttachMgt.SetSourceView(SalesInvoiceHeader);
        PostedSalesInvAttachMgt.CollectAttachments(TempDocumentAttachment);
        Assert.RecordCount(TempDocumentAttachment, 3);

        Statements := SessionInformation.SqlStatementsExecuted();
        TempDocumentAttachment.FindSet();
        repeat
            Assert.IsTrue(PostedSalesInvAttachMgt.HasContent(TempDocumentAttachment), 'Must have content');
        until TempDocumentAttachment.Next() = 0;

        Assert.AreEqual(0, SessionInformation.SqlStatementsExecuted() - Statements, 'Reading the content state must not run SQL statements');
    end;

    [Test]
    procedure CopiesWithSameIDKeepTheirOwnContentState()
    var
        DocumentAttachment: Record "Document Attachment";
        CustomerNo: Code[20];
        InvoiceNo: Code[20];
        PostedSalesInvoices: TestPage "Posted Sales Invoices";
        PostedSalesInvAttachments: TestPage "Posted Sales Inv. Attachments";
    begin
        // [SCENARIO 15308] Posted copies keep the ID of their source, and each still enables view and download from its own content.
        Initialize();
        CustomerNo := CreateCustomerNo();
        InvoiceNo := CreateInvoiceWithAttachment(CustomerNo, 'filled');

        // [GIVEN] An attachment of another invoice with the same ID and without content
        DocumentAttachment.SetRange("Table ID", Database::"Sales Invoice Header");
        DocumentAttachment.SetRange("No.", InvoiceNo);
        DocumentAttachment.FindFirst();
        DocumentAttachment."No." := CreateInvoice(CustomerNo);
        DocumentAttachment."File Name" := 'empty';
        Clear(DocumentAttachment."Document Reference ID");
        DocumentAttachment.Insert(false);

        PostedSalesInvoices.OpenView();
        PostedSalesInvoices.Filter.SetFilter("Sell-to Customer No.", CustomerNo);
        PostedSalesInvAttachments.Trap();
        PostedSalesInvoices.ViewRelatedAttachments.Invoke();

        PostedSalesInvAttachments.Filter.SetFilter("File Name", 'empty');
        PostedSalesInvAttachments.First();
        Assert.IsFalse(PostedSalesInvAttachments.OpenInFileViewer.Enabled(), 'View must be disabled without content');
        Assert.IsFalse(PostedSalesInvAttachments.DownloadInRepeater.Enabled(), 'Download must be disabled without content');

        PostedSalesInvAttachments.Filter.SetFilter("File Name", 'filled');
        PostedSalesInvAttachments.First();
        Assert.IsTrue(PostedSalesInvAttachments.OpenInFileViewer.Enabled(), 'View must be enabled with content');
        Assert.IsTrue(PostedSalesInvAttachments.DownloadInRepeater.Enabled(), 'Download must be enabled with content');
    end;

    local procedure CountStatementsToCollect(var SalesInvoiceHeader: Record "Sales Invoice Header"; ExpectedCount: Integer) Statements: BigInteger
    var
        TempDocumentAttachment: Record "Document Attachment" temporary;
        PostedSalesInvAttachMgt: Codeunit "Posted Sales Inv. Attach. Mgt.";
    begin
        PostedSalesInvAttachMgt.SetSourceView(SalesInvoiceHeader);
        Statements := SessionInformation.SqlStatementsExecuted();
        PostedSalesInvAttachMgt.CollectAttachments(TempDocumentAttachment);
        Statements := SessionInformation.SqlStatementsExecuted() - Statements;
        Assert.RecordCount(TempDocumentAttachment, ExpectedCount);
    end;

    local procedure Initialize()
    var
        DocumentAttachment: Record "Document Attachment";
    begin
        // Attachments of demo data would otherwise appear in the unfiltered cases.
        DocumentAttachment.SetRange("Table ID", Database::"Sales Invoice Header");
        DocumentAttachment.DeleteAll();
        SetUserSalesRespCenter('');
    end;

    local procedure CreateCustomerNo(): Code[20]
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
    begin
        exit(CopyStr(LibraryUtility.GenerateRandomCode(SalesInvoiceHeader.FieldNo("No."), Database::"Sales Invoice Header"), 1, 20));
    end;

    local procedure CreateRespCenterCode(): Code[10]
    var
        ResponsibilityCenter: Record "Responsibility Center";
    begin
        ResponsibilityCenter.Code := CopyStr(
            LibraryUtility.GenerateRandomCode(ResponsibilityCenter.FieldNo(Code), Database::"Responsibility Center"),
            1, MaxStrLen(ResponsibilityCenter.Code));
        ResponsibilityCenter.Insert();
        exit(ResponsibilityCenter.Code);
    end;

    local procedure CreateInvoice(CustomerNo: Code[20]): Code[20]
    begin
        exit(CreateInvoiceWithNo(CreateCustomerNo(), CustomerNo));
    end;

    local procedure CreateInvoiceWithNo(InvoiceNo: Code[20]; CustomerNo: Code[20]): Code[20]
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
    begin
        SalesInvoiceHeader.Init();
        SalesInvoiceHeader."No." := InvoiceNo;
        SalesInvoiceHeader."Sell-to Customer No." := CustomerNo;
        SalesInvoiceHeader."Posting Date" := WorkDate();
        SalesInvoiceHeader.Insert();
        exit(SalesInvoiceHeader."No.");
    end;

    local procedure SetSellToCity(InvoiceNo: Code[20]; City: Text[30])
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
    begin
        SalesInvoiceHeader.Get(InvoiceNo);
        SalesInvoiceHeader."Sell-to City" := City;
        SalesInvoiceHeader.Modify();
    end;

    local procedure CreateInvoiceWithAttachment(CustomerNo: Code[20]; FileName: Text) InvoiceNo: Code[20]
    begin
        InvoiceNo := CreateInvoice(CustomerNo);
        CreateAttachment(Database::"Sales Invoice Header", InvoiceNo, FileName, 'pdf');
    end;

    local procedure CreateAttachment(TableID: Integer; DocumentNo: Code[20]; FileName: Text; FileExtension: Text)
    var
        DocumentAttachment: Record "Document Attachment";
        TempBlob: Codeunit "Temp Blob";
        ContentInStream: InStream;
        ContentOutStream: OutStream;
    begin
        TempBlob.CreateOutStream(ContentOutStream);
        ContentOutStream.WriteText('Content of ' + FileName);
        TempBlob.CreateInStream(ContentInStream);

        DocumentAttachment."Table ID" := TableID;
        DocumentAttachment."No." := DocumentNo;
        DocumentAttachment.Validate("File Extension", CopyStr(FileExtension, 1, MaxStrLen(DocumentAttachment."File Extension")));
        DocumentAttachment."File Name" := CopyStr(FileName, 1, MaxStrLen(DocumentAttachment."File Name"));
        DocumentAttachment."Document Reference ID".ImportStream(ContentInStream, '', '', FileName + '.' + FileExtension);
        DocumentAttachment.Insert(true);
    end;

    local procedure SetRespCenter(InvoiceNo: Code[20]; RespCenterCode: Code[10])
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
    begin
        SalesInvoiceHeader.Get(InvoiceNo);
        SalesInvoiceHeader."Responsibility Center" := RespCenterCode;
        SalesInvoiceHeader.Modify();
    end;

    local procedure SetUserSalesRespCenter(RespCenterCode: Code[10])
    var
        UserSetup: Record "User Setup";
    begin
        if not UserSetup.Get(UserId()) then begin
            UserSetup."User ID" := CopyStr(UserId(), 1, MaxStrLen(UserSetup."User ID"));
            UserSetup.Insert();
        end;
        UserSetup."Sales Resp. Ctr. Filter" := RespCenterCode;
        UserSetup.Modify();
    end;

    local procedure VerifyCollected(var SalesInvoiceHeader: Record "Sales Invoice Header"; ExpectedInvoiceNo: Code[20])
    var
        TempDocumentAttachment: Record "Document Attachment" temporary;
        PostedSalesInvAttachMgt: Codeunit "Posted Sales Inv. Attach. Mgt.";
    begin
        PostedSalesInvAttachMgt.SetSourceView(SalesInvoiceHeader);
        PostedSalesInvAttachMgt.CollectAttachments(TempDocumentAttachment);

        Assert.RecordCount(TempDocumentAttachment, 1);
        TempDocumentAttachment.FindFirst();
        Assert.AreEqual(ExpectedInvoiceNo, TempDocumentAttachment."No.", 'Wrong invoice');
    end;

    local procedure VerifyListedFiles(var PostedSalesInvAttachments: TestPage "Posted Sales Inv. Attachments"; ExpectedFiles: Text)
    var
        ListedFiles: List of [Text];
        ExpectedFile: Text;
    begin
        if PostedSalesInvAttachments.First() then
            repeat
                ListedFiles.Add(PostedSalesInvAttachments."No.".Value() + '|' + PostedSalesInvAttachments."File Name".Value());
            until not PostedSalesInvAttachments.Next();

        Assert.AreEqual(ExpectedFiles.Split(';').Count(), ListedFiles.Count(), 'Wrong number of attachments');
        foreach ExpectedFile in ExpectedFiles.Split(';') do
            Assert.IsTrue(ListedFiles.Contains(ExpectedFile), 'Missing attachment ' + ExpectedFile);
        PostedSalesInvAttachments.Close();
    end;

    internal procedure GetDownloadedContent(): Text
    begin
        exit(DownloadedContent);
    end;

    internal procedure GetDownloadedFileName(): Text
    begin
        exit(DownloadedFileName);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"File Management", 'OnBeforeBlobExport', '', false, false)]
    local procedure CaptureDownloadOnBeforeBlobExport(var TempBlob: Codeunit "Temp Blob"; Name: Text; CommonDialog: Boolean; var IsHandled: Boolean)
    var
        ContentInStream: InStream;
    begin
        TempBlob.CreateInStream(ContentInStream);
        ContentInStream.ReadText(DownloadedContent);
        DownloadedFileName := Name;
        IsHandled := true;
    end;
}
