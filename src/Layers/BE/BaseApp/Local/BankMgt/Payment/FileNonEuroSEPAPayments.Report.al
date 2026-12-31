// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Bank.Payment;

using Microsoft.Bank.BankAccount;
using Microsoft.Bank.DirectDebit;
using Microsoft.Finance.Currency;
using Microsoft.Finance.Dimension;
using Microsoft.Finance.GeneralLedger.Journal;
using Microsoft.Finance.GeneralLedger.Setup;
using Microsoft.Foundation.Address;
using Microsoft.Foundation.Company;
using Microsoft.Foundation.NoSeries;
using Microsoft.Purchases.Vendor;
using Microsoft.Sales.Customer;
#if not CLEAN30
using System;
#endif
using System.Environment;
using System.IO;
using System.Telemetry;
using System.Utilities;

report 2000006 "File Non Euro SEPA Payments"
{
    Caption = 'File Non Euro SEPA Payments';
    ProcessingOnly = true;
    UseRequestPage = true;

    dataset
    {
        dataitem("Payment Journal Line"; "Payment Journal Line")
        {
            DataItemTableView = sorting("Bank Account", "Beneficiary Bank Account No.", Status, "Account Type", "Account No.", "Currency Code", "Posting Date");

            trigger OnAfterGetRecord()
            var
                NewPaymentGroup: Boolean;
            begin
                NewPaymentGroup := CheckNewGroup("Payment Journal Line");
                if NewConsolidatedPayment("Payment Journal Line") then begin
                    ExportTransactionInformation(PmtInfNode, ConsolidatedPmtJnlLine, ConsolidatedPmtMessage);
                    InitConsolidatedPayment("Payment Journal Line");
                end else
                    UpdateConsolidatedPayment("Payment Journal Line");

                if NewPaymentGroup then
                    ExportPaymentInformation(CstmrCdtTrfInitnNode, "Payment Journal Line");
            end;

            trigger OnPostDataItem()
            begin
                if not EmptyConsolidatedPayment() then
                    ExportTransactionInformation(PmtInfNode, ConsolidatedPmtJnlLine, ConsolidatedPmtMessage);
                PostPmtLines("Payment Journal Line");
            end;

            trigger OnPreDataItem()
            begin
                OnBeforePreDataItemPaymentJournalLine("Payment Journal Line");

                if ExecutionDate <> 0D then
                    ModifyAll("Posting Date", ExecutionDate);

                SetRange("Separate Line", false);
                Clear(ConsolidatedPmtJnlLine);
            end;
        }
        dataitem(SeparatePmtJnlLine; "Payment Journal Line")
        {
            DataItemTableView = sorting("Bank Account", "Beneficiary Bank Account No.", Status, "Account Type", "Account No.", "Currency Code", "Posting Date");

            trigger OnAfterGetRecord()
            begin
                if CheckNewGroup(SeparatePmtJnlLine) then
                    ExportPaymentInformation(CstmrCdtTrfInitnNode, SeparatePmtJnlLine);
                ExportTransactionInformation(PmtInfNode, SeparatePmtJnlLine, "Payment Message");
                if EmptyConsolidatedPayment() then
                    InitConsolidatedPayment(SeparatePmtJnlLine);
            end;

            trigger OnPostDataItem()
            begin
                PostPmtLines(SeparatePmtJnlLine);
            end;

            trigger OnPreDataItem()
            begin
                OnBeforePreDataItemSeparatePmtJnlLine(SeparatePmtJnlLine);

                Copy("Payment Journal Line");
                SetRange("Separate Line", true);
            end;
        }
    }

    requestpage
    {
        SaveValues = true;

        layout
        {
            area(content)
            {
                group(Options)
                {
                    Caption = 'Options';
                    field("GenJnlLine.""Journal Template Name"""; GenJnlLine."Journal Template Name")
                    {
                        ApplicationArea = Basic, Suite;
                        Caption = 'Journal Template Name';
                        NotBlank = true;
                        TableRelation = "Gen. Journal Template";
                        ToolTip = 'Specifies the name of the journal template that is used for the posting.';

                        trigger OnLookup(var Text: Text): Boolean
                        begin
                            GenJnlTemplate.SetRange(Type, GenJnlTemplate.Type::General);
                            GenJnlTemplate.Name := GenJnlLine."Journal Template Name";
                            if GenJnlTemplate.Find('=><') then;
                            if PAGE.RunModal(0, GenJnlTemplate) = ACTION::LookupOK then
                                GenJnlLine."Journal Template Name" := GenJnlTemplate.Name;
                        end;

                        trigger OnValidate()
                        begin
                            GenJnlLineJournalTemplateNameOnAfterValidate();
                        end;
                    }
                    field("GenJnlLine.""Journal Batch Name"""; GenJnlLine."Journal Batch Name")
                    {
                        ApplicationArea = Basic, Suite;
                        Caption = 'Journal Batch';
                        Lookup = true;
                        NotBlank = true;
                        ToolTip = 'Specifies the general journal batch for the non-euro SEPA payment report.';

                        trigger OnLookup(var Text: Text): Boolean
                        begin
                            GenJnlLine.TestField("Journal Template Name");
                            GenJnlTemplate.Get(GenJnlLine."Journal Template Name");
                            GenJnlBatch.SetRange("Journal Template Name", GenJnlLine."Journal Template Name");
                            GenJnlBatch.Name := GenJnlLine."Journal Batch Name";
                            if GenJnlBatch.Find('=><') then;
                            if PAGE.RunModal(0, GenJnlBatch) = ACTION::LookupOK then
                                GenJnlLine."Journal Batch Name" := GenJnlBatch.Name;
                        end;

                        trigger OnValidate()
                        begin
                            GenJnlLine.TestField("Journal Template Name");
                            GenJnlBatch.Get(GenJnlLine."Journal Template Name", GenJnlLine."Journal Batch Name");
                            GenJnlBatch.TestField("No. Series");
                        end;
                    }
                    field(AutomaticPosting; AutomaticPosting)
                    {
                        ApplicationArea = Basic, Suite;
                        Caption = 'Post General Journal Lines';
                        ToolTip = 'Specifies if you want to transfer the payment lines to the general ledger.';
                    }
                    field(IncludeDimText; IncludeDimText)
                    {
                        ApplicationArea = Basic, Suite;
                        Caption = 'Include Dimensions';
                        Editable = false;
                        Enabled = IncludeDimTextEnable;
                        ToolTip = 'Specifies the dimensions that you want to include in the report. The option is only available if the Summarize Gen. Jnl. Lines field in the Electronic Banking Setup window is selected.';

                        trigger OnAssistEdit()
                        var
                            DimSelectionBuf: Record "Dimension Selection Buffer";
                        begin
                            DimSelectionBuf.SetDimSelectionMultiple(3, REPORT::"File Non Euro SEPA Payments", IncludeDimText);
                        end;
                    }
                    field(ExecutionDate; ExecutionDate)
                    {
                        ApplicationArea = Basic, Suite;
                        Caption = 'Execution Date';
                        ToolTip = 'Specifies the desired execution date if you want an execution date that is different than the posting date on the payment journal lines. The date you enter here will overwrite the posting date on the selected journal lines.';
                    }
                    field(FileName; FileName)
                    {
                        ApplicationArea = Basic, Suite;
                        Caption = 'File Name';
                        ToolTip = 'Specifies the name of the file, including the drive and folder, to which you want to print the report.';
                        Visible = false;
                    }
                }
            }
        }

        actions
        {
        }

        trigger OnInit()
        begin
            IncludeDimTextEnable := true;
        end;

        trigger OnOpenPage()
        begin
            IncludeDimTextEnable := EBSetup."Summarize Gen. Jnl. Lines";
        end;
    }

    labels
    {
    }

    trigger OnPostReport()
    var
        TempBlob: Codeunit "Temp Blob";
        FileMgt: Codeunit "File Management";
        OutStream: OutStream;
        InStream: InStream;
        IsHandled: Boolean;
    begin
        FinishGroupHeader();
        TempBlob.CreateOutStream(OutStream, TextEncoding::UTF8);
        XMLDomDoc.WriteTo(OutStream);
        IsHandled := false;
        OnPostReportOnBeforeDownloadXmlFile(TempBlob, IsHandled);
        if not IsHandled then begin
            TempBlob.CreateInStream(InStream);

            if SaveToFileName = '' then
                SaveToFileName := NonEuroSEPAPaymentsTxt;

            FileMgt.DownloadFromStreamHandler(InStream, '', '', AllFilesDescriptionTxt, SaveToFileName);
        end;
        Clear(XMLDomDoc);
    end;

    trigger OnPreReport()
    var
        FeatureTelemetry: Codeunit "Feature Telemetry";
        SEPACTExportFile: Codeunit "SEPA CT-Export File";
        XMLRootElement: XmlElement;
        XMLNodeCurr: XmlElement;
        XMLNewChild: XmlElement;
    begin
        FeatureTelemetry.LogUptake('0000N2F', SEPACTExportFile.FeatureName(), Enum::"Feature Uptake Status"::Used);
        FeatureTelemetry.LogUsage('0000N2G', SEPACTExportFile.FeatureName(), 'Report (BE) File Non Euro SEPA Payments');

        EBSetup.Get();
        CompanyInfo.Get();

        OnBeforePreReport("Payment Journal Line", GenJnlLine, AutomaticPosting, IncludeDimText, ExecutionDate, FileName);

        if ClientTypeManagement.GetCurrentClientType() in [CLIENTTYPE::Desktop, CLIENTTYPE::Windows] then begin
            if DelChr(FileName, '<>') = '' then
                Error(Text003);

            if Exists(FileName) then
                if not Confirm(Text004, false, FileName) then
                    Error(Text005, FileName);
        end;
        if FileName = '' then
            FileName := NonEuroSEPAPaymentsFileNameTxt;

        XMLNameSpace := 'urn:iso:std:iso:20022:tech:xsd:pain.001.001.03';
        XmlDocument.ReadFrom(
          '<?xml version="1.0" encoding="UTF-8"?><Document xmlns="' + XMLNameSpace + '" xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance"></Document>', XMLDomDoc);
        XMLDomDoc.GetRoot(XMLRootElement);
        XMLNodeCurr := XMLRootElement;
        AddElement(XMLNodeCurr, 'CstmrCdtTrfInitn', '', XMLNewChild);
        CstmrCdtTrfInitnNode := XMLNewChild;
        MessageId := GetMessageID(GetExportProtocolCode("Payment Journal Line"));
        StartGroupHeader(XMLNewChild);
        PaymentInformationCounter := 0;
        NumberOfTransactions := 0;
        ControlSum := 0;

        SaveToFileName := RBMgt.ServerTempFileName('.xml');
    end;

    var
        EBSetup: Record "Electronic Banking Setup";
        ConsolidatedPmtJnlLine: Record "Payment Journal Line";
        GenJnlTemplate: Record "Gen. Journal Template";
        GenJnlBatch: Record "Gen. Journal Batch";
        CompanyInfo: Record "Company Information";
        Country: Record "Country/Region";
        BankAcc: Record "Bank Account";
        VendorBankAcc: Record "Vendor Bank Account";
        CustomerBankAcc: Record "Customer Bank Account";
        Vendor: Record Vendor;
        Customer: Record Customer;
        Currency: Record Currency;
        RBMgt: Codeunit "File Management";
        ClientTypeManagement: Codeunit "Client Type Management";
        XMLDomDoc: XmlDocument;
        CstmrCdtTrfInitnNode: XmlElement;
        GroupHeaderNode: XmlElement;
        PmtInfNode: XmlElement;
        XMLNameSpace: Text;
        ConsolidatedPmtMessage: Text[140];
        Text002: Label 'Journal %1 is not a general journal.';
        SaveToFileName: Text[250];
        MessageId: Text[35];
        PaymentInformationCounter: Integer;
        Text003: Label 'File name must be specified.';
        Text004: Label 'The %1 already exists.\\Do you want to replace the existing file?';
        Text005: Label 'The file %1 already exists.';
        NonEuroSEPAPaymentsFileNameTxt: Label 'NonEuroSEPAPayments.xml';
        NumberOfTransactions: Integer;
        ControlSum: Decimal;
        IncludeDimTextEnable: Boolean;
        AllFilesDescriptionTxt: Label 'All Files (*.*)|*.*', Comment = '{Split=r''\|''}{Locked=s''1''}';
        NonEuroSEPAPaymentsTxt: Label 'NonEuroSEPAPayments.txt';

    protected var
        GenJnlLine: Record "Gen. Journal Line";
        AutomaticPosting: Boolean;
        ExecutionDate: Date;
        IncludeDimText: Text[250];
        FileName: Text;

    local procedure PostPmtLines(var PmtJnlLine: Record "Payment Journal Line")
    var
        BalancingPostingDate: Date;
    begin
        if PmtJnlLine.IsEmpty() then
            exit;
        if ExecutionDate <> 0D then
            BalancingPostingDate := ExecutionDate
        else
            BalancingPostingDate := Today;

        PostPaymentJournal(GenJnlLine, PmtJnlLine, BalancingPostingDate);
    end;

    local procedure PostPaymentJournal(var GenJnlLine: Record "Gen. Journal Line"; var PaymentJournalLine: Record "Payment Journal Line"; BalancingPostingDate: Date)
    var
        PaymentJournalPost: Report "Payment Journal Post";
        IsHandled: Boolean;
    begin
        IsHandled := false;
        OnBeforePostPaymentJournal(GenJnlLine, PaymentJournalLine, AutomaticPosting, BalancingPostingDate, IsHandled);
        if IsHandled then
            exit;

        PaymentJournalPost.SetParameters(GenJnlLine, AutomaticPosting, Report::"File Non Euro SEPA Payments", BalancingPostingDate);
        PaymentJournalPost.SetTableView(PaymentJournalLine);
        PaymentJournalPost.RunModal();
    end;

    local procedure StartGroupHeader(var XMLNodeCurr: XmlElement)
    var
        XMLNewChild: XmlElement;
    begin
        AddElement(XMLNodeCurr, 'GrpHdr', '', XMLNewChild);
        XMLNodeCurr := XMLNewChild;
        GroupHeaderNode := XMLNewChild;

        AddElement(XMLNodeCurr, 'MsgId', MessageId, XMLNewChild);
        AddElement(XMLNodeCurr, 'CreDtTm', Format(CurrentDateTime, 19, 9), XMLNewChild);
    end;

    [Scope('OnPrem')]
    procedure FinishGroupHeader()
    var
        XMLNodeCurr: XmlElement;
        XMLNewChild: XmlElement;
    begin
        // Insert Number of Transactions and ControlSum in the Group Header
        XMLNodeCurr := GroupHeaderNode;

        AddElement(XMLNodeCurr, 'NbOfTxs', Format(NumberOfTransactions, 0, 9), XMLNewChild);
        AddElement(XMLNodeCurr, 'CtrlSum', Format(ControlSum, 0, 9), XMLNewChild);

        AddElement(XMLNodeCurr, 'InitgPty', '', XMLNewChild);
        XMLNodeCurr := XMLNewChild;

        AddElement(XMLNodeCurr, 'Nm', CompanyInfo.Name, XMLNewChild);
        AddEnterpriseNo(XMLNodeCurr, CompanyInfo."Enterprise No.");
    end;

    local procedure ExportPaymentInformation(var XMLNodeCurr: XmlElement; PmtJnlLine: Record "Payment Journal Line")
    var
        ExportProtocol: Record "Export Protocol";
        XMLNewChild: XmlElement;
        RootNode: XmlElement;
        AddressLine1: Text[110];
        ChargeBearer: Text[4];
    begin
        RootNode := XMLNodeCurr;

        PaymentInformationCounter := PaymentInformationCounter + 1;
        AddElement(XMLNodeCurr, 'PmtInf', '', XMLNewChild);
        XMLNodeCurr := XMLNewChild;
        PmtInfNode := XMLNodeCurr;

        AddElement(XMLNodeCurr, 'PmtInfId', MessageId + '-' + Format(PaymentInformationCounter), XMLNewChild);
        AddElement(XMLNodeCurr, 'PmtMtd', 'TRF', XMLNewChild);

        ExportProtocol.Get(PmtJnlLine."Export Protocol Code");
        if ExportProtocol."Grouped Payment" then
            AddElement(XMLNodeCurr, 'BtchBookg', 'true', XMLNewChild)
        else
            AddElement(XMLNodeCurr, 'BtchBookg', 'false', XMLNewChild);
        AddElement(XMLNodeCurr, 'PmtTpInf', '', XMLNewChild);

        XMLNodeCurr := XMLNewChild;
        AddElement(XMLNodeCurr, 'InstrPrty', GetInstructionPriority(PmtJnlLine."Instruction Priority"), XMLNewChild);
        XMLNodeCurr.GetParent(XMLNodeCurr);

        AddElement(XMLNodeCurr, 'ReqdExctnDt', Format(PmtJnlLine."Posting Date", 0, 9), XMLNewChild);
        AddElement(XMLNodeCurr, 'Dbtr', '', XMLNewChild);
        XMLNodeCurr := XMLNewChild;

        AddElement(XMLNodeCurr, 'Nm', CompanyInfo.Name, XMLNewChild);

        AddElement(XMLNodeCurr, 'PstlAdr', '', XMLNewChild);
        XMLNodeCurr := XMLNewChild;

        AddressLine1 := DelChr(CompanyInfo.Address, '<>') + ' ' + DelChr(CompanyInfo."Address 2", '<>');
        if DelChr(AddressLine1) <> '' then
            AddElement(XMLNodeCurr, 'StrtNm', CopyStr(AddressLine1, 1, 70), XMLNewChild);

        if DelChr(CompanyInfo."Post Code", '<>') <> '' then
            AddElement(XMLNodeCurr, 'PstCd', CopyStr(DelChr(CompanyInfo."Post Code", '<>'), 1, 16), XMLNewChild);

        if DelChr(CompanyInfo.City, '<>') <> '' then
            AddElement(XMLNodeCurr, 'TwnNm', CopyStr(DelChr(CompanyInfo.City, '<>'), 1, 35), XMLNewChild);

        GetCountry(CompanyInfo."Country/Region Code");

        if Country."ISO Code" <> '' then
            AddElement(XMLNodeCurr, 'Ctry', CopyStr(Country."ISO Code", 1, 2), XMLNewChild);

        XMLNodeCurr.GetParent(XMLNodeCurr);
        XMLNodeCurr.GetParent(XMLNodeCurr);

        AddElement(XMLNodeCurr, 'DbtrAcct', '', XMLNewChild);
        XMLNodeCurr := XMLNewChild;

        AddElement(XMLNodeCurr, 'Id', '', XMLNewChild);
        XMLNodeCurr := XMLNewChild;

        GetBankAccount(PmtJnlLine."Bank Account");
        AddElement(XMLNodeCurr, 'IBAN', CopyStr(DelChr(BankAcc.IBAN), 1, 34), XMLNewChild);
        XMLNodeCurr.GetParent(XMLNodeCurr);
        XMLNodeCurr.GetParent(XMLNodeCurr);

        AddElement(XMLNodeCurr, 'DbtrAgt', '', XMLNewChild);
        XMLNodeCurr := XMLNewChild;

        AddElement(XMLNodeCurr, 'FinInstnId', '', XMLNewChild);
        XMLNodeCurr := XMLNewChild;

        if AddBICTag(BankAcc."SWIFT Code") then
            AddElement(XMLNodeCurr, 'BIC', CopyStr(DelChr(BankAcc."SWIFT Code"), 1, 11), XMLNewChild);
        XMLNodeCurr.GetParent(XMLNodeCurr);
        XMLNodeCurr.GetParent(XMLNodeCurr);

        case PmtJnlLine."Code Expenses" of
            PmtJnlLine."Code Expenses"::" ",
          PmtJnlLine."Code Expenses"::SHA:
                ChargeBearer := 'SHAR';
            PmtJnlLine."Code Expenses"::BEN:
                ChargeBearer := 'CRED';
            PmtJnlLine."Code Expenses"::OUR:
                ChargeBearer := 'DEBT';
        end;

        AddElement(XMLNodeCurr, 'ChrgBr', ChargeBearer, XMLNewChild);

        XMLNodeCurr := RootNode;
    end;

#if not CLEAN30
    [Scope('OnPrem')]
    [Obsolete('Use the ExportTransactionInformation overload with a native XmlElement parameter instead.', '30.0')]
    procedure ExportTransactionInformation(XMLNodeCurr: DotNet XmlNode; PmtJnlLine: Record "Payment Journal Line"; PaymentMessage: Text[140])
    var
        TargetXmlElement: XmlElement;
        CurrentXmlElement: XmlElement;
        SavedXMLNameSpace: Text;
        ExistingChildCount: Integer;
    begin
        ConvertFromDotNetXmlNode(XMLNodeCurr, TargetXmlElement, SavedXMLNameSpace, ExistingChildCount);
        CurrentXmlElement := TargetXmlElement;
        ExportTransactionInformation(CurrentXmlElement, PmtJnlLine, PaymentMessage);
        AppendNewChildrenToDotNetXmlNode(TargetXmlElement, ExistingChildCount, XMLNodeCurr);
        MoveDotNetXmlNode(XMLNodeCurr, TargetXmlElement, CurrentXmlElement);
        XMLNameSpace := SavedXMLNameSpace;
    end;

    [Scope('OnPrem')]
    [Obsolete('Use the AddEnterpriseNo overload with a native XmlElement parameter instead.', '30.0')]
    procedure AddEnterpriseNo(XMLNodeCurr: DotNet XmlNode; EnterpriseNo: Text[50])
    var
        TargetXmlElement: XmlElement;
        CurrentXmlElement: XmlElement;
        SavedXMLNameSpace: Text;
        ExistingChildCount: Integer;
    begin
        ConvertFromDotNetXmlNode(XMLNodeCurr, TargetXmlElement, SavedXMLNameSpace, ExistingChildCount);
        CurrentXmlElement := TargetXmlElement;
        AddEnterpriseNo(CurrentXmlElement, EnterpriseNo);
        AppendNewChildrenToDotNetXmlNode(TargetXmlElement, ExistingChildCount, XMLNodeCurr);
        MoveDotNetXmlNode(XMLNodeCurr, TargetXmlElement, CurrentXmlElement);
        XMLNameSpace := SavedXMLNameSpace;
    end;

    local procedure ConvertFromDotNetXmlNode(SourceXmlNode: DotNet XmlNode; var TargetXmlElement: XmlElement; var SavedXMLNameSpace: Text; var ExistingChildCount: Integer)
    var
        TargetXmlDocument: XmlDocument;
        ReadOptions: XmlReadOptions;
    begin
        ReadOptions.PreserveWhitespace(true);
        XmlDocument.ReadFrom(SourceXmlNode.OuterXml, ReadOptions, TargetXmlDocument);
        TargetXmlDocument.GetRoot(TargetXmlElement);
        ExistingChildCount := TargetXmlElement.GetChildNodes().Count();
        SavedXMLNameSpace := XMLNameSpace;
        // The legacy overloads created unqualified children even under a namespaced parent.
        Clear(XMLNameSpace);
    end;

    local procedure MoveDotNetXmlNode(var DotNetXmlNode: DotNet XmlNode; StartXmlElement: XmlElement; EndXmlElement: XmlElement)
    var
        Ancestors: XmlNodeList;
        PrecedingSiblings: XmlNodeList;
        AncestorXmlNode: XmlNode;
        ChildIndexes: List of [Integer];
        StartDepth: Integer;
        Depth: Integer;
        ChildIndex: Integer;
    begin
        // The DotNet parameter behaved by reference: the original procedures could leave the caller's node on a nested element.
        // Move the caller's node the same way the native procedure moved its element.
        StartXmlElement.SelectNodes('ancestor::node()', Ancestors);
        StartDepth := Ancestors.Count();
        EndXmlElement.SelectNodes('ancestor::node()', Ancestors);
        if Ancestors.Count() <= StartDepth then
            exit;
        AncestorXmlNode := EndXmlElement.AsXmlNode();
        for Depth := Ancestors.Count() downto StartDepth + 1 do begin
            AncestorXmlNode.SelectNodes('preceding-sibling::node()', PrecedingSiblings);
            ChildIndexes.Insert(1, PrecedingSiblings.Count());
            AncestorXmlNode.SelectSingleNode('..', AncestorXmlNode);
        end;
        foreach ChildIndex in ChildIndexes do
            DotNetXmlNode := DotNetXmlNode.ChildNodes.Item(ChildIndex);
    end;

    local procedure AppendNewChildrenToDotNetXmlNode(SourceXmlElement: XmlElement; ExistingChildCount: Integer; TargetXmlNode: DotNet XmlNode)
    var
        ChildDotNetXmlDocument: DotNet XmlDocument;
        WriteOptions: XmlWriteOptions;
        ChildXmlNodes: XmlNodeList;
        ChildXmlNode: XmlNode;
        ChildXmlText: Text;
        i: Integer;
    begin
        // The DotNet node is changed in place, as the original procedures did, so references held by the caller stay valid.
        WriteOptions.PreserveWhitespace(true);
        ChildXmlNodes := SourceXmlElement.GetChildNodes();
        for i := ExistingChildCount + 1 to ChildXmlNodes.Count() do begin
            ChildXmlNodes.Get(i, ChildXmlNode);
            if ChildXmlNode.IsXmlElement() then begin
                ChildXmlNode.AsXmlElement().WriteTo(WriteOptions, ChildXmlText);
                ChildDotNetXmlDocument := ChildDotNetXmlDocument.XmlDocument();
                ChildDotNetXmlDocument.PreserveWhitespace := true;
                ChildDotNetXmlDocument.LoadXml(ChildXmlText);
                TargetXmlNode.AppendChild(TargetXmlNode.OwnerDocument.ImportNode(ChildDotNetXmlDocument.DocumentElement, true));
            end;
        end;
    end;
#endif
    [Scope('OnPrem')]
    procedure ExportTransactionInformation(var XMLNodeCurr: XmlElement; PmtJnlLine: Record "Payment Journal Line"; PaymentMessage: Text[140])
    var
        GLSetup: Record "General Ledger Setup";
        XMLNewChild: XmlElement;
        RootNode: XmlElement;
        AddressLine1: Text[110];
        ISOCurrCode: Text[3];
        IBANTransfer: Boolean;
    begin
        OnBeforeExportTransactionInformation(PmtJnlLine, PaymentMessage);

        GLSetup.Get();
        RootNode := XMLNodeCurr;
        NumberOfTransactions += 1;
        ControlSum += PmtJnlLine.Amount;

        AddElement(XMLNodeCurr, 'CdtTrfTxInf', '', XMLNewChild);
        XMLNodeCurr := XMLNewChild;

        AddElement(XMLNodeCurr, 'PmtId', '', XMLNewChild);
        XMLNodeCurr := XMLNewChild;

        AddElement(XMLNodeCurr, 'EndToEndId', CutText(PaymentMessage, 35), XMLNewChild);
        XMLNodeCurr.GetParent(XMLNodeCurr);

        AddElement(XMLNodeCurr, 'Amt', '', XMLNewChild);
        XMLNodeCurr := XMLNewChild;

        AddElement(XMLNodeCurr, 'InstdAmt', Format(PmtJnlLine.Amount, 0, '<Precision,2:2><Standard Format,9>'), XMLNewChild);
        if PmtJnlLine."Currency Code" = '' then
            ISOCurrCode := CopyStr(GLSetup."LCY Code", 1, 3)
        else begin
            GetCurrency(PmtJnlLine."Currency Code");
            ISOCurrCode := CopyStr(Currency."ISO Code", 1, 3);
        end;
        AddAttribute(XMLNewChild, 'Ccy', ISOCurrCode);
        XMLNodeCurr.GetParent(XMLNodeCurr);
        AddElement(XMLNodeCurr, 'CdtrAgt', '', XMLNewChild);
        XMLNodeCurr := XMLNewChild;

        AddElement(XMLNodeCurr, 'FinInstnId', '', XMLNewChild);
        XMLNodeCurr := XMLNewChild;

        if AddBICTag(PmtJnlLine."SWIFT Code") then
            AddElement(XMLNodeCurr, 'BIC', CopyStr(DelChr(PmtJnlLine."SWIFT Code"), 1, 11), XMLNewChild);
        case PmtJnlLine."Account Type" of
            PmtJnlLine."Account Type"::Vendor:
                begin
                    GetVendorBankAccount(PmtJnlLine."Account No.", PmtJnlLine."Beneficiary Bank Account");
                    AddElement(XMLNodeCurr, 'Nm', VendorBankAcc.Name, XMLNewChild);
                    AddElement(XMLNodeCurr, 'PstlAdr', '', XMLNewChild);
                    XMLNodeCurr := XMLNewChild;

                    AddressLine1 := DelChr(VendorBankAcc.Address, '<>') + ' ' + DelChr(VendorBankAcc."Address 2", '<>');
                    if DelChr(AddressLine1) <> '' then
                        AddElement(XMLNodeCurr, 'StrtNm', CopyStr(AddressLine1, 1, 70), XMLNewChild);

                    if DelChr(VendorBankAcc."Post Code", '<>') <> '' then
                        AddElement(XMLNodeCurr, 'PstCd', CopyStr(DelChr(VendorBankAcc."Post Code", '<>'), 1, 16), XMLNewChild);

                    if DelChr(VendorBankAcc.City, '<>') <> '' then
                        AddElement(XMLNodeCurr, 'TwnNm', CopyStr(DelChr(VendorBankAcc.City, '<>'), 1, 35), XMLNewChild);

                    GetCountry(VendorBankAcc."Country/Region Code");
                    if Country."ISO Code" <> '' then
                        AddElement(XMLNodeCurr, 'Ctry', CopyStr(Country."ISO Code", 1, 2), XMLNewChild);
                    XMLNodeCurr.GetParent(XMLNodeCurr);
                    XMLNodeCurr.GetParent(XMLNodeCurr);
                    XMLNodeCurr.GetParent(XMLNodeCurr);

                    AddElement(XMLNodeCurr, 'Cdtr', '', XMLNewChild);
                    XMLNodeCurr := XMLNewChild;

                    GetVendor(PmtJnlLine."Account No.");
                    AddElement(XMLNodeCurr, 'Nm', CopyStr(Vendor.Name, 1, 70), XMLNewChild);
                    AddElement(XMLNodeCurr, 'PstlAdr', '', XMLNewChild);
                    XMLNodeCurr := XMLNewChild;

                    AddressLine1 := DelChr(Vendor.Address, '<>') + ' ' + DelChr(Vendor."Address 2", '<>');
                    if DelChr(AddressLine1) <> '' then
                        AddElement(XMLNodeCurr, 'StrtNm', CopyStr(AddressLine1, 1, 70), XMLNewChild);

                    if DelChr(Vendor."Post Code", '<>') <> '' then
                        AddElement(XMLNodeCurr, 'PstCd', CopyStr(DelChr(Vendor."Post Code", '<>'), 1, 16), XMLNewChild);

                    if DelChr(Vendor.City, '<>') <> '' then
                        AddElement(XMLNodeCurr, 'TwnNm', CopyStr(DelChr(Vendor.City, '<>'), 1, 35), XMLNewChild);

                    GetCountry(Vendor."Country/Region Code");
                    if Country."ISO Code" <> '' then
                        AddElement(XMLNodeCurr, 'Ctry', CopyStr(Country."ISO Code", 1, 2), XMLNewChild);

                    XMLNodeCurr.GetParent(XMLNodeCurr);
                end;
            PmtJnlLine."Account Type"::Customer:
                begin
                    GetCustomerBankAccount(PmtJnlLine."Account No.", PmtJnlLine."Beneficiary Bank Account");
                    AddElement(XMLNodeCurr, 'Nm', CustomerBankAcc.Name, XMLNewChild);
                    AddElement(XMLNodeCurr, 'PstlAdr', '', XMLNewChild);
                    XMLNodeCurr := XMLNewChild;

                    AddressLine1 := DelChr(CustomerBankAcc.Address, '<>') + ' ' + DelChr(CustomerBankAcc."Address 2", '<>');
                    if DelChr(AddressLine1) <> '' then
                        AddElement(XMLNodeCurr, 'StrtNm', CopyStr(AddressLine1, 1, 70), XMLNewChild);

                    if DelChr(CustomerBankAcc."Post Code", '<>') <> '' then
                        AddElement(XMLNodeCurr, 'PstCd', CopyStr(DelChr(CustomerBankAcc."Post Code", '<>'), 1, 16), XMLNewChild);

                    if DelChr(CustomerBankAcc.City, '<>') <> '' then
                        AddElement(XMLNodeCurr, 'TwnNm', CopyStr(DelChr(CustomerBankAcc.City, '<>'), 1, 35), XMLNewChild);

                    GetCountry(CustomerBankAcc."Country/Region Code");
                    if Country."ISO Code" <> '' then
                        AddElement(XMLNodeCurr, 'Ctry', CopyStr(Country."ISO Code", 1, 2), XMLNewChild);
                    XMLNodeCurr.GetParent(XMLNodeCurr);
                    XMLNodeCurr.GetParent(XMLNodeCurr);
                    XMLNodeCurr.GetParent(XMLNodeCurr);

                    AddElement(XMLNodeCurr, 'Cdtr', '', XMLNewChild);
                    XMLNodeCurr := XMLNewChild;

                    GetCustomer(PmtJnlLine."Account No.");
                    AddElement(XMLNodeCurr, 'Nm', CopyStr(Customer.Name, 1, 70), XMLNewChild);
                    AddElement(XMLNodeCurr, 'PstlAdr', '', XMLNewChild);
                    XMLNodeCurr := XMLNewChild;

                    AddressLine1 := DelChr(Customer.Address, '<>') + ' ' + DelChr(Customer."Address 2", '<>');
                    if DelChr(AddressLine1) <> '' then
                        AddElement(XMLNodeCurr, 'StrtNm', CopyStr(AddressLine1, 1, 70), XMLNewChild);

                    if DelChr(Customer."Post Code", '<>') <> '' then
                        AddElement(XMLNodeCurr, 'PstCd', CopyStr(DelChr(Customer."Post Code", '<>'), 1, 16), XMLNewChild);

                    if DelChr(Customer.City, '<>') <> '' then
                        AddElement(XMLNodeCurr, 'TwnNm', CopyStr(DelChr(Customer.City, '<>'), 1, 35), XMLNewChild);

                    GetCountry(Customer."Country/Region Code");
                    if Country."ISO Code" <> '' then
                        AddElement(XMLNodeCurr, 'Ctry', CopyStr(Country."ISO Code", 1, 2), XMLNewChild);

                    XMLNodeCurr.GetParent(XMLNodeCurr);
                end;
        end;
        XMLNodeCurr.GetParent(XMLNodeCurr);

        AddElement(XMLNodeCurr, 'CdtrAcct', '', XMLNewChild);
        XMLNodeCurr := XMLNewChild;

        AddElement(XMLNodeCurr, 'Id', '', XMLNewChild);
        XMLNodeCurr := XMLNewChild;
        // If IBAN Transfer then Export IBAN else BBAN
        IBANTransfer := (PmtJnlLine."Beneficiary IBAN" <> '') and Country."IBAN Country/Region";
        if IBANTransfer then
            AddElement(XMLNodeCurr, 'IBAN', CopyStr(DelChr(PmtJnlLine."Beneficiary IBAN"), 1, 34), XMLNewChild)
        else begin
            AddElement(XMLNodeCurr, 'Othr', '', XMLNewChild);
            XMLNodeCurr := XMLNewChild;
            AddElement(XMLNodeCurr, 'Id', PmtJnlLine."Beneficiary Bank Account No.", XMLNewChild);
            XMLNodeCurr.GetParent(XMLNodeCurr);
        end;
        XMLNodeCurr.GetParent(XMLNodeCurr);
        XMLNodeCurr.GetParent(XMLNodeCurr);

        AddElement(XMLNodeCurr, 'RmtInf', '', XMLNewChild);
        XMLNodeCurr := XMLNewChild;

        AddElement(XMLNodeCurr, 'Ustrd', PaymentMessage, XMLNewChild);

        XMLNodeCurr := RootNode;
    end;

    local procedure GetMessageID(ExportProtocolCode: Code[20]): Text[35]
    var
        ExportProtocol: Record "Export Protocol";
        NoSeries: Codeunit "No. Series";
    begin
        ExportProtocol.Get(ExportProtocolCode);
        exit(NoSeries.GetNextNo(ExportProtocol."Export No. Series", Today()));
    end;

    local procedure GetExportProtocolCode(var PmtJnlLine: Record "Payment Journal Line"): Code[20]
    var
        ExportProtocolCode: Code[20];
    begin
        PmtJnlLine.FilterGroup(2);
        ExportProtocolCode := PmtJnlLine.GetRangeMax("Export Protocol Code");
        PmtJnlLine.FilterGroup(0);
        exit(ExportProtocolCode);
    end;

    [Scope('OnPrem')]
    procedure GetCountry(CountryCode: Code[10])
    begin
        if CountryCode <> Country.Code then
            if not Country.Get(CountryCode) then
                Country.Init();
    end;

    [Scope('OnPrem')]
    procedure GetBankAccount(BankAccCode: Code[20])
    begin
        if BankAcc."No." <> BankAccCode then
            if not BankAcc.Get(BankAccCode) then
                BankAcc.Init();
    end;

    [Scope('OnPrem')]
    procedure GetVendorBankAccount(VendorNo: Code[20]; BankAccCode: Code[20])
    begin
        if (VendorNo <> VendorBankAcc."Vendor No.") or (BankAccCode <> VendorBankAcc.Code) then
            if not VendorBankAcc.Get(VendorNo, BankAccCode) then
                VendorBankAcc.Init();
    end;

    [Scope('OnPrem')]
    procedure GetCustomerBankAccount(CustomerNo: Code[20]; BankAccCode: Code[20])
    begin
        if (CustomerNo <> CustomerBankAcc."Customer No.") or (BankAccCode <> CustomerBankAcc.Code) then
            if not CustomerBankAcc.Get(CustomerNo, BankAccCode) then
                CustomerBankAcc.Init();

        OnAfterGetCustomerBankAccount(CustomerBankAcc, "Payment Journal Line");
    end;

    [Scope('OnPrem')]
    procedure GetVendor(VendorNo: Code[20])
    begin
        if Vendor."No." <> VendorNo then
            if not Vendor.Get(VendorNo) then
                Vendor.Init();
    end;

    [Scope('OnPrem')]
    procedure GetCustomer(CustomerNo: Code[20])
    begin
        if Customer."No." <> CustomerNo then
            if not Customer.Get(CustomerNo) then
                Customer.Init();
    end;

    [Scope('OnPrem')]
    procedure GetCurrency(CurrencyCode: Code[10])
    begin
        if Currency.Code <> CurrencyCode then
            if not Currency.Get(CurrencyCode) then
                Currency.Init();
    end;

    local procedure GetInstructionPriority(InstructionPriorityOption: Option): Text[10]
    var
        DummyPaymentJournalLine: Record "Payment Journal Line";
    begin
        if InstructionPriorityOption = DummyPaymentJournalLine."Instruction Priority"::High then
            exit('HIGH');
        exit('NORM');
    end;

    procedure CheckNewGroup(PmtJnlLine: Record "Payment Journal Line") ReturnValue: Boolean
    begin
        if EmptyConsolidatedPayment() then
            exit(true);

        ReturnValue :=
              (ConsolidatedPmtJnlLine."Bank Account" <> PmtJnlLine."Bank Account") or
              (ConsolidatedPmtJnlLine."Currency Code" <> PmtJnlLine."Currency Code") or
              (ConsolidatedPmtJnlLine."Posting Date" <> PmtJnlLine."Posting Date") or
              (ConsolidatedPmtJnlLine."Instruction Priority" <> PmtJnlLine."Instruction Priority") or
              (ConsolidatedPmtJnlLine."Code Expenses" <> PmtJnlLine."Code Expenses");

        OnAfterCheckNewGroup(PmtJnlLine, ConsolidatedPmtJnlLine, ReturnValue);

        exit(ReturnValue);
    end;

    local procedure EmptyConsolidatedPayment(): Boolean
    begin
        exit(ConsolidatedPmtJnlLine."Bank Account" = '');
    end;

    local procedure NewConsolidatedPayment(PmtJnlLine: Record "Payment Journal Line") ReturnValue: Boolean
    begin
        if EmptyConsolidatedPayment() then
            exit(false);

        ReturnValue :=
              CheckNewGroup(PmtJnlLine) or
              IsPaymentMessageTooLong(PmtJnlLine."Payment Message") or
              (ConsolidatedPmtJnlLine."Account Type" <> PmtJnlLine."Account Type") or
              (ConsolidatedPmtJnlLine."Account No." <> PmtJnlLine."Account No.") or
              (ConsolidatedPmtJnlLine."Beneficiary Bank Account No." <> PmtJnlLine."Beneficiary Bank Account No.");

        OnAfterNewConsolidatedPayment(PmtJnlLine, ConsolidatedPmtJnlLine, ReturnValue);

        exit(ReturnValue);
    end;

    local procedure InitConsolidatedPayment(PmtJnlLine: Record "Payment Journal Line")
    begin
        ConsolidatedPmtJnlLine := PmtJnlLine;
        ConsolidatedPmtMessage := ConsolidatedPmtJnlLine."Payment Message";
    end;

    local procedure UpdateConsolidatedPayment(PmtJnlLine: Record "Payment Journal Line")
    begin
        if EmptyConsolidatedPayment() then
            InitConsolidatedPayment(PmtJnlLine)
        else begin
            ConsolidatedPmtJnlLine.Amount := ConsolidatedPmtJnlLine.Amount + PmtJnlLine.Amount;
            UpdateConsolidatedPmtMessage(PmtJnlLine."Payment Message");
        end;
    end;

    local procedure UpdateConsolidatedPmtMessage(PaymentMessage: Text[100])
    var
        NewMessage: Text[1024];
    begin
        NewMessage := ConcatenatedPmtMessage(PaymentMessage);
        if EBSetup."Cut off Payment Message Texts" then
            ConsolidatedPmtMessage := CopyStr(
                CutText(NewMessage, MaxStrLen(ConsolidatedPmtMessage)),
                1, MaxStrLen(ConsolidatedPmtMessage))
        else
            ConsolidatedPmtMessage := CopyStr(NewMessage, 1, MaxStrLen(ConsolidatedPmtMessage));
    end;

    procedure IsPaymentMessageTooLong(PaymentMessage: Text[100]): Boolean
    begin
        if not EBSetup."Cut off Payment Message Texts" then
            exit(StrLen(ConcatenatedPmtMessage(PaymentMessage)) > MaxStrLen(ConsolidatedPmtMessage));
        exit(false);
    end;

    local procedure ConcatenatedPmtMessage(PaymentMessage: Text[100]): Text[1024]
    begin
        exit(ConsolidatedPmtMessage + ' ' + PaymentMessage);
    end;

    local procedure CutText(OriginalText: Text[1024]; MaxLength: Integer) Text: Text[1024]
    begin
        Text := OriginalText;
        if DelChr(Text, '<>') = '' then
            Text := 'NOTPROVIDED';
        AddCutMarker(Text, MaxLength);
    end;

    local procedure AddCutMarker(var Text: Text[1024]; MaxLength: Integer)
    var
        CutMarker: Text[30];
    begin
        CutMarker := '...';
        if StrLen(Text) > MaxLength then
            Text := CopyStr(Text, 1, MaxLength - StrLen(CutMarker)) + CutMarker;
    end;

    [Scope('OnPrem')]
    procedure AddEnterpriseNo(var XMLNodeCurr: XmlElement; EnterpriseNo: Text[50])
    var
        XMLNewChild: XmlElement;
    begin
        if DelChr(EnterpriseNo, '<>') <> '' then begin
            AddElement(XMLNodeCurr, 'Id', '', XMLNewChild);
            XMLNodeCurr := XMLNewChild;

            AddElement(XMLNodeCurr, 'OrgId', '', XMLNewChild);
            XMLNodeCurr := XMLNewChild;

            AddElement(XMLNodeCurr, 'Othr', '', XMLNewChild);
            XMLNodeCurr := XMLNewChild;

            AddElement(XMLNodeCurr, 'Id', EnterpriseNo, XMLNewChild);
            AddElement(XMLNodeCurr, 'Issr', 'KBO-BCE', XMLNewChild);
        end;
    end;

    local procedure AddElement(var XMLNode: XmlElement; NodeName: Text[250]; NodeText: Text[250]; var CreatedXMLNode: XmlElement): Boolean
    var
        NewChildNode: XmlElement;
    begin
        if NodeText <> '' then
            NewChildNode := XmlElement.Create(NodeName, XMLNameSpace, NodeText)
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

    local procedure GenJnlLineJournalTemplateNameOnAfterValidate()
    begin
        GenJnlTemplate.Get(GenJnlLine."Journal Template Name");
        if GenJnlTemplate.Type <> GenJnlTemplate.Type::General then
            Error(Text002, GenJnlTemplate.Name);
    end;

    local procedure AddBICTag(SwiftCode: Code[20]) AddTag: Boolean
    begin
        AddTag := true;
        OnAddBICTag(SwiftCode, AddTag);
    end;

    [IntegrationEvent(false, false)]
    local procedure OnAfterCheckNewGroup(PaymentJournalLine: Record "Payment Journal Line"; ConsolidatedPaymentJournalLine: Record "Payment Journal Line"; var ReturnValue: Boolean)
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnAfterGetCustomerBankAccount(var CustomerBankAccount: Record "Customer Bank Account"; PaymentJournalLine: Record "Payment Journal Line")
    begin
    end;

    [IntegrationEvent(true, false)]
    local procedure OnAfterNewConsolidatedPayment(PaymentJournalLine: Record "Payment Journal Line"; ConsolidatedPaymentJournalLine: Record "Payment Journal Line"; var ReturnValue: Boolean)
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnBeforeExportTransactionInformation(var PaymentJournalLine: Record "Payment Journal Line"; var PaymentMessage: Text[140]);
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnBeforePostPaymentJournal(var GenJnlLine: Record "Gen. Journal Line"; var PaymentJournalLine: Record "Payment Journal Line"; AutomaticPosting: Boolean; BalancingPostingDate: Date; var IsHandled: Boolean);
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnBeforePreDataItemPaymentJournalLine(var PaymentJournalLine: Record "Payment Journal Line");
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnBeforePreReport(var PaymentJournalLine: Record "Payment Journal Line"; var GenJnlLine: Record "Gen. Journal Line"; var AutomaticPosting: Boolean; var IncludeDimText: Text[250]; var ExecutionDate: Date; var FileName: Text);
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnBeforePreDataItemSeparatePmtJnlLine(var PaymentJournalLine: Record "Payment Journal Line");
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnPostReportOnBeforeDownloadXmlFile(var TempBlob: Codeunit "Temp Blob"; var IsHandled: Boolean);
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnAddBICTag(SwiftCode: Code[20]; var AddTag: Boolean)
    begin
    end;
}

