#pragma warning disable AA0247
codeunit 139514 "Xml Data Handling SAF-T Test" implements XmlDataHandlingSAFT, ExportOptionsSAFT
#pragma warning restore AA0247
{
    SingleInstance = true;

    var
        AuditFileVersion: Text;
        AssortedJournalType: Text;
        AllExportOptionsEnabled: Boolean;
        NamespacePrefixTxt: label 'n1', Locked = true;
        NamespaceUriTxt: label 'urn:StandardAuditFile-Taxation-Financial:TEST', Locked = true;

    procedure GetAuditFileNamespace(var NamespacePrefix: Text; var NamespaceUri: Text)
    begin
        NamespacePrefix := NamespacePrefixTxt;
        NamespaceUri := NamespaceUriTxt;
    end;

    procedure GetExportOptions(AuditFileExportHeader: Record "Audit File Export Header"; var ExportOptions: Codeunit "Xml Helper SAF-T Public")
    begin
        if AuditFileVersion <> '' then
            ExportOptions.SetAuditFileVersion(AuditFileVersion);
        if AssortedJournalType <> '' then
            ExportOptions.SetJournalType('A', AssortedJournalType);
        if not AllExportOptionsEnabled then
            exit;

        ExportOptions.SetExportSelectionDates(true);
        ExportOptions.SetExportMandatorySectionsInEachFile(true);
        ExportOptions.SetExportCurrencyInfoForLCYAmounts(true);
        ExportOptions.SetExportAnalysisAmount(true);
        ExportOptions.SetExportSystemID(true);
        ExportOptions.SetExportInvoiceLineAccountID(true);
        ExportOptions.SetExportTaxInfoTotalsWithoutVATEntries(true);
        ExportOptions.SetSkipShippingPointWithoutAddress(true);
        ExportOptions.SetExportDeductibles(true);
        ExportOptions.SetExportMajorMinorSoftwareVersion(true);
        ExportOptions.SetEnforceSchemaCompliance(true);
    end;

    procedure EnableAllExportOptions(NewAuditFileVersion: Text; NewAssortedJournalType: Text)
    begin
        AuditFileVersion := NewAuditFileVersion;
        AssortedJournalType := NewAssortedJournalType;
        AllExportOptionsEnabled := true;
    end;

    procedure ResetExportOptions()
    begin
        Clear(AuditFileVersion);
        Clear(AssortedJournalType);
        AllExportOptionsEnabled := false;
    end;

    procedure GetHeaderModificationAllowed(var AddPrevSiblingsAllowed: Boolean; var AddNextSiblingsAllowed: Boolean; var AddChildNodesAllowed: Boolean; var SetNameValueAllowed: Boolean; var RemoveNodeAllowed: Boolean)
    begin
        AddPrevSiblingsAllowed := false;
        AddNextSiblingsAllowed := false;
        AddChildNodesAllowed := false;
        SetNameValueAllowed := false;
        RemoveNodeAllowed := false;
    end;

    procedure GetNodeModificationAllowed(AuditFileExportDataType: Enum "Audit File Export Data Type"; var AddPrevSiblingsAllowed: Boolean; var AddNextSiblingsAllowed: Boolean; var AddChildNodesAllowed: Boolean; var SetNameValueAllowed: Boolean; var RemoveNodeAllowed: Boolean)
    begin
        AddPrevSiblingsAllowed := false;
        AddNextSiblingsAllowed := false;
        AddChildNodesAllowed := false;
        SetNameValueAllowed := false;
        RemoveNodeAllowed := false;
    end;

    procedure GetPrevSiblingsToAdd(RecRef: RecordRef; XPath: Text; NamespaceUri: Text; var Params: Dictionary of [Text, Text]) SiblingXmlNodes: XmlNodeList
    begin
    end;

    procedure GetNextSiblingsToAdd(RecRef: RecordRef; XPath: Text; NamespaceUri: Text; var Params: Dictionary of [Text, Text]) SiblingXmlNodes: XmlNodeList
    begin
    end;

    procedure GetChildNodesToAdd(RecRef: RecordRef; XPath: Text; NamespaceUri: Text; var Params: Dictionary of [Text, Text]) ChildXmlNodes: XmlNodeList
    begin
    end;

#pragma warning disable AA0150
    procedure SetCurrXmlElementNameValue(var Name: Text; var Content: Text; var EmptyContentAllowed: Boolean; RecRef: RecordRef; XPath: Text; var Params: Dictionary of [Text, Text])
#pragma warning restore AA0150
    begin
    end;

    procedure RemoveCurrentXmlElement(RecRef: RecordRef; XPath: Text; var Params: Dictionary of [Text, Text]) RemoveElement: Boolean
    begin
    end;
}
