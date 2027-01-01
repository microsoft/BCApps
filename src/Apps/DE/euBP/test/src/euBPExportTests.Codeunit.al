// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Test.euBP;

using Microsoft.euBP;
using Microsoft.Finance.AuditFileExport;
using Microsoft.Foundation.Company;
using Microsoft.Purchases.Payables;
using Microsoft.Purchases.Vendor;
using Microsoft.Sales.Receivables;
using System.Utilities;

codeunit 148510 "euBP Export Tests"
{
    Subtype = Test;
    TestType = Uncategorized;
    TestPermissions = Disabled;

    trigger OnRun()
    begin
        // [FEATURE] [euBP] [Audit File Export]
    end;

    var
        Assert: Codeunit Assert;
        ExportStartDate: Date;
        ExportEndDate: Date;
        ValidLohnPayloadTxt: Label '<EntgeltDaten><DSAG/><DSAN/><DSLA/></EntgeltDaten>', Locked = true;

    [Test]
    procedure FibuExportContainsCalculatedLedgerEntryAmounts()
    var
        EUBPSetup: Record "euBP Setup";
        EUBPXMLMgt: Codeunit "euBP XML Mgt.";
        VendorNo: Code[20];
        FibuEnvelope: Text;
    begin
        // [SCENARIO] Customer and vendor ledger entry amounts (FlowFields) are calculated in the FIBU export.
        Initialize();

        // [GIVEN] Customer and vendor ledger entries with detailed ledger entries inside the export period.
        VendorNo := 'EUBPVEND1';
        CreateVendor(VendorNo, 'euBP Vendor');
        CreateCustLedgerEntry('EUBPCUST1', 123.45);
        CreateVendorLedgerEntry(VendorNo, -67.89);
        EUBPSetup.Get();
        EUBPSetup."Payroll Vendor Filter" := VendorNo;
        EUBPSetup.Modify();

        // [WHEN] Generate the FIBU envelope.
        FibuEnvelope := EUBPXMLMgt.GenerateFibuEnvelope(EUBPSetup, ExportStartDate, ExportEndDate);

        // [THEN] The amounts are exported instead of zero.
        Assert.IsTrue(
          FibuEnvelope.Contains('<CustomerNo>EUBPCUST1</CustomerNo><PostingDate>2090-06-15</PostingDate><Amount>123.45</Amount>'),
          'Customer ledger entry amount is not calculated.');
        Assert.IsTrue(
          FibuEnvelope.Contains('<VendorName>euBP Vendor</VendorName><PostingDate>2090-06-15</PostingDate><Amount>-67.89</Amount>'),
          'Vendor ledger entry amount is not calculated.');
        Assert.IsTrue(
          FibuEnvelope.Contains('<Name>euBP Vendor</Name><Amount>-67.89</Amount></PayrollVendor>'),
          'Payroll vendor amount is not calculated.');
    end;

    [Test]
    procedure ExportEscapesAmpersandAndKeepsLiteralSectionSign()
    var
        EUBPSetup: Record "euBP Setup";
        EUBPXMLMgt: Codeunit "euBP XML Mgt.";
        FibuEnvelope: Text;
    begin
        // [SCENARIO] Escaping XML replaces '&' with '&amp;' and leaves a literal '§' untouched.
        Initialize();

        // [GIVEN] Sender ID with both an ampersand and a section sign.
        EUBPSetup.Get();
        EUBPSetup."Sender ID" := 'A&B §1';
        EUBPSetup.Modify();

        // [WHEN] Generate the FIBU envelope.
        FibuEnvelope := EUBPXMLMgt.GenerateFibuEnvelope(EUBPSetup, ExportStartDate, ExportEndDate);

        // [THEN] Only the ampersand is escaped.
        Assert.IsTrue(FibuEnvelope.Contains('<SenderID>A&amp;B §1</SenderID>'), 'Sender ID is not escaped correctly.');
        Assert.IsFalse(FibuEnvelope.Contains('&amp;1'), 'Literal section sign was converted to an ampersand.');
    end;

    [Test]
    procedure ExportLinesUseActualLineNumbers()
    var
        EUBPSetup: Record "euBP Setup";
        AuditFileExportHeader: Record "Audit File Export Header";
        AuditFileExportLine: Record "Audit File Export Line";
        EUBPDataHandling: Codeunit "euBP Data Handling";
        TempBlob: Codeunit "Temp Blob";
        LohnLineNo: Integer;
        FibuLineNo: Integer;
    begin
        // [SCENARIO] LOHN and FIBU files are resolved from the line numbers actually created for the export.
        Initialize();

        // [GIVEN] Valid LOHN payload and an export header with lines created by the data handling.
        UploadLohnPayload(EUBPSetup);
        AuditFileExportHeader.Init();
        AuditFileExportHeader."Starting Date" := ExportStartDate;
        AuditFileExportHeader."Ending Date" := ExportEndDate;
        AuditFileExportHeader.Insert();
        EUBPDataHandling.CreateAuditFileExportLines(AuditFileExportHeader);

        AuditFileExportLine.SetRange(ID, AuditFileExportHeader.ID);
        Assert.RecordCount(AuditFileExportLine, 2);
        AuditFileExportLine.FindSet();
        LohnLineNo := AuditFileExportLine."Line No.";
        AuditFileExportLine.Next();
        FibuLineNo := AuditFileExportLine."Line No.";
        Assert.AreNotEqual(10000, LohnLineNo, 'The export lines are not expected to use line number 10000.');

        // [WHEN] Generate the files for each line.
        // [THEN] The first line is the LOHN file and the second line is the FIBU file.
        AuditFileExportLine.Get(AuditFileExportHeader.ID, LohnLineNo);
        Assert.AreEqual('euBP_LOHN_20900630.xml', EUBPDataHandling.GetFileNameForAuditFileExportLine(AuditFileExportLine), 'Wrong LOHN file name.');
        EUBPDataHandling.GenerateFileContentForAuditFileExportLine(AuditFileExportLine, TempBlob);
        Assert.IsTrue(ReadTextFromBlob(TempBlob).Contains('<EntgeltDaten'), 'LOHN content expected.');

        Clear(TempBlob);
        AuditFileExportLine.Get(AuditFileExportHeader.ID, FibuLineNo);
        Assert.AreEqual('euBP_FIBU_20900630.xml', EUBPDataHandling.GetFileNameForAuditFileExportLine(AuditFileExportLine), 'Wrong FIBU file name.');
        EUBPDataHandling.GenerateFileContentForAuditFileExportLine(AuditFileExportLine, TempBlob);
        Assert.IsTrue(ReadTextFromBlob(TempBlob).Contains('<fibu:FinanzDaten'), 'FIBU content expected.');
    end;

    local procedure Initialize()
    var
        EUBPSetup: Record "euBP Setup";
        CompanyInformation: Record "Company Information";
    begin
        ExportStartDate := DMY2Date(1, 6, 2090);
        ExportEndDate := DMY2Date(30, 6, 2090);

        if not CompanyInformation.Get() then
            CompanyInformation.Insert();

        EUBPSetup.DeleteAll();
        EUBPSetup.EnsureExists();
        EUBPSetup.Get();
        EUBPSetup."Sender ID" := 'SENDER';
        EUBPSetup."Receiver ID" := 'RECEIVER';
        EUBPSetup.Modify();
    end;

    local procedure ReadTextFromBlob(var TempBlob: Codeunit "Temp Blob"): Text
    var
        BlobInStream: InStream;
        TextBuilder: TextBuilder;
        Line: Text;
    begin
        TempBlob.CreateInStream(BlobInStream, TextEncoding::UTF8);
        while not BlobInStream.EOS() do begin
            BlobInStream.ReadText(Line);
            TextBuilder.Append(Line);
        end;
        exit(TextBuilder.ToText());
    end;

    local procedure UploadLohnPayload(var EUBPSetup: Record "euBP Setup")
    var
        TempBlob: Codeunit "Temp Blob";
        PayloadInStream: InStream;
        PayloadOutStream: OutStream;
    begin
        TempBlob.CreateOutStream(PayloadOutStream, TextEncoding::UTF8);
        PayloadOutStream.WriteText(ValidLohnPayloadTxt);
        TempBlob.CreateInStream(PayloadInStream, TextEncoding::UTF8);

        EUBPSetup.Get();
        EUBPSetup.UploadLohnPayload('lohn.xml', PayloadInStream);
    end;

    local procedure CreateVendor(VendorNo: Code[20]; VendorName: Text[100])
    var
        Vendor: Record Vendor;
    begin
        Vendor.Init();
        Vendor."No." := VendorNo;
        Vendor.Name := VendorName;
        Vendor.Insert();
    end;

    local procedure CreateCustLedgerEntry(CustomerNo: Code[20]; EntryAmount: Decimal)
    var
        CustLedgerEntry: Record "Cust. Ledger Entry";
        DetailedCustLedgEntry: Record "Detailed Cust. Ledg. Entry";
        EntryNo: Integer;
    begin
        if CustLedgerEntry.FindLast() then;
        EntryNo := CustLedgerEntry."Entry No." + 1;

        CustLedgerEntry.Init();
        CustLedgerEntry."Entry No." := EntryNo;
        CustLedgerEntry."Customer No." := CustomerNo;
        CustLedgerEntry."Posting Date" := DMY2Date(15, 6, 2090);
        CustLedgerEntry.Insert();

        DetailedCustLedgEntry.Init();
        DetailedCustLedgEntry."Cust. Ledger Entry No." := EntryNo;
        DetailedCustLedgEntry."Customer No." := CustomerNo;
        DetailedCustLedgEntry."Posting Date" := CustLedgerEntry."Posting Date";
        DetailedCustLedgEntry."Ledger Entry Amount" := true;
        DetailedCustLedgEntry.Amount := EntryAmount;
        DetailedCustLedgEntry.Insert();
    end;

    local procedure CreateVendorLedgerEntry(VendorNo: Code[20]; EntryAmount: Decimal)
    var
        VendorLedgerEntry: Record "Vendor Ledger Entry";
        DetailedVendorLedgEntry: Record "Detailed Vendor Ledg. Entry";
        EntryNo: Integer;
    begin
        if VendorLedgerEntry.FindLast() then;
        EntryNo := VendorLedgerEntry."Entry No." + 1;

        VendorLedgerEntry.Init();
        VendorLedgerEntry."Entry No." := EntryNo;
        VendorLedgerEntry."Vendor No." := VendorNo;
        VendorLedgerEntry."Posting Date" := DMY2Date(15, 6, 2090);
        VendorLedgerEntry.Insert();

        DetailedVendorLedgEntry.Init();
        DetailedVendorLedgEntry."Vendor Ledger Entry No." := EntryNo;
        DetailedVendorLedgEntry."Vendor No." := VendorNo;
        DetailedVendorLedgEntry."Posting Date" := VendorLedgerEntry."Posting Date";
        DetailedVendorLedgEntry."Ledger Entry Amount" := true;
        DetailedVendorLedgEntry.Amount := EntryAmount;
        DetailedVendorLedgEntry.Insert();
    end;
}
