// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Finance.AuditFileExport;

using Microsoft.Bank.BankAccount;
using Microsoft.Finance.GeneralLedger.Account;
using Microsoft.Foundation.Address;
using Microsoft.Foundation.Company;
using Microsoft.Foundation.Enums;
using Microsoft.Purchases.Vendor;
using Microsoft.Sales.Customer;

codeunit 13689 "Xml Data Handling SAF-T DK" implements XmlDataHandlingSAFT, ExportOptionsSAFT
{
    Access = Internal;

    var
        XmlHelper: Codeunit "Xml Helper SAF-T Public";
        SAFTDataMgt: Codeunit "SAF-T Data Mgt.";
        NamespacePrefixTxt: label 'n1', Locked = true;
        NamespaceUriTxt: label 'urn:StandardAuditFile-Taxation-Financial:DK', Locked = true;
        GLAccIDTagNameTxt: label 'AccountID', Locked = true;
        TaxAuthValueTxt: label 'Skattestyrelsen', Locked = true;
        TaxAccBasisTxt: label 'Regnskab', Locked = true;
        GLAccTypeAssetTxt: label 'Asset', Locked = true;
        GLAccTypeLiabilityTxt: label 'Liability', Locked = true;
        GLAccTypeSaleTxt: label 'Sale', Locked = true;
        GLAccTypeExpenseTxt: label 'Expense', Locked = true;
        GLAccTypeOtherTxt: label 'Other', Locked = true;
        TaxTableEntryDescrTxt: label 'Moms', Locked = true;
        ProductTxt: label 'Vare', Locked = true;
        ServiceTxt: label 'Service', Locked = true;
        AuditFileVersion21Txt: label '2.1', Locked = true;
        AuditFileVersion10Txt: label '1.0', Locked = true;
        AuditFileVersionParamTxt: label 'AuditFileVersion', Locked = true;
        AuditFileExportHeaderIDParamTxt: label 'AuditFileExportHeaderID', Locked = true;
        AssortedSourceCodeSAFTTxt: label 'A', Locked = true;
        AssortedJournalTypeTxt: label 'AJ', Locked = true;
        CVRTagNameTxt: label 'CVR', Locked = true;
        SENRTagNameTxt: label 'SENR', Locked = true;
        SENRTagName21Txt: label 'SE-nr', Locked = true;
        TaxTableEntryDescr21Txt: label 'VAT', Locked = true;
        Goods21Txt: label 'Goods', Locked = true;
        Services21Txt: label 'Services', Locked = true;
        Debit21Txt: label 'Debit', Locked = true;
        Credit21Txt: label 'Credit', Locked = true;
        DebitIndicatorTxt: label 'D', Locked = true;
        CreditIndicatorTxt: label 'C', Locked = true;
        NameOfStandardAccountTxt: label 'Standardkontoplanen', Locked = true;
        StandardAccountVersion2023Txt: label '20230131', Locked = true;
        StandardAccountVersion2026Txt: label '20260101', Locked = true;
        DenmarkISOCodeTxt: label 'DK', Locked = true;
        RecordRefNotCustomerOrVendorErr: label 'RecordRef must refer to the Customer or Vendor record.';

    procedure GetAuditFileNamespace(var NamespacePrefix: Text; var NamespaceUri: Text)
    begin
        NamespacePrefix := NamespacePrefixTxt;
        NamespaceUri := NamespaceUriTxt;
    end;

    procedure GetExportOptions(AuditFileExportHeader: Record "Audit File Export Header"; var ExportOptions: Codeunit "Xml Helper SAF-T Public")
    begin
        // The full application version is longer than the software version allowed by the schema of both versions
        ExportOptions.SetExportMajorMinorSoftwareVersion(true);
        if not IsSAFTVersion21() then
            exit;

        ExportOptions.SetAuditFileVersion(AuditFileVersion21Txt);
        ExportOptions.SetExportSelectionDates(true);
        ExportOptions.SetExportMandatorySectionsInEachFile(true);
        ExportOptions.SetExportCurrencyInfoForLCYAmounts(true);
        ExportOptions.SetExportAnalysisAmount(true);
        ExportOptions.SetExportSystemID(true);
        ExportOptions.SetExportInvoiceLineAccountID(true);
        ExportOptions.SetExportTaxInfoTotalsWithoutVATEntries(true);
        ExportOptions.SetSkipShippingPointWithoutAddress(true);
        ExportOptions.SetExportDeductibles(true);
        ExportOptions.SetEnforceSchemaCompliance(true);
        ExportOptions.SetJournalType(AssortedSourceCodeSAFTTxt, AssortedJournalTypeTxt);
    end;

    /// <summary>
    /// Returns true if the user selected SAF-T 2.1 in the Audit File Export Setup.
    /// </summary>
    internal procedure IsSAFTVersion21(): Boolean
    var
        AuditFileExportSetup: Record "Audit File Export Setup";
    begin
        AuditFileExportSetup.SetLoadFields("SAF-T Modification");
        if not AuditFileExportSetup.Get() then
            exit(false);
        exit(AuditFileExportSetup."SAF-T Modification" = Enum::"SAF-T Modification"::"DK 2.1");
    end;

    /// <summary>
    /// Returns the audit file version of the SAF-T version that the user selected in the Audit File Export Setup.
    /// </summary>
    internal procedure GetSelectedAuditFileVersion(): Text
    begin
        if IsSAFTVersion21() then
            exit(AuditFileVersion21Txt);
        exit(AuditFileVersion10Txt);
    end;

    procedure GetHeaderModificationAllowed(var AddPrevSiblingsAllowed: Boolean; var AddNextSiblingsAllowed: Boolean; var AddChildNodesAllowed: Boolean; var SetNameValueAllowed: Boolean; var RemoveNodeAllowed: Boolean)
    begin
        AddPrevSiblingsAllowed := false;
        AddNextSiblingsAllowed := true;
        AddChildNodesAllowed := false;
        SetNameValueAllowed := true;
        RemoveNodeAllowed := false;
    end;

    procedure GetNodeModificationAllowed(AuditFileExportDataType: Enum "Audit File Export Data Type"; var AddPrevSiblingsAllowed: Boolean; var AddNextSiblingsAllowed: Boolean; var AddChildNodesAllowed: Boolean; var SetNameValueAllowed: Boolean; var RemoveNodeAllowed: Boolean)
    begin
        AddPrevSiblingsAllowed := false;
        AddNextSiblingsAllowed := false;
        AddChildNodesAllowed := false;
        SetNameValueAllowed := false;
        RemoveNodeAllowed := false;

        case AuditFileExportDataType of
            Enum::"Audit File Export Data Type"::GeneralLedgerAccounts:
                begin
                    AddChildNodesAllowed := true;
                    SetNameValueAllowed := true;
                end;
            Enum::"Audit File Export Data Type"::Customers:
                begin
                    AddPrevSiblingsAllowed := true;
                    AddNextSiblingsAllowed := true;
                    SetNameValueAllowed := true;
                    RemoveNodeAllowed := true;
                end;
            Enum::"Audit File Export Data Type"::Suppliers:
                begin
                    AddPrevSiblingsAllowed := true;
                    AddNextSiblingsAllowed := true;
                    SetNameValueAllowed := true;
                    RemoveNodeAllowed := true;
                end;
            Enum::"Audit File Export Data Type"::TaxTable:
                begin
                    AddNextSiblingsAllowed := true;
                    SetNameValueAllowed := true;
                end;
            Enum::"Audit File Export Data Type"::Products:
                SetNameValueAllowed := true;
            Enum::"Audit File Export Data Type"::Assets:
                AddNextSiblingsAllowed := true;
            Enum::"Audit File Export Data Type"::GeneralLedgerEntries:
                AddNextSiblingsAllowed := true;
            Enum::"Audit File Export Data Type"::SalesInvoices:
                begin
                    AddNextSiblingsAllowed := true;
                    SetNameValueAllowed := true;
                end;
            Enum::"Audit File Export Data Type"::PurchaseInvoices:
                begin
                    AddNextSiblingsAllowed := true;
                    SetNameValueAllowed := true;
                end;
            Enum::"Audit File Export Data Type"::Payments:
                begin
                    AddNextSiblingsAllowed := true;
                    SetNameValueAllowed := true;
                end;
            Enum::"Audit File Export Data Type"::MovementOfGoods:
                AddNextSiblingsAllowed := true;
            Enum::"Audit File Export Data Type"::AssetTransactions:
                AddNextSiblingsAllowed := true;
        end;
    end;

    procedure GetPrevSiblingsToAdd(RecRef: RecordRef; XPath: Text; NamespaceUri: Text; var Params: Dictionary of [Text, Text]) SiblingXmlNodes: XmlNodeList
    begin
        if not IsAuditFileVersion21(Params) then
            exit;

        // In SAF-T 2.1 the customer and supplier IDs are the first elements of the Customer and Supplier nodes
        case XPath of
            '/AuditFile/MasterFiles/Customers/Customer/RegistrationNumber':
                begin
                    XmlHelper.InitNamespace(NamespaceUri);
                    SiblingXmlNodes := CreatePartnerIDNode('CustomerID', RecRef);
                end;
            '/AuditFile/MasterFiles/Suppliers/Supplier/RegistrationNumber':
                begin
                    XmlHelper.InitNamespace(NamespaceUri);
                    SiblingXmlNodes := CreatePartnerIDNode('SupplierID', RecRef);
                end;
        end;
    end;

    procedure GetNextSiblingsToAdd(RecRef: RecordRef; XPath: Text; NamespaceUri: Text; var Params: Dictionary of [Text, Text]) SiblingXmlNodes: XmlNodeList
    begin
        if XPath.EndsWith('Address/StreetName') then begin
            if IsAuditFileVersion21(Params) then
                exit;
            XmlHelper.InitNamespace(NamespaceUri);
            SiblingXmlNodes := CreateAddressNumberNode();
            exit;
        end;

        if XPath.EndsWith('/TaxInformation/TaxCode') or XPath.EndsWith('/TaxInformationTotals/TaxCode') then begin
            XmlHelper.InitNamespace(NamespaceUri);
            SiblingXmlNodes := CreateStandardTaxAndCountryCodeNodes(Params);
            exit;
        end;

        case XPath of
            '/AuditFile/MasterFiles/TaxTable/TaxTableEntry/TaxCodeDetails/TaxCode':
                begin
                    if not IsAuditFileVersion21(Params) then
                        exit;
                    XmlHelper.InitNamespace(NamespaceUri);
                    SiblingXmlNodes := CreateStandardTaxCodeNode(Params);
                    exit;
                end;
            '/AuditFile/MasterFiles/Customers/Customer/RegistrationNumber',
            '/AuditFile/MasterFiles/Suppliers/Supplier/RegistrationNumber':
                begin
                    XmlHelper.InitNamespace(NamespaceUri);
                    SiblingXmlNodes := CreateEntityTypeSENRNode(RecRef, IsAuditFileVersion21(Params));
                    exit;
                end;
            '/AuditFile/MasterFiles/Customers/Customer/Contact',
            '/AuditFile/MasterFiles/Suppliers/Supplier/Contact':
                begin
                    XmlHelper.InitNamespace(NamespaceUri);
                    SiblingXmlNodes := CreateTaxRegistrationNode(RecRef);
                    exit;
                end;
        end;

        if XPath.EndsWith('/BankAccount/IBANNumber') or XPath.EndsWith('/BankAccount/SortCode') then begin
            XmlHelper.InitNamespace(NamespaceUri);
            SiblingXmlNodes := CreateBicCurrencyCodeAccountIdNode(RecRef);
            exit;
        end;
    end;

    procedure GetChildNodesToAdd(RecRef: RecordRef; XPath: Text; NamespaceUri: Text; var Params: Dictionary of [Text, Text]) ChildXmlNodes: XmlNodeList
    begin
        if not IsAuditFileVersion21(Params) then
            exit;

        if XPath = '/AuditFile/MasterFiles/GeneralLedgerAccounts' then begin
            XmlHelper.InitNamespace(NamespaceUri);
            ChildXmlNodes := CreateStandardAccountNodes(Params);
        end;
    end;

#pragma warning disable AA0150
    procedure SetCurrXmlElementNameValue(var Name: Text; var Content: Text; var EmptyContentAllowed: Boolean; RecRef: RecordRef; XPath: Text; var Params: Dictionary of [Text, Text])
#pragma warning restore AA0150
    begin
        case XPath of
            '/AuditFile/Header/Company/RegistrationNumber':
                begin
                    if IsAuditFileVersion21(Params) then
                        SetCompanyCVRNameValue(Name, Content, RecRef)
                    else
                        SetCompanyRegistrationNumberValue(Content, RecRef);
                    exit;
                end;
            '/AuditFile/MasterFiles/Customers/Customer/RegistrationNumber',
            '/AuditFile/MasterFiles/Suppliers/Supplier/RegistrationNumber':
                begin
                    Content := GetCustVendorRegistrationNumber(RecRef);
                    if IsAuditFileVersion21(Params) then begin
                        if IsDanishCountry(GetCustVendorCountryCode(RecRef)) and (GetCVRNumber(Content) <> '') then begin
                            Name := CVRTagNameTxt;
                            Content := GetCVRNumber(Content);
                        end;
                    end else
                        // The registration number can only be an 8-digit CVR number in SAF-T 1.0, other numbers are not exported
                        Content := GetCVRNumber(Content);
                    exit;
                end;
            '/AuditFile/MasterFiles/GeneralLedgerAccounts/Account/AccountType':
                begin
                    Content := GetGLAccountType(RecRef);    // Asset, Liability, Sale, Expense, Other
                    exit;
                end;
            '/AuditFile/MasterFiles/TaxTable/TaxTableEntry/Description':
                begin
                    if IsAuditFileVersion21(Params) then
                        Content := TaxTableEntryDescr21Txt  // VAT
                    else
                        Content := TaxTableEntryDescrTxt;   // Moms
                    exit;
                end;
            '/AuditFile/Header/TaxAccountingBasis':
                begin
                    Content := TaxAccBasisTxt;              // Regnskab
                    exit;
                end;
            '/AuditFile/SourceDocuments/Payments/Payment/Line/DebitCreditIndicator':
                begin
                    if IsAuditFileVersion21(Params) then
                        Content := GetPaymentDebitCreditIndicator(Content);  // Debit, Credit
                    exit;
                end;
        end;

        if XPath.EndsWith('/GoodsServicesID') then
            Content := GetGoodsServicesID(Params);          // Vare, Service or Goods, Services

        if XPath.EndsWith('/TaxRegistration/TaxAuthority') then
            Content := TaxAuthValueTxt;                     // Skattestyrelsen
    end;

    procedure RemoveCurrentXmlElement(RecRef: RecordRef; XPath: Text; var Params: Dictionary of [Text, Text]) RemoveElement: Boolean
    begin
        if not IsAuditFileVersion21(Params) then
            exit(false);

        // The customer and supplier IDs are added as the first elements, see GetPrevSiblingsToAdd
        case XPath of
            '/AuditFile/MasterFiles/Customers/Customer/CustomerID',
            '/AuditFile/MasterFiles/Suppliers/Supplier/SupplierID':
                exit(true);
        end;
        exit(false);
    end;

    local procedure IsAuditFileVersion21(var Params: Dictionary of [Text, Text]): Boolean
    begin
        if not Params.ContainsKey(AuditFileVersionParamTxt) then
            exit(false);
        exit(Params.Get(AuditFileVersionParamTxt) = AuditFileVersion21Txt);
    end;

    local procedure CreatePartnerIDNode(NodeName: Text; RecRef: RecordRef) PartnerIDNodes: XmlNodeList
    var
        Customer: Record Customer;
        Vendor: Record Vendor;
        PartnerNo: Code[20];
    begin
        case RecRef.Number of
            Database::Customer:
                begin
                    RecRef.SetTable(Customer);
                    PartnerNo := Customer."No.";
                end;
            Database::Vendor:
                begin
                    RecRef.SetTable(Vendor);
                    PartnerNo := Vendor."No.";
                end;
            else
                Error(RecordRefNotCustomerOrVendorErr);
        end;

        XmlHelper.Initialize();
        XmlHelper.AppendXmlNode(NodeName, PartnerNo);
        PartnerIDNodes := XmlHelper.GetXmlNodes();
    end;

    local procedure CreateStandardTaxCodeNode(var Params: Dictionary of [Text, Text]) StandardTaxCodeNodes: XmlNodeList
    var
        StandardTaxCode: Text;
    begin
        if Params.ContainsKey('StandardTaxCode') then
            StandardTaxCode := Params.Get('StandardTaxCode');

        XmlHelper.Initialize();
        XmlHelper.AppendXmlNode('StandardTaxCode', StandardTaxCode);
        StandardTaxCodeNodes := XmlHelper.GetXmlNodes();
    end;

    local procedure CreateStandardAccountNodes(var Params: Dictionary of [Text, Text]) StandardAccountNodes: XmlNodeList
    var
        AuditFileExportHeader: Record "Audit File Export Header";
        GLAccountMappingHeader: Record "G/L Account Mapping Header";
        AuditFileExportHeaderID: Integer;
        VersionOfStandardAccount: Text;
    begin
        if not Params.ContainsKey(AuditFileExportHeaderIDParamTxt) then
            exit;
        Evaluate(AuditFileExportHeaderID, Params.Get(AuditFileExportHeaderIDParamTxt));
        AuditFileExportHeader.SetLoadFields("G/L Account Mapping Code");
        if not AuditFileExportHeader.Get(AuditFileExportHeaderID) then
            exit;
        GLAccountMappingHeader.SetLoadFields("Standard Account Type");
        if not GLAccountMappingHeader.Get(AuditFileExportHeader."G/L Account Mapping Code") then
            exit;
        VersionOfStandardAccount := GetVersionOfStandardAccount(GLAccountMappingHeader."Standard Account Type");

        XmlHelper.Initialize();
        XmlHelper.AppendXmlNode('NameOfStandardAccount', NameOfStandardAccountTxt);
        XmlHelper.AppendXmlNode('VersionOfStandardAccount', VersionOfStandardAccount);
        StandardAccountNodes := XmlHelper.GetXmlNodes();
    end;

    /// <summary>
    /// Returns the version of the Danish standard chart of accounts which corresponds to the standard account type.
    /// Returns an empty text if the standard account type is not a Danish standard chart of accounts.
    /// </summary>
    internal procedure GetVersionOfStandardAccount(StandardAccountType: Enum "Standard Account Type"): Text
    begin
        case StandardAccountType of
            Enum::"Standard Account Type"::"Four Digit Standard Account":
                exit(StandardAccountVersion2023Txt);
            Enum::"Standard Account Type"::"Standard Account 2025":
                exit(StandardAccountVersion2026Txt);
        end;
        exit('');
    end;

    local procedure SetCompanyCVRNameValue(var Name: Text; var Content: Text; RecRef: RecordRef)
    var
        CompanyInformation: Record "Company Information";
        CVRNumber: Text;
    begin
        if RecRef.Number <> Database::"Company Information" then
            exit;
        RecRef.SetTable(CompanyInformation);
        CVRNumber := GetCVRNumber(CompanyInformation."Registration No.");
        if CVRNumber = '' then
            exit;
        Name := CVRTagNameTxt;
        Content := CVRNumber;
    end;

    local procedure SetCompanyRegistrationNumberValue(var Content: Text; RecRef: RecordRef)
    var
        CompanyInformation: Record "Company Information";
    begin
        // The registration number of the company must be the 8-digit CVR number
        if GetCVRNumber(Content) <> '' then begin
            Content := GetCVRNumber(Content);
            exit;
        end;
        if RecRef.Number <> Database::"Company Information" then
            exit;
        RecRef.SetTable(CompanyInformation);
        if GetCVRNumber(CompanyInformation."Registration No.") <> '' then
            Content := GetCVRNumber(CompanyInformation."Registration No.");
    end;

    /// <summary>
    /// Returns the Danish CVR number, which is an 8-digit number that does not start with zero, or an empty text if the registration number is not a valid CVR number.
    /// The DK prefix and spaces are removed from the registration number.
    /// </summary>
    internal procedure GetCVRNumber(RegistrationNo: Text): Text
    var
        CVRNumber: Text;
        i: Integer;
    begin
        CVRNumber := DelChr(RegistrationNo, '=', ' ');
        if UpperCase(CopyStr(CVRNumber, 1, 2)) = DenmarkISOCodeTxt then
            CVRNumber := CopyStr(CVRNumber, 3);
        if StrLen(CVRNumber) <> 8 then
            exit('');
        if CVRNumber[1] = '0' then
            exit('');
        for i := 1 to StrLen(CVRNumber) do
            if not (CVRNumber[i] in ['0' .. '9']) then
                exit('');
        exit(CVRNumber);
    end;

    local procedure IsDanishCountry(CountryRegionCode: Code[10]): Boolean
    var
        CountryRegion: Record "Country/Region";
    begin
        if CountryRegionCode = '' then
            exit(true);
        CountryRegion.SetLoadFields("ISO Code");
        if not CountryRegion.Get(CountryRegionCode) then
            exit(false);
        exit(CountryRegion."ISO Code" = DenmarkISOCodeTxt);
    end;

    local procedure GetCustVendorCountryCode(RecRef: RecordRef): Code[10]
    var
        Customer: Record Customer;
        Vendor: Record Vendor;
    begin
        case RecRef.Number of
            Database::Customer:
                begin
                    RecRef.SetTable(Customer);
                    exit(Customer."Country/Region Code");
                end;
            Database::Vendor:
                begin
                    RecRef.SetTable(Vendor);
                    exit(Vendor."Country/Region Code");
                end;
        end;
    end;

    local procedure GetPaymentDebitCreditIndicator(DebitCreditIndicator: Text): Text
    begin
        case DebitCreditIndicator of
            DebitIndicatorTxt:
                exit(Debit21Txt);
            CreditIndicatorTxt:
                exit(Credit21Txt);
        end;
        exit(DebitCreditIndicator);
    end;

    local procedure CreateEntityTypeSENRNode(RecRef: RecordRef; IsVersion21: Boolean) EntityTypeSENRNodes: XmlNodeList
    var
        Customer: Record Customer;
        Vendor: Record Vendor;
        PartnerType: Enum "Partner Type";
        CountryRegionCode: Code[10];
        SENR: Text;
        EntityType: Text;
    begin
        case RecRef.Number of
            Database::Customer:
                begin
                    RecRef.SetTable(Customer);
                    PartnerType := Customer."Partner Type";
                    SENR := Customer."Registration Number";
                    CountryRegionCode := Customer."Country/Region Code";
                end;
            Database::Vendor:
                begin
                    RecRef.SetTable(Vendor);
                    PartnerType := Vendor."Partner Type";
                    SENR := Vendor."Registration Number";
                    CountryRegionCode := Vendor."Country/Region Code";
                end;
            else
                Error(RecordRefNotCustomerOrVendorErr);
        end;

        case PartnerType of
            Enum::"Partner Type"::Company:
                EntityType := 'Company';
            Enum::"Partner Type"::Person:
                EntityType := 'Private';
            Enum::"Partner Type"::Government:
                EntityType := 'Government';
            else
                EntityType := 'Other';
        end;

        XmlHelper.Initialize();
        XmlHelper.AppendXmlNode('EntityType', EntityType);
        if IsVersion21 then begin
            // SE-nr must be a Danish CVR number in SAF-T 2.1
            if IsDanishCountry(CountryRegionCode) then
                XmlHelper.AppendXmlNode(SENRTagName21Txt, GetCVRNumber(SENR));
        end else
            // SENR can only be an 8-digit CVR number in SAF-T 1.0, other numbers are not exported
            XmlHelper.AppendXmlNode(SENRTagNameTxt, GetCVRNumber(SENR));

        EntityTypeSENRNodes := XmlHelper.GetXmlNodes();
    end;

    local procedure CreateAddressNumberNode() AddressNumberNodes: XmlNodeList
    begin
        XmlHelper.Initialize();
        XmlHelper.AppendXMLNodeEmptyContentAllowed('Number', '');

        AddressNumberNodes := XmlHelper.GetXmlNodes();
    end;

    local procedure CreateTaxRegistrationNode(RecRef: RecordRef) TaxRegistrationNodes: XmlNodeList
    var
        Customer: Record Customer;
        Vendor: Record Vendor;
        VATRegistrationNo: Text;
    begin
        case RecRef.Number of
            Database::Customer:
                begin
                    RecRef.SetTable(Customer);
                    VATRegistrationNo := Customer."VAT Registration No.";
                end;
            Database::Vendor:
                begin
                    RecRef.SetTable(Vendor);
                    VATRegistrationNo := Vendor."VAT Registration No.";
                end;
            else
                Error(RecordRefNotCustomerOrVendorErr);
        end;

        if VATRegistrationNo = '' then
            exit;

        XmlHelper.Initialize();
        XmlHelper.AddNewXmlNode('TaxRegistration', '');
        XmlHelper.AppendXmlNode('TaxRegistrationNumber', VATRegistrationNo);
        XmlHelper.AppendXmlNode('TaxAuthority', TaxAuthValueTxt);
        XmlHelper.FinalizeXmlNode();

        TaxRegistrationNodes := XmlHelper.GetXmlNodes();
    end;

    local procedure CreateStandardTaxAndCountryCodeNodes(var Params: Dictionary of [Text, Text]) TaxInformationNodes: XmlNodeList
    var
        CompanyInformation: Record "Company Information";
        StandardTaxCode: Text;
    begin
        // Standard Tax Code is added for DK in Tax Informaton node
        if not Params.ContainsKey('StandardTaxCode') then
            Error('StandardTaxCode must be specified in Params.');
        StandardTaxCode := Params.Get('StandardTaxCode');

        CompanyInformation.SetLoadFields("Country/Region Code");
        CompanyInformation.Get();

        XmlHelper.Initialize();
        XmlHelper.AppendXmlNode('StandardTaxCode', StandardTaxCode);
        XmlHelper.AppendXmlNode('Country', SAFTDataMgt.GetISOCountryCode(CompanyInformation."Country/Region Code"));

        TaxInformationNodes := XmlHelper.GetXmlNodes();
    end;

    local procedure CreateBicCurrencyCodeAccountIdNode(RecRef: RecordRef) BankAccountNodes: XmlNodeList
    var
        CompanyInformation: Record "Company Information";
        CustomerBankAccount: Record "Customer Bank Account";
        VendorBankAccount: Record "Vendor Bank Account";
        BankAccount: Record "Bank Account";
        SWIFT: Text;
        CurrencyCode: Code[10];
        AccountNo: Code[20];
    begin
        case RecRef.Number of
            Database::"Company Information":
                begin
                    RecRef.SetTable(CompanyInformation);
                    SWIFT := CompanyInformation."SWIFT Code";
                end;
            Database::"Bank Account":
                begin
                    RecRef.SetTable(BankAccount);
                    SWIFT := BankAccount."SWIFT Code";
                    CurrencyCode := BankAccount."Currency Code";
                    AccountNo := GetGLAccFromBankAccPostingGroup(BankAccount."Bank Acc. Posting Group");
                end;
            Database::"Customer Bank Account":
                begin
                    RecRef.SetTable(CustomerBankAccount);
                    SWIFT := CustomerBankAccount."SWIFT Code";
                    CurrencyCode := CustomerBankAccount."Currency Code";
                end;
            Database::"Vendor Bank Account":
                begin
                    RecRef.SetTable(VendorBankAccount);
                    SWIFT := VendorBankAccount."SWIFT Code";
                    CurrencyCode := VendorBankAccount."Currency Code";
                end;
            else
                Error('RecordRef must refer to the Company Information, Bank Account, Customer Bank Account or Vendor Bank Account record.');
        end;

        XmlHelper.Initialize();
        XmlHelper.AppendXmlNode('BIC', SWIFT);
        XmlHelper.AppendXmlNode('CurrencyCode', SAFTDataMgt.GetISOCurrencyCode(CurrencyCode));
        XmlHelper.AppendXmlNode(GLAccIDTagNameTxt, AccountNo);

        BankAccountNodes := XmlHelper.GetXmlNodes();
    end;

    local procedure GetGLAccFromBankAccPostingGroup(BankAccPostGroupCode: Code[20]): Code[20]
    var
        BankAccPostingGroup: Record "Bank Account Posting Group";
    begin
        if BankAccPostGroupCode = '' then
            exit('');
        if not BankAccPostingGroup.Get(BankAccPostGroupCode) then
            exit('');
        exit(BankAccPostingGroup."G/L Account No.");
    end;

    local procedure GetGLAccountType(RecRef: RecordRef) GLAccountType: Text
    var
        GLAccount: Record "G/L Account";
    begin
        if RecRef.Number <> Database::"G/L Account" then
            Error('RecordRef must refer to the G/L Account record.');
        RecRef.SetTable(GLAccount);

        case GLAccount."Account Category" of
            "G/L Account Category"::Assets:
                GLAccountType := GLAccTypeAssetTxt;       // Asset
            "G/L Account Category"::Liabilities:
                GLAccountType := GLAccTypeLiabilityTxt;   // Liability
            "G/L Account Category"::Income:
                GLAccountType := GLAccTypeSaleTxt;        // Sale
            "G/L Account Category"::Expense:
                GLAccountType := GLAccTypeExpenseTxt;     // Expense
            else
                GLAccountType := GLAccTypeOtherTxt;       // Other
        end;
        exit(SAFTDataMgt.GetSAFTShortText(GLAccountType));
    end;

    local procedure GetCustVendorRegistrationNumber(RecRef: RecordRef) RegistrationNumber: Text
    var
        Customer: Record Customer;
        Vendor: Record Vendor;
    begin
        case RecRef.Number of
            Database::Customer:
                begin
                    RecRef.SetTable(Customer);
                    RegistrationNumber := Customer."Registration Number";
                end;
            Database::Vendor:
                begin
                    RecRef.SetTable(Vendor);
                    RegistrationNumber := Vendor."Registration Number";
                end;
            else
                Error(RecordRefNotCustomerOrVendorErr);
        end;

        RegistrationNumber := SAFTDataMgt.GetSAFTMiddle1Text(RegistrationNumber);
    end;

    local procedure GetGoodsServicesID(var Params: Dictionary of [Text, Text]) GoodsServicesID: Text
    var
        IsService: Boolean;
    begin
        if not Params.ContainsKey('IsService') then
            Error('IsService must be specified in Params.');
        Evaluate(IsService, Params.Get('IsService'));

        if IsAuditFileVersion21(Params) then
            if IsService then
                exit(Services21Txt)
            else
                exit(Goods21Txt);

        if IsService then
            GoodsServicesID := ServiceTxt     // Service
        else
            GoodsServicesID := ProductTxt;    // Vare

        GoodsServicesID := SAFTDataMgt.GetSAFTCodeText(GoodsServicesID);
    end;
}
