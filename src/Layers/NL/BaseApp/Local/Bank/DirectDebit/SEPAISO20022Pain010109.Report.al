// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Bank.DirectDebit;

using Microsoft.Bank.BankAccount;
using Microsoft.Bank.Payment;
using Microsoft.Finance.GeneralLedger.Setup;
using Microsoft.Foundation.Company;
using Microsoft.Utilities;
#if not CLEAN30
using System;
#endif
using System.IO;
using System.Telemetry;
using System.Text;
using System.Utilities;

report 11000014 "SEPA ISO20022 Pain 01.01.09"
{
    Caption = 'SEPA ISO20022 Pain 01.01.09';
    ProcessingOnly = true;

    dataset
    {
        dataitem("Payment History"; "Payment History")
        {
            DataItemTableView = sorting("Our Bank", "Run No.");
            RequestFilterFields = "Our Bank", "Export Protocol", "Run No.", Status, Export;

            trigger OnAfterGetRecord()
            begin
                ExportFileName := GenerateExportfilename(AlwaysNewFileName);
                ExportProtocolCode := "Export Protocol";
                ExportSEPAFile();

                Export := false;
                if Status = Status::New then
                    Validate(Status, Status::Transmitted);
                Modify();
            end;

            trigger OnPreDataItem()
            begin
                if "Payment History".FindSet(true) then;
                CompanyInfo.Get();
                OnPaymentHistoryOnPreDataItemOnAfterGetCompanyInfo(CompanyInfo);
                GLSetup.Get();
            end;
        }
    }

    requestpage
    {

        layout
        {
            area(content)
            {
                group(Options)
                {
                    Caption = 'Options';
                    field(AlwaysNewFileName; AlwaysNewFileName)
                    {
                        ApplicationArea = Basic, Suite;
                        Caption = 'Always Create New File';
                        ToolTip = 'Specifies if a new file name is created every time you export a SEPA payment file or if the previous file name is used. ';
                    }
                }
            }
        }

        actions
        {
        }
    }

    labels
    {
    }

    trigger OnPreReport()
    var
        FeatureTelemetry: Codeunit "Feature Telemetry";
        SEPACTExportFile: Codeunit "SEPA CT-Export File";
    begin
        FeatureTelemetry.LogUptake('0000N2D', SEPACTExportFile.FeatureName(), Enum::"Feature Uptake Status"::Used);
        FeatureTelemetry.LogUsage('0000N2E', SEPACTExportFile.FeatureName(), 'Report (NL) SEPA ISO20022 Pain 001.001.09');
    end;

    var
        GLSetup: Record "General Ledger Setup";
        CompanyInfo: Record "Company Information";
        StringConversionMgt: Codeunit StringConversionManagement;
        XMLDomDoc: XmlDocument;
        XMLNameSpace: Text;
        XsiNameSpaceTxt: Label 'http://www.w3.org/2001/XMLSchemainstance', Locked = true;
        ExportFileName: Text[250];
        AlwaysNewFileName: Boolean;
        Worldpayment: Boolean;
        ExportProtocolCode: Code[20];

    local procedure ExportSEPAFile()
    var
        FileMgt: Codeunit "File Management";
        ReportChecksum: Codeunit "Report Checksum";
        TempBlob: Codeunit "Temp Blob";
        XMLRootElement: XmlElement;
        XMLNodeCurr: XmlElement;
        XMLNewChild: XmlElement;
        BlobInStream: InStream;
        IsHandled: Boolean;
    begin
        XMLNameSpace := 'urn:iso:std:iso:20022:tech:xsd:pain.001.001.09';
        XmlDocument.ReadFrom(
          '<?xml version="1.0" encoding="UTF-8"?><Document xmlns="' + XMLNameSpace + '" xmlns:xsi="' + XsiNameSpaceTxt + '"></Document>', XMLDomDoc);
        XMLDomDoc.GetRoot(XMLRootElement);
        XMLNodeCurr := XMLRootElement;
        AddElement(XMLNodeCurr, 'CstmrCdtTrfInitn', '', XMLNewChild);

        ExportGroupHeader(XMLNewChild);
        ExportPaymentInformation(XMLNewChild);

#if not CLEAN30
        RaiseOnBeforeXMLDomDocSave();
#endif
        OnBeforeXmlDocumentSave(XMLDomDoc);
        WriteXmlDocToTempBlob(TempBlob);

        ReportChecksum.GenerateChecksumFromBlob("Payment History", TempBlob, ExportProtocolCode);

        IsHandled := false;
        OnExportSEPAFileOnBeforeFileMgtDownloadHandler('', ExportFileName, IsHandled);
        if not IsHandled then begin
            TempBlob.CreateInStream(BlobInStream);
            FileMgt.DownloadFromStreamHandler(BlobInStream, '', '', '', ExportFileName);
        end;
    end;

    local procedure WriteXmlDocToTempBlob(var TempBlob: Codeunit "Temp Blob")
    var
        WriteOptions: XmlWriteOptions;
        BlobOutStream: OutStream;
        XMLDocText: Text;
    begin
        TempBlob.CreateOutStream(BlobOutStream, TextEncoding::UTF8);
        WriteOptions.PreserveWhitespace(true);
        XMLDomDoc.WriteTo(WriteOptions, XMLDocText);
        BlobOutStream.WriteText(XMLDocText);
        Clear(XMLDomDoc);
    end;

    local procedure ExportGroupHeader(var XMLNodeCurr: XmlElement)
    var
        XMLNewChild: XmlElement;
        XMLParent: XmlElement;
        MessageId: Text[50];
        TotalAmount: Text[50];
        LineCount: Text[20];
    begin
        XMLParent := XMLNodeCurr;
        AddElement(XMLNodeCurr, 'GrpHdr', '', XMLNewChild);
        XMLNodeCurr := XMLNewChild;

        MessageId := "Payment History"."Our Bank" + "Payment History"."Run No.";
        if StrLen(MessageId) > 35 then
            MessageId := CopyStr(MessageId, StrLen(MessageId) - 34);

        AddElement(XMLNodeCurr, 'MsgId', MessageId, XMLNewChild);
        AddElement(XMLNodeCurr, 'CreDtTm', Format(CurrentDateTime, 19, 9), XMLNewChild);

        GetPmtHistLineCountAndAmt(TotalAmount, LineCount);
        AddElement(XMLNodeCurr, 'NbOfTxs', LineCount, XMLNewChild);
        AddElement(XMLNodeCurr, 'CtrlSum', TotalAmount, XMLNewChild);

        AddElement(XMLNodeCurr, 'InitgPty', '', XMLNewChild);
        XMLNodeCurr := XMLNewChild;

        AddElement(XMLNodeCurr, 'Nm', CompanyInfo.Name, XMLNewChild);
        AddElement(XMLNodeCurr, 'Id', '', XMLNewChild);
        XMLNodeCurr := XMLNewChild;

        AddElement(XMLNodeCurr, 'OrgId', '', XMLNewChild);
        XMLNodeCurr := XMLNewChild;

        AddElement(XMLNodeCurr, 'Othr', '', XMLNewChild);
        XMLNodeCurr := XMLNewChild;

        AddElement(XMLNodeCurr, 'Id', CompanyInfo."VAT Registration No.", XMLNewChild);

        XMLNodeCurr := XMLParent;
    end;

    local procedure ExportPaymentInformation(var XMLNodeCurr: XmlElement)
    var
        BankAcc: Record "Bank Account";
        LastPaymentHistoryLine: Record "Payment History Line";
        PaymentHistoryLine: Record "Payment History Line";
        XMLParent: XmlElement;
    begin
        XMLParent := XMLNodeCurr;

        Clear(LastPaymentHistoryLine);
        PaymentHistoryLine.SetCurrentKey(Date, Urgent);
        PaymentHistoryLine.SetRange("Our Bank", "Payment History"."Our Bank");
        PaymentHistoryLine.SetRange("Run No.", "Payment History"."Run No.");
        PaymentHistoryLine.SetFilter(Status, '%1|%2|%3', PaymentHistoryLine.Status::New, PaymentHistoryLine.Status::Transmitted, PaymentHistoryLine.Status::"Request for Cancellation");
        if PaymentHistoryLine.FindSet() then
            repeat
                if (PaymentHistoryLine.Date <> LastPaymentHistoryLine.Date) or (PaymentHistoryLine.Urgent <> LastPaymentHistoryLine.Urgent) then begin
                    LastPaymentHistoryLine := PaymentHistoryLine;
                    XMLNodeCurr := XMLParent;
                    AddPaymentInformation(XMLNodeCurr, PaymentHistoryLine, BankAcc);
                end;
                AddTrxInformation(XMLNodeCurr, PaymentHistoryLine);
            until PaymentHistoryLine.Next() = 0;

        XMLNodeCurr := XMLParent;
    end;

    local procedure AddPaymentInformation(var XMLNodeCurr: XmlElement; PaymentHistoryLine: Record "Payment History Line"; var BankAcc: Record "Bank Account")
    var
        TransactionMode: Record "Transaction Mode";
        LocalFunctionalityMgt: Codeunit "Local Functionality Mgt.";
        XMLNewChild: XmlElement;
        XMLParent: XmlElement;
        StreetName: Text[70];
        PostalCode: Text[16];
        TownName: Text[35];
        PaymentInformationId: Text[60];
        TotalAmount: Text[50];
        LineCount: Text[20];
        ServiceLevelCode: Code[10];
        ChargeBearer: Code[10];
        BtchBookg: Text[250];
    begin
        BtchBookg := 'false';
        OnBeforeAddPaymentInformation(PaymentHistoryLine, BankAcc, BtchBookg);

        XMLParent := XMLNodeCurr;
        AddElement(XMLNodeCurr, 'PmtInf', '', XMLNewChild);
        XMLNodeCurr := XMLNewChild;
        TransactionMode.Get(PaymentHistoryLine."Account Type", PaymentHistoryLine."Transaction Mode");

        Worldpayment :=
            TransactionMode.WorldPayment or
            (GLSetup."Local Currency" = GLSetup."Local Currency"::Euro) and
            (PaymentHistoryLine."Currency Code" <> '') or
            (GLSetup."Local Currency" = GLSetup."Local Currency"::Other) and
            (PaymentHistoryLine."Currency Code" <> GLSetup."Currency Euro") or
            (PaymentHistoryLine."Foreign Amount" <> 0);

        if Worldpayment then begin
            ServiceLevelCode := 'SDVA';
            case true of
                (TransactionMode."Transfer Cost Domestic" = TransactionMode."Transfer Cost Domestic"::Principal) and
                (TransactionMode."Transfer Cost Foreign" = TransactionMode."Transfer Cost Foreign"::Principal):
                    ChargeBearer := 'DEBT';
                (TransactionMode."Transfer Cost Domestic" = TransactionMode."Transfer Cost Domestic"::"Balancing Account Holder") and
                (TransactionMode."Transfer Cost Foreign" = TransactionMode."Transfer Cost Foreign"::"Balancing Account Holder"):
                    ChargeBearer := 'CRED';
                else
                    ChargeBearer := 'SHAR';
            end;
        end else begin
            ServiceLevelCode := 'SEPA';
            ChargeBearer := 'SLEV';
        end;
        OnAddPaymentInformationOnAfterAssignServiceLevelCode(ServiceLevelCode);

        PaymentInformationId := PaymentHistoryLine."Our Bank" + PaymentHistoryLine."Run No." + Format(PaymentHistoryLine."Line No.");
        if StrLen(PaymentInformationId) > 35 then
            PaymentInformationId := CopyStr(PaymentInformationId, StrLen(PaymentInformationId) - 34);

        AddElement(XMLNodeCurr, 'PmtInfId', PaymentInformationId, XMLNewChild);
        AddElement(XMLNodeCurr, 'PmtMtd', 'TRF', XMLNewChild);

        AddElement(XMLNodeCurr, 'BtchBookg', BtchBookg, XMLNewChild);

        LocalFunctionalityMgt.GetPmtHistLineCountAndAmtPmtInf(TotalAmount, LineCount, "Payment History", PaymentHistoryLine);
        AddElement(XMLNodeCurr, 'NbOfTxs', LineCount, XMLNewChild);
        AddElement(XMLNodeCurr, 'CtrlSum', TotalAmount, XMLNewChild);

        AddElement(XMLNodeCurr, 'PmtTpInf', '', XMLNewChild);
        XMLNodeCurr := XMLNewChild;

        if PaymentHistoryLine.Urgent then
            AddElement(XMLNodeCurr, 'InstrPrty', 'HIGH', XMLNewChild)
        else
            AddElement(XMLNodeCurr, 'InstrPrty', 'NORM', XMLNewChild);

        AddElement(XMLNodeCurr, 'SvcLvl', '', XMLNewChild);
        XMLNodeCurr := XMLNewChild;

        AddElement(XMLNodeCurr, 'Cd', ServiceLevelCode, XMLNewChild);
        XMLNodeCurr.GetParent(XMLNodeCurr);

        AddElement(XMLNodeCurr, 'CtgyPurp', '', XMLNewChild);
        XMLNodeCurr := XMLNewChild;
        AddElement(XMLNodeCurr, 'Cd', 'SUPP', XMLNewChild);
        XMLNodeCurr.GetParent(XMLNodeCurr);

        XMLNodeCurr.GetParent(XMLNodeCurr);

        AddElement(XMLNodeCurr, 'ReqdExctnDt', '', XMLNewChild);
        XMLNodeCurr := XMLNewChild;
        AddElement(XMLNodeCurr, 'Dt', Format(PaymentHistoryLine.Date, 0, 9), XMLNewChild);
        XMLNodeCurr.GetParent(XMLNodeCurr);
        AddElement(XMLNodeCurr, 'Dbtr', '', XMLNewChild);
        XMLNodeCurr := XMLNewChild;

        AddElement(XMLNodeCurr, 'Nm', CompanyInfo.Name, XMLNewChild);
        AddElement(XMLNodeCurr, 'PstlAdr', '', XMLNewChild);
        XMLNodeCurr := XMLNewChild;
        StreetName := CopyStr(DelChr(CompanyInfo.Address, '<>') + ' ' + DelChr(CompanyInfo."Address 2", '<>'), 1, MaxStrLen(StreetName));
        PostalCode := CopyStr(DelChr(CompanyInfo."Post Code", '<>'), 1, MaxStrLen(PostalCode));
        TownName := CopyStr(DelChr(CompanyInfo.City, '<>'), 1, MaxStrLen(TownName));

        if StreetName <> '' then
            AddElement(XMLNodeCurr, 'StrtNm', StreetName, XMLNewChild);
        if PostalCode <> '' then
            AddElement(XMLNodeCurr, 'PstCd', PostalCode, XMLNewChild);
        if TownName <> '' then
            AddElement(XMLNodeCurr, 'TwnNm', TownName, XMLNewChild);
        AddElement(XMLNodeCurr, 'Ctry', CopyStr(CompanyInfo."Country/Region Code", 1, 2), XMLNewChild);

        XMLNodeCurr.GetParent(XMLNodeCurr);
        XMLNodeCurr.GetParent(XMLNodeCurr);

        AddElement(XMLNodeCurr, 'DbtrAcct', '', XMLNewChild);
        XMLNodeCurr := XMLNewChild;

        AddElement(XMLNodeCurr, 'Id', '', XMLNewChild);
        XMLNodeCurr := XMLNewChild;

        BankAcc.Get(PaymentHistoryLine."Our Bank");
        AddElement(XMLNodeCurr, 'IBAN', DelChr(CopyStr(BankAcc.IBAN, 1, 34)), XMLNewChild);
        XMLNodeCurr.GetParent(XMLNodeCurr);

        AddElement(XMLNodeCurr, 'Ccy', GetCurrencyCode(BankAcc."Currency Code"), XMLNewChild);

        XMLNodeCurr.GetParent(XMLNodeCurr);

        AddElement(XMLNodeCurr, 'DbtrAgt', '', XMLNewChild);
        XMLNodeCurr := XMLNewChild;

        AddElement(XMLNodeCurr, 'FinInstnId', '', XMLNewChild);
        XMLNodeCurr := XMLNewChild;

        AddElement(XMLNodeCurr, 'BICFI', CopyStr(BankAcc."SWIFT Code", 1, 11), XMLNewChild);
        XMLNodeCurr.GetParent(XMLNodeCurr);
        XMLNodeCurr.GetParent(XMLNodeCurr);

        AddElement(XMLNodeCurr, 'ChrgBr', ChargeBearer, XMLNewChild);
    end;

    local procedure AddTrxInformation(var XMLNodeCurr: XmlElement; PaymentHistoryLine: Record "Payment History Line")
    var
        XMLNewChild: XmlElement;
        XMLParent: XmlElement;
        AddrLine: array[3] of Text[70];
        UnstructuredRemitInfo: Text[250];
        StreetName: Text[70];
        PostalCode: Text[16];
        TownName: Text[35];
        Amount: Decimal;
        CurrencyCode: Code[10];
    begin
        XMLParent := XMLNodeCurr;
        AddElement(XMLNodeCurr, 'CdtTrfTxInf', '', XMLNewChild);
        XMLNodeCurr := XMLNewChild;

        AddElement(XMLNodeCurr, 'PmtId', '', XMLNewChild);
        XMLNodeCurr := XMLNewChild;

        AddElement(XMLNodeCurr, 'EndToEndId', CopyStr(PaymentHistoryLine.Identification, 1, 35), XMLNewChild);
        XMLNodeCurr.GetParent(XMLNodeCurr);

        AddElement(XMLNodeCurr, 'Amt', '', XMLNewChild);
        XMLNodeCurr := XMLNewChild;

        if PaymentHistoryLine."Foreign Amount" <> 0 then begin
            Amount := PaymentHistoryLine."Foreign Amount";
            CurrencyCode := PaymentHistoryLine."Foreign Currency";
        end else begin
            Amount := PaymentHistoryLine.Amount;
            CurrencyCode := PaymentHistoryLine."Currency Code";
        end;

        AddElement(
          XMLNodeCurr, 'InstdAmt',
          Format(Amount, 0, '<Precision,2:2><Standard Format,9>'), XMLNewChild);
        AddAttribute(XMLNewChild, 'Ccy', GetCurrencyCode(CurrencyCode));
        XMLNodeCurr.GetParent(XMLNodeCurr);

        AddElement(XMLNodeCurr, 'CdtrAgt', '', XMLNewChild);
        XMLNodeCurr := XMLNewChild;

        AddElement(XMLNodeCurr, 'FinInstnId', '', XMLNewChild);
        XMLNodeCurr := XMLNewChild;

        AddElement(XMLNodeCurr, 'BICFI', CopyStr(PaymentHistoryLine."SWIFT Code", 1, 11), XMLNewChild);
        XMLNodeCurr.GetParent(XMLNodeCurr);
        XMLNodeCurr.GetParent(XMLNodeCurr);

        AddElement(XMLNodeCurr, 'Cdtr', '', XMLNewChild);
        XMLNodeCurr := XMLNewChild;

        AddElement(XMLNodeCurr, 'Nm', PaymentHistoryLine."Account Holder Name", XMLNewChild);

        if PaymentHistoryLine.GetAccHolderPostalAddr(AddrLine) then begin
            AddElement(XMLNodeCurr, 'PstlAdr', '', XMLNewChild);
            XMLNodeCurr := XMLNewChild;

            StreetName := CopyStr(PaymentHistoryLine."Account Holder Address", 1, MaxStrLen(StreetName));
            PostalCode := CopyStr(PaymentHistoryLine."Account Holder Post Code", 1, MaxStrLen(PostalCode));
            TownName := CopyStr(PaymentHistoryLine."Account Holder City", 1, MaxStrLen(TownName));

            if StreetName <> '' then
                AddElement(XMLNodeCurr, 'StrtNm', StreetName, XMLNewChild);
            if PostalCode <> '' then
                AddElement(XMLNodeCurr, 'PstCd', PostalCode, XMLNewChild);
            if TownName <> '' then
                AddElement(XMLNodeCurr, 'TwnNm', TownName, XMLNewChild);

            if AddrLine[1] <> '' then
                AddElement(XMLNodeCurr, 'Ctry', AddrLine[1], XMLNewChild);
            XMLNodeCurr.GetParent(XMLNodeCurr);
            XMLNodeCurr.GetParent(XMLNodeCurr);
        end;

        AddElement(XMLNodeCurr, 'CdtrAcct', '', XMLNewChild);
        XMLNodeCurr := XMLNewChild;

        AddElement(XMLNodeCurr, 'Id', '', XMLNewChild);
        XMLNodeCurr := XMLNewChild;

        if Worldpayment and (PaymentHistoryLine."Bank Account No." <> '') then begin
            AddElement(XMLNodeCurr, 'Othr', '', XMLNewChild);
            XMLNodeCurr := XMLNewChild;
            AddElement(XMLNodeCurr, 'Id', DelChr(CopyStr(PaymentHistoryLine."Bank Account No.", 1, 30)), XMLNewChild);
            XMLNodeCurr.GetParent(XMLNodeCurr);
        end else
            AddElement(XMLNodeCurr, 'IBAN', DelChr(CopyStr(PaymentHistoryLine.IBAN, 1, 34)), XMLNewChild);
        XMLNodeCurr.GetParent(XMLNodeCurr);
        XMLNodeCurr.GetParent(XMLNodeCurr);

        UnstructuredRemitInfo := PaymentHistoryLine.GetUnstrRemitInfo();
        if UnstructuredRemitInfo <> '' then begin
            AddElement(XMLNodeCurr, 'RmtInf', '', XMLNewChild);
            XMLNodeCurr := XMLNewChild;
            AddElement(XMLNodeCurr, 'Ustrd', UnstructuredRemitInfo, XMLNewChild);
            XMLNodeCurr.GetParent(XMLNodeCurr);
        end;

        XMLNodeCurr.GetParent(XMLNodeCurr);
        XMLNodeCurr.GetParent(XMLNodeCurr);
        PaymentHistoryLine.WillBeSent();
        XMLNodeCurr := XMLParent;
    end;

    local procedure AddElement(var XMLNode: XmlElement; NodeName: Text[250]; NodeText: Text[250]; var CreatedXMLNode: XmlElement): Boolean
    var
        NewChildNode: XmlElement;
    begin
        if NodeText <> '' then
            NewChildNode := XmlElement.Create(NodeName, XMLNameSpace, StringConversionMgt.WindowsToASCII(NodeText))
        else
            NewChildNode := XmlElement.Create(NodeName, XMLNameSpace);

        XMLNode.Add(NewChildNode);
        CreatedXMLNode := NewChildNode;
        exit(true);
    end;

    local procedure AddAttribute(var XMLDomNode: XmlElement; AttribName: Text[250]; AttribValue: Text[250]): Boolean
    begin
        XMLDomNode.SetAttribute(AttribName, AttribValue);
        exit(true);
    end;

    local procedure GetPmtHistLineCountAndAmt(var TotalAmount: Text[50]; var LineCount: Text[20])
    var
        PaymentHistoryLine: Record "Payment History Line";
        LocalFunctionalityMgt: Codeunit "Local Functionality Mgt.";
    begin
        LocalFunctionalityMgt.GetPmtHistLineCountAndAmtForSEPAISO20022Pain("Payment History", PaymentHistoryLine, TotalAmount, LineCount);
    end;

    local procedure GetCurrencyCode(CurrencyCode: Code[10]): Code[10]
    begin
        if CurrencyCode = '' then
            exit(GLSetup."LCY Code");
        exit(CurrencyCode);
    end;

    [IntegrationEvent(false, false)]
    local procedure OnAddPaymentInformationOnAfterAssignServiceLevelCode(var ServiceLevelCode: Code[10])
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnBeforeAddPaymentInformation(PaymentHistoryLine: Record "Payment History Line"; var BankAccount: Record "Bank Account"; var BatchBookg: Text[250])
    begin
    end;

#if not CLEAN30
    local procedure RaiseOnBeforeXMLDomDocSave()
    var
        DotNetXmlDocument: DotNet XmlDocument;
        ReadOptions: XmlReadOptions;
        WriteOptions: XmlWriteOptions;
        XMLDocText: Text;
    begin
        // Subscribers of the obsolete event get a DotNet copy built the same way as before (root namespace set as attributes), and their changes are read back.
        WriteOptions.PreserveWhitespace(true);
        XMLDomDoc.WriteTo(WriteOptions, XMLDocText);
        XMLDocText := XMLDocText.Replace(' xmlns="' + XMLNameSpace + '"', '').Replace(' xmlns:xsi="' + XsiNameSpaceTxt + '"', '');
        DotNetXmlDocument := DotNetXmlDocument.XmlDocument();
        // Keep whitespace-only values, for example the street name of a blank address, through the round trip.
        DotNetXmlDocument.PreserveWhitespace := true;
        DotNetXmlDocument.LoadXml(XMLDocText);
        DotNetXmlDocument.DocumentElement.SetAttribute('xmlns', XMLNameSpace);
        DotNetXmlDocument.DocumentElement.SetAttribute('xmlns:xsi', XsiNameSpaceTxt);
#pragma warning disable AL0432
        OnBeforeXMLDomDocSave(DotNetXmlDocument);
#pragma warning restore AL0432
        Clear(XMLDomDoc);
        ReadOptions.PreserveWhitespace(true);
        XmlDocument.ReadFrom(DotNetXmlDocument.OuterXml, ReadOptions, XMLDomDoc);
    end;

    [Obsolete('Use OnBeforeXmlDocumentSave instead. The document is now built with the native XmlDocument type; this event receives a DotNet copy and changes to it are written back.', '30.0')]
    [IntegrationEvent(false, false)]
    local procedure OnBeforeXMLDomDocSave(var XMLDomDoc: DotNet XmlDocument)
    begin
    end;
#endif

    [IntegrationEvent(false, false)]
    local procedure OnBeforeXmlDocumentSave(var Document: XmlDocument)
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnExportSEPAFileOnBeforeFileMgtDownloadHandler(ServerTempFileName: Text; ExportFileName: Text[250]; var IsHandled: Boolean)
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnPaymentHistoryOnPreDataItemOnAfterGetCompanyInfo(var CompanyInfo: Record "Company Information")
    begin
    end;
}

