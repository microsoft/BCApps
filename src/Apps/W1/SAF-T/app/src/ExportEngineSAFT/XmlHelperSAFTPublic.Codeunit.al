// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Finance.AuditFileExport;

using System.Xml;

codeunit 5292 "Xml Helper SAF-T Public"
{
    Access = Public;

    var
        XMLDOMManagement: Codeunit "XML DOM Management";
        CurrXmlElement: array[100] of XmlElement;
        JournalTypes: Dictionary of [Text, Text];
        NamespaceUri: Text;
        UTF8BOMSymbols: Text;
        AuditFileVersion: Text;
        Depth: Integer;
        IsInitialized: Boolean;
        MandatorySectionsInEachFile: Boolean;
        CurrencyInfoForLCYAmounts: Boolean;
        AnalysisAmount: Boolean;
        SystemID: Boolean;
        InvoiceLineAccountID: Boolean;
        TaxInfoTotalsWithoutVATEntries: Boolean;
        SkipShipPointWithoutAddress: Boolean;
        Deductibles: Boolean;
        SelectionDates: Boolean;
        MajorMinorSoftwareVersion: Boolean;
        SchemaCompliance: Boolean;
        NotPossibleToInsertErr: label 'Not possible to insert element %1', Comment = '%1 - node text';
        DefaultAuditFileVersionTxt: Label '1.0', Locked = true;

    /// <summary>
    /// Initializes the dummy root node to which all other nodes are added.
    /// The list of child nodes of the dummy root node is returned by the GetXmlNodes function.
    /// </summary>
    procedure Initialize()
    begin
        Clear(CurrXmlElement);
        Depth := 1;
        UTF8BOMSymbols := XMLDOMManagement.GetUTF8BOMSymbols();
        CreateRootElement('DummyRootNode', '');
        IsInitialized := true;
    end;

    /// <summary>
    /// Sets the NamespaceUri that is later used in the functions which create XML nodes.
    /// </summary>
    procedure InitNamespace(NewNamespaceUri: Text)
    begin
        NamespaceUri := NewNamespaceUri;
    end;

    /// <summary>
    /// Adds the child node to the current node and sets that child node as a parent for the next nodes.
    /// </summary>
    procedure AddNewXmlNode(NodeName: Text; NodeText: Text)
    var
        NewXmlElement: XmlElement;
    begin
        if not IsInitialized then
            Initialize();

        ClearUTF8BOMSymbols(NodeText);
        AddXmlElement(NewXmlElement, NodeName, NodeText);
        Depth += 1;
        CurrXmlElement[Depth] := NewXmlElement;
    end;

    /// <summary>
    /// Adds the child node to the current node. Node is not added if the content is empty.
    /// </summary>
    procedure AppendXmlNode(NodeName: Text; NodeText: Text)
    var
        NewXmlElement: XmlElement;
    begin
        if not IsInitialized then
            Initialize();
        ClearUTF8BOMSymbols(NodeText);
        if NodeText <> '' then
            AddXmlElement(NewXmlElement, NodeName, NodeText);
    end;

    /// <summary>
    /// Adds the child node to the current node. Node content can be empty.
    /// </summary>
    procedure AppendXmlNodeEmptyContentAllowed(NodeName: Text; NodeText: Text)
    var
        NewXMLElement: XmlElement;
    begin
        if not IsInitialized then
            Initialize();
        ClearUTF8BOMSymbols(NodeText);
        AddXmlElement(NewXMLElement, NodeName, NodeText);
    end;

    /// <summary>
    /// Selects the parent node of the current node, i.e. "closes" the current XML node.
    /// </summary>
    procedure FinalizeXmlNode()
    begin
        Depth -= 1;
        if Depth < 0 then
            Error('Incorrect XML structure');
    end;

    /// <summary>
    /// Returns the list of child nodes of the dummy root node.
    /// </summary>
    procedure GetXmlNodes() RootXmlNodes: XmlNodeList
    begin
        // get children of dummy root node
        RootXmlNodes := CurrXmlElement[1].GetChildElements();
    end;

    /// <summary>
    /// Sets the value of the AuditFileVersion element in the header of the xml file. Used by the ExportOptionsSAFT interface.
    /// </summary>
    procedure SetAuditFileVersion(NewAuditFileVersion: Text)
    begin
        AuditFileVersion := NewAuditFileVersion;
    end;

    /// <summary>
    /// Returns the value of the AuditFileVersion element in the header of the xml file. The default value is 1.0.
    /// </summary>
    procedure GetAuditFileVersion(): Text
    begin
        if AuditFileVersion = '' then
            exit(DefaultAuditFileVersionTxt);
        exit(AuditFileVersion);
    end;

    /// <summary>
    /// Sets the value of the Type element of the journal which is exported for the specified SAF-T source code. Used by the ExportOptionsSAFT interface.
    /// </summary>
    procedure SetJournalType(SourceCodeSAFT: Code[9]; JournalType: Text)
    begin
        JournalTypes.Set(SourceCodeSAFT, JournalType);
    end;

    /// <summary>
    /// Returns the value of the Type element of the journal which is exported for the specified SAF-T source code.
    /// By default, the SAF-T source code is used as the journal type.
    /// </summary>
    procedure GetJournalType(SourceCodeSAFT: Code[9]): Text
    begin
        if JournalTypes.ContainsKey(SourceCodeSAFT) then
            exit(JournalTypes.Get(SourceCodeSAFT));
        exit(SourceCodeSAFT);
    end;

    /// <summary>
    /// Specifies that every xml file contains the MasterFiles node with general ledger accounts and the tax table, and the GeneralLedgerEntries node with at least one journal.
    /// </summary>
    procedure SetExportMandatorySectionsInEachFile(NewValue: Boolean)
    begin
        MandatorySectionsInEachFile := NewValue;
    end;

    procedure ExportMandatorySectionsInEachFile(): Boolean
    begin
        exit(MandatorySectionsInEachFile);
    end;

    /// <summary>
    /// Specifies that the CurrencyCode, CurrencyAmount and ExchangeRate elements are exported for amounts in local currency.
    /// </summary>
    procedure SetExportCurrencyInfoForLCYAmounts(NewValue: Boolean)
    begin
        CurrencyInfoForLCYAmounts := NewValue;
    end;

    procedure ExportCurrencyInfoForLCYAmounts(): Boolean
    begin
        exit(CurrencyInfoForLCYAmounts);
    end;

    /// <summary>
    /// Specifies that the AnalysisAmount element is exported for every dimension (Analysis node).
    /// </summary>
    procedure SetExportAnalysisAmount(NewValue: Boolean)
    begin
        AnalysisAmount := NewValue;
    end;

    procedure ExportAnalysisAmount(): Boolean
    begin
        exit(AnalysisAmount);
    end;

    /// <summary>
    /// Specifies that the SystemID element with the transaction number is exported for every general ledger transaction.
    /// </summary>
    procedure SetExportSystemID(NewValue: Boolean)
    begin
        SystemID := NewValue;
    end;

    procedure ExportSystemID(): Boolean
    begin
        exit(SystemID);
    end;

    /// <summary>
    /// Specifies that the AccountID element is exported for every line of sales and purchase invoices and credit memos.
    /// </summary>
    procedure SetExportInvoiceLineAccountID(NewValue: Boolean)
    begin
        InvoiceLineAccountID := NewValue;
    end;

    procedure ExportInvoiceLineAccountID(): Boolean
    begin
        exit(InvoiceLineAccountID);
    end;

    /// <summary>
    /// Specifies that the TaxInformationTotals node is exported for invoices and credit memos without VAT entries.
    /// </summary>
    procedure SetExportTaxInfoTotalsWithoutVATEntries(NewValue: Boolean)
    begin
        TaxInfoTotalsWithoutVATEntries := NewValue;
    end;

    procedure ExportTaxInfoTotalsWithoutVATEntries(): Boolean
    begin
        exit(TaxInfoTotalsWithoutVATEntries);
    end;

    /// <summary>
    /// Specifies that the ShipTo and ShipFrom nodes are not exported when there is no address to export.
    /// </summary>
    procedure SetSkipShippingPointWithoutAddress(NewValue: Boolean)
    begin
        SkipShipPointWithoutAddress := NewValue;
    end;

    procedure SkipShippingPointWithoutAddress(): Boolean
    begin
        exit(SkipShipPointWithoutAddress);
    end;

    /// <summary>
    /// Specifies that the Deductibles node is exported for the tax information of general ledger entry lines with non-deductible VAT.
    /// </summary>
    procedure SetExportDeductibles(NewValue: Boolean)
    begin
        Deductibles := NewValue;
    end;

    procedure ExportDeductibles(): Boolean
    begin
        exit(Deductibles);
    end;

    /// <summary>
    /// Specifies that the SelectionStartDate and SelectionEndDate elements are exported in the selection criteria of the header.
    /// </summary>
    procedure SetExportSelectionDates(NewValue: Boolean)
    begin
        SelectionDates := NewValue;
    end;

    procedure ExportSelectionDates(): Boolean
    begin
        exit(SelectionDates);
    end;

    /// <summary>
    /// Specifies that the SoftwareVersion element in the header contains only the major and minor version of the application, for example 30.0.
    /// </summary>
    procedure SetExportMajorMinorSoftwareVersion(NewValue: Boolean)
    begin
        MajorMinorSoftwareVersion := NewValue;
    end;

    procedure ExportMajorMinorSoftwareVersion(): Boolean
    begin
        exit(MajorMinorSoftwareVersion);
    end;

    /// <summary>
    /// Specifies that the export avoids content which is not valid against the SAF-T schema:
    /// empty list nodes are not exported, records with missing mandatory data are skipped, values are fitted to the allowed formats,
    /// and missing mandatory values are taken from a fallback (for example the company country for addresses without a country).
    /// </summary>
    procedure SetEnforceSchemaCompliance(NewValue: Boolean)
    begin
        SchemaCompliance := NewValue;
    end;

    procedure EnforceSchemaCompliance(): Boolean
    begin
        exit(SchemaCompliance);
    end;

    local procedure AddXmlElement(var NewXmlElement: XmlElement; Name: Text; NodeText: Text)
    begin
        NewXmlElement := XmlElement.Create(Name, NamespaceUri, NodeText);
        if not CurrXmlElement[Depth].Add(NewXmlElement) then
            Error(NotPossibleToInsertErr, NodeText);
    end;

    local procedure CreateRootElement(Name: Text; NodeText: Text)
    begin
        CurrXmlElement[1] := XmlElement.Create(Name, NamespaceUri, NodeText);
    end;

    local procedure ClearUTF8BOMSymbols(var RawXmlText: Text)
    begin
        if StrPos(RawXmlText, UTF8BOMSymbols) = 1 then
            RawXmlText := DelStr(RawXmlText, 1, StrLen(UTF8BOMSymbols));
    end;
}
