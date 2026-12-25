// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.eServices.EDocument.Formats;

using Microsoft.CRM.Team;
using Microsoft.eServices.EDocument;
using Microsoft.Finance.VAT.Setup;
using Microsoft.Foundation.Attachment;
using Microsoft.Foundation.Company;
using Microsoft.Sales.Customer;
using Microsoft.Sales.Document;
using Microsoft.Sales.History;
using Microsoft.Service.Document;
using Microsoft.Service.History;
using System.Reflection;

// Translation keyword reference (Leitweg-ID specification terminology):
//   E-Invoice Routing No. = Leitweg-ID
//   coarse routing         = Grobadressierung
//   fine routing           = Feinadressierung
//   check digit            = Prüfziffer
//   state code             = Bundesland-Code
//   federal code           = Bund-Code

codeunit 11038 "E-Document DE Helper"
{
    Access = Public;

    /// <summary>
    /// Checks whether the given routing number (Leitweg-ID) is structurally valid.
    /// </summary>
    /// <param name="RoutingNo">The routing number to validate.</param>
    /// <returns>True if the routing number passes all structural validation rules; otherwise, false.</returns>
    procedure IsValidRoutingNo(RoutingNo: Text[50]): Boolean
    begin
        exit(TryValidateRoutingNo(RoutingNo));
    end;

    /// <summary>
    /// Determines whether the source document has a routing number (Leitweg-ID) available.
    /// First checks the document's Buyer Reference field for a valid routing number,
    /// then falls back to the bill-to customer's E-Invoice Routing No.
    /// </summary>
    /// <param name="SourceDocumentHeader">A RecordRef pointing to a supported document header (Sales Header, Sales Invoice Header, Sales Cr.Memo Header, Service Header, Service Invoice Header, or Service Cr.Memo Header).</param>
    /// <returns>True if a routing number is found on the document or on the bill-to customer; otherwise, false.</returns>
    procedure HasRoutingNo(SourceDocumentHeader: RecordRef): Boolean
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        Customer: Record Customer;
        BuyerReferenceFieldRef: FieldRef;
        CustomerNoFieldRef: FieldRef;
        BuyerReferenceValue: Text;
    begin
        if not IsSupportedDocumentType(SourceDocumentHeader) then
            exit(false);

        BuyerReferenceFieldRef := SourceDocumentHeader.Field(SalesInvoiceHeader.FieldNo("Buyer Reference"));
        BuyerReferenceValue := BuyerReferenceFieldRef.Value();
        if (BuyerReferenceValue <> '') and (StrLen(BuyerReferenceValue) <= 50) then
            if IsValidRoutingNo(CopyStr(BuyerReferenceValue, 1, 50)) then
                exit(true);

        CustomerNoFieldRef := SourceDocumentHeader.Field(SalesInvoiceHeader.FieldNo("Bill-to Customer No."));
        Customer.SetLoadFields("E-Invoice Routing No.");
        if Customer.Get(Format(CustomerNoFieldRef.Value)) then
            if Customer."E-Invoice Routing No." <> '' then
                exit(true);

        exit(false);
    end;

    /// <summary>
    /// Validates the structure of a routing number (Leitweg-ID) and raises an error if it is invalid.
    /// Validates the overall length, segment count, coarse routing (Grobadressierung), optional fine routing (Feinadressierung), and check digit (Prüfziffer) using Mod 97-10.
    /// </summary>
    /// <param name="RoutingNo">The routing number to validate. An empty value is accepted without error.</param>
    procedure ValidateRoutingNo(RoutingNo: Text[50])
    var
        Parts: List of [Text];
        CoarseRouting: Text;
        FineRouting: Text;
        CheckDigitText: Text;
    begin
        if RoutingNo = '' then
            exit;

        if (StrLen(RoutingNo) < 5) or (StrLen(RoutingNo) > 46) then
            Error(OverallLengthErr, StrLen(RoutingNo));

        Parts := RoutingNo.Split('-');
        if not (Parts.Count() in [2, 3]) then
            Error(SegmentCountErr);

        CoarseRouting := Parts.Get(1);
        if Parts.Count() = 3 then
            FineRouting := Parts.Get(2);
        CheckDigitText := Parts.Get(Parts.Count());

        ValidateCoarseRouting(CoarseRouting);
        if FineRouting <> '' then
            ValidateFineRouting(FineRouting);
        ValidateCheckDigitFormat(CheckDigitText);
        ValidateCheckDigitMod97(CoarseRouting, FineRouting, CheckDigitText);
    end;

    local procedure ValidateCoarseRouting(CoarseRouting: Text)
    var
        TypeHelper: Codeunit "Type Helper";
        StateCode: Integer;
        StateCodeText: Text;
        i: Integer;
    begin
        if CoarseRouting = '' then
            Error(CoarseDigitsErr, CoarseRouting);

        for i := 1 to StrLen(CoarseRouting) do
            if not TypeHelper.IsDigit(CoarseRouting[i]) then
                Error(CoarseDigitsErr, CoarseRouting);

        if not (StrLen(CoarseRouting) in [2, 3, 5, 8, 9, 12]) then
            Error(CoarseLengthErr, StrLen(CoarseRouting));

        StateCodeText := CopyStr(CoarseRouting, 1, 2);
        Evaluate(StateCode, StateCodeText);
        if not ((StateCode in [1 .. 16]) or (StateCode = 99)) then
            Error(StateCodeErr, StateCodeText);
    end;

    local procedure ValidateFineRouting(FineRouting: Text)
    begin
        if (StrLen(FineRouting) < 1) or (StrLen(FineRouting) > 30) then
            Error(FineRoutingLengthErr, FineRouting);

        if not IsAlphanumOnly(FineRouting) then
            Error(FineRoutingCharsErr, FineRouting);
    end;

    local procedure ValidateCheckDigitFormat(CheckDigitText: Text)
    var
        TypeHelper: Codeunit "Type Helper";
        i: Integer;
    begin
        if StrLen(CheckDigitText) <> 2 then
            Error(CheckDigitFormatErr, CheckDigitText);

        for i := 1 to StrLen(CheckDigitText) do
            if not TypeHelper.IsDigit(CheckDigitText[i]) then
                Error(CheckDigitFormatErr, CheckDigitText);
    end;

    local procedure ValidateCheckDigitMod97(CoarseRouting: Text; FineRouting: Text; CheckDigitText: Text)
    var
        FullNumeric: Text;
    begin
        FullNumeric := ConvertToNumericString(CoarseRouting + FineRouting + CheckDigitText);
        if ComputeMod97(FullNumeric) <> 1 then
            Error(CheckDigitVerifyErr);
    end;

    local procedure ConvertToNumericString(Input: Text): Text
    var
        TypeHelper: Codeunit "Type Helper";
        UpperInput: Text;
        Result: Text;
        Ch: Char;
        i: Integer;
    begin
        UpperInput := UpperCase(Input);
        for i := 1 to StrLen(UpperInput) do begin
            Ch := UpperInput[i];
            if TypeHelper.IsLatinLetter(Ch) then
                Result += Format(Ch - 55) // A=65 → 10, B=66 → 11, ..., Z=90 → 35
            else
                Result += Format(Ch - 48); // '0'=48 → 0, '1'=49 → 1, etc.
        end;
        exit(Result);
    end;

    local procedure ComputeMod97(NumericString: Text): Integer
    var
        Remainder: Integer;
        DigitValue: Integer;
        i: Integer;
    begin
        Remainder := 0;
        for i := 1 to StrLen(NumericString) do begin
            Evaluate(DigitValue, CopyStr(NumericString, i, 1));
            Remainder := (Remainder * 10 + DigitValue) mod 97;
        end;
        exit(Remainder);
    end;

    local procedure IsAlphanumOnly(Input: Text): Boolean
    var
        TypeHelper: Codeunit "Type Helper";
        Ch: Char;
        i: Integer;
    begin
        if Input = '' then
            exit(false);
        for i := 1 to StrLen(Input) do begin
            Ch := Input[i];
            if not (TypeHelper.IsDigit(Ch) or TypeHelper.IsLatinLetter(Ch)) then
                exit(false);
        end;
        exit(true);
    end;

    local procedure IsSupportedDocumentType(SourceDocumentHeader: RecordRef): Boolean
    begin
        exit(SourceDocumentHeader.Number() in
            [Database::"Sales Header",
            Database::"Sales Invoice Header",
            Database::"Sales Cr.Memo Header",
            Database::"Service Header",
            Database::"Service Invoice Header",
            Database::"Service Cr.Memo Header"]);
    end;

    /// <summary>
    /// Tells whether the document has a line with the VAT category K (intra-community supply).
    /// Such a document needs the deliver-to country (BT-80, BR-IC-12), so its deliver-to address (BG-15) cannot be omitted.
    /// The VAT category is resolved like the export resolves it: from the line, otherwise from the VAT posting setup.
    /// </summary>
    /// <param name="SourceDocumentHeader">A RecordRef pointing to a supported document header.</param>
    /// <returns>True if at least one line is an intra-community supply; otherwise, false.</returns>
    internal procedure HasIntraCommunitySupplyLine(SourceDocumentHeader: RecordRef): Boolean
    var
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        VATPostingSetup: Record "VAT Posting Setup";
        SourceDocumentLine: RecordRef;
        TaxCategory: Code[10];
        VATBusPostingGroup: Code[20];
        VATProdPostingGroup: Code[20];
    begin
        if not IsSupportedDocumentType(SourceDocumentHeader) then
            exit(false);

        // The sales and service document lines share the field numbers of the document keys and VAT posting groups.
        SourceDocumentLine.Open(GetDocumentLineTableNo(SourceDocumentHeader));
        if SourceDocumentHeader.Number() in [Database::"Sales Header", Database::"Service Header"] then
            SourceDocumentLine.Field(SalesLine.FieldNo("Document Type")).SetRange(SourceDocumentHeader.Field(SalesHeader.FieldNo("Document Type")).Value());
        SourceDocumentLine.Field(SalesLine.FieldNo("Document No.")).SetRange(SourceDocumentHeader.Field(SalesHeader.FieldNo("No.")).Value());
        if SourceDocumentLine.FindSet() then
            repeat
                TaxCategory := '';
                // Service lines have no Tax Category field.
                if SourceDocumentLine.Number() in [Database::"Sales Line", Database::"Sales Invoice Line", Database::"Sales Cr.Memo Line"] then
                    TaxCategory := SourceDocumentLine.Field(SalesLine.FieldNo("Tax Category")).Value();
                if TaxCategory = '' then begin
                    VATBusPostingGroup := SourceDocumentLine.Field(SalesLine.FieldNo("VAT Bus. Posting Group")).Value();
                    VATProdPostingGroup := SourceDocumentLine.Field(SalesLine.FieldNo("VAT Prod. Posting Group")).Value();
                    if VATPostingSetup.Get(VATBusPostingGroup, VATProdPostingGroup) then
                        TaxCategory := VATPostingSetup."Tax Category";
                end;
                if TaxCategory = 'K' then
                    exit(true);
            until SourceDocumentLine.Next() = 0;
        exit(false);
    end;

    local procedure GetDocumentLineTableNo(SourceDocumentHeader: RecordRef): Integer
    begin
        case SourceDocumentHeader.Number() of
            Database::"Sales Header":
                exit(Database::"Sales Line");
            Database::"Sales Invoice Header":
                exit(Database::"Sales Invoice Line");
            Database::"Sales Cr.Memo Header":
                exit(Database::"Sales Cr.Memo Line");
            Database::"Service Header":
                exit(Database::"Service Line");
            Database::"Service Invoice Header":
                exit(Database::"Service Invoice Line");
            Database::"Service Cr.Memo Header":
                exit(Database::"Service Cr.Memo Line");
        end;
    end;

    /// <summary>
    /// Resolves the Buyer Reference (BT-10) value using a priority chain.
    /// Priority 1: Document Buyer Reference field — accepted only if it is a structurally valid Leitweg-ID.
    /// Priority 2: Bill-to Customer E-Invoice Routing No.
    /// Priority 3a: Document Buyer Reference if explicitly set but not a valid Leitweg-ID (preserves user intent and migration data).
    /// Priority 3b: Your Reference.
    /// </summary>
    /// <param name="DocumentBuyerReference">The Buyer Reference value stored on the document header.</param>
    /// <param name="BillToCustomerNo">The Bill-to Customer No. used to look up the customer's E-Invoice Routing No.</param>
    /// <param name="YourReference">The Your Reference value stored on the document header.</param>
    /// <returns>The resolved Buyer Reference value, or empty text if none of the sources yield a value.</returns>
    internal procedure GetBuyerReferenceValue(DocumentBuyerReference: Text[100]; BillToCustomerNo: Code[20]; YourReference: Text[35]): Text
    var
        Customer: Record Customer;
    begin
        // Priority 1: Document Buyer Reference — only if it is a structurally valid Leitweg-ID
        if (DocumentBuyerReference <> '') then
            if (StrLen(DocumentBuyerReference) <= 50) then
                if IsValidRoutingNo(CopyStr(DocumentBuyerReference, 1, 50)) then
                    exit(DocumentBuyerReference);

        // Priority 2: Bill-to Customer E-Invoice Routing No.
        Customer.SetLoadFields("E-Invoice Routing No.");
        if Customer.Get(BillToCustomerNo) then
            if Customer."E-Invoice Routing No." <> '' then
                exit(Customer."E-Invoice Routing No.");

        // Priority 3a: Document Buyer Reference if explicitly set but not a valid Leitweg-ID
        //   (preserves explicit user intent and old migration data)
        if DocumentBuyerReference <> '' then
            exit(DocumentBuyerReference);

        // Priority 3b: Your Reference
        exit(YourReference);
    end;

    /// <summary>
    /// Checks whether a Buyer Reference (BT-10) can be resolved for the given document and raises an error if not.
    /// Only runs when the E-Document Service has "Buyer Reference Mandatory" enabled and the document is a supported type.
    /// Uses GetBuyerReferenceValue to resolve the reference via the same priority chain used during export.
    /// </summary>
    /// <param name="EDocumentService">The E-Document Service record. Must have "Buyer Reference Mandatory" set to true for the check to run.</param>
    /// <param name="SourceDocumentHeader">A RecordRef pointing to a supported document header.</param>
    internal procedure CheckBuyerReferenceMandatory(EDocumentService: Record "E-Document Service"; SourceDocumentHeader: RecordRef)
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        BuyerReferenceFieldRef: FieldRef;
        CustomerNoFieldRef: FieldRef;
        YourReferenceFieldRef: FieldRef;
        DocumentNoFieldRef: FieldRef;
        BuyerReference: Text[100];
        BillToCustomerNo: Code[20];
        YourReference: Text[35];
        BuyerReferenceValue: Text;
        MissingBuyerReferenceErr: Label 'Buyer Reference is mandatory for document %1.', Comment = '%1 = Document No.';
    begin
        if not EDocumentService."Buyer Reference Mandatory" then
            exit;
        if not IsSupportedDocumentType(SourceDocumentHeader) then
            exit;
        BuyerReferenceFieldRef := SourceDocumentHeader.Field(SalesInvoiceHeader.FieldNo("Buyer Reference"));
        CustomerNoFieldRef := SourceDocumentHeader.Field(SalesInvoiceHeader.FieldNo("Bill-to Customer No."));
        YourReferenceFieldRef := SourceDocumentHeader.Field(SalesInvoiceHeader.FieldNo("Your Reference"));
        BuyerReference := BuyerReferenceFieldRef.Value();
        BillToCustomerNo := CustomerNoFieldRef.Value();
        YourReference := YourReferenceFieldRef.Value();
        BuyerReferenceValue := GetBuyerReferenceValue(BuyerReference, BillToCustomerNo, YourReference);
        if BuyerReferenceValue = '' then begin
            DocumentNoFieldRef := SourceDocumentHeader.Field(SalesInvoiceHeader.FieldNo("No."));
            Error(MissingBuyerReferenceErr, DocumentNoFieldRef.Value());
        end;
    end;

    /// <summary>
    /// Checks that the seller contact (BG-6) can be fully supplied from the source that the export uses,
    /// so that BR-DE-2 (group present), BR-DE-5 (BT-41 name), BR-DE-6 (BT-42 telephone) and
    /// BR-DE-7 (BT-43 e-mail) are satisfied.
    /// When a salesperson is assigned to the document, the salesperson supplies all three terms and must
    /// therefore have Name, Phone No. and E-Mail. Otherwise they come from Company Information.
    /// The Company Information E-Mail is not checked here: it is the same field that supplies the seller
    /// electronic address (BT-34), which CheckCompanyInfoMandatory already requires in the format codeunits.
    /// </summary>
    /// <param name="SourceDocumentHeader">A RecordRef pointing to a supported document header.</param>
    internal procedure CheckSellerContactMandatory(SourceDocumentHeader: RecordRef)
    var
        CompanyInformation: Record "Company Information";
        SalespersonPurchaser: Record "Salesperson/Purchaser";
        SalespersonCode: Code[20];
    begin
        if not IsSupportedDocumentType(SourceDocumentHeader) then
            exit;

        SalespersonCode := GetSalespersonCode(SourceDocumentHeader);
        if SalespersonCode <> '' then begin
            SalespersonPurchaser.SetLoadFields(Name, "Phone No.", "E-Mail");
            if SalespersonPurchaser.Get(SalespersonCode) then begin
                if SalespersonPurchaser.Name = '' then
                    SalespersonPurchaser.FieldError(Name, SellerContactReasonErr);
                if SalespersonPurchaser."Phone No." = '' then
                    SalespersonPurchaser.FieldError("Phone No.", SellerContactReasonErr);
                if SalespersonPurchaser."E-Mail" = '' then
                    SalespersonPurchaser.FieldError("E-Mail", SellerContactReasonErr);
                exit;
            end;
        end;

        CompanyInformation.SetLoadFields("Contact Person", "Phone No.");
        CompanyInformation.Get();
        if CompanyInformation."Contact Person" = '' then
            CompanyInformation.FieldError("Contact Person", SellerContactReasonErr);
        if CompanyInformation."Phone No." = '' then
            CompanyInformation.FieldError("Phone No.", SellerContactReasonErr);
    end;

    local procedure GetSalespersonCode(SourceDocumentHeader: RecordRef): Code[20]
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        ServiceInvoiceHeader: Record "Service Invoice Header";
        SalespersonCodeFieldRef: FieldRef;
        SalespersonFieldNo: Integer;
    begin
        SalespersonFieldNo := SalesInvoiceHeader.FieldNo("Salesperson Code");
        if SourceDocumentHeader.Number() in
            [Database::"Service Header", Database::"Service Invoice Header", Database::"Service Cr.Memo Header"]
        then
            SalespersonFieldNo := ServiceInvoiceHeader.FieldNo("Salesperson Code");

        SalespersonCodeFieldRef := SourceDocumentHeader.Field(SalespersonFieldNo);
        exit(SalespersonCodeFieldRef.Value());
    end;

    /// <summary>
    /// Tells whether a signed amount is reported as a charge or as an allowance.
    /// </summary>
    /// <param name="SignedAmount">The signed amount of the allowance/charge.</param>
    /// <returns>True for a charge, false for an allowance.</returns>
    internal procedure IsCharge(SignedAmount: Decimal): Boolean
    begin
        exit(SignedAmount >= 0);
    end;

    /// <summary>
    /// Gets the amount to report for a signed allowance/charge amount. The e-document formats report allowances with a
    /// positive amount and distinguish them from charges through the charge indicator.
    /// </summary>
    /// <param name="SignedAmount">The signed amount of the allowance/charge.</param>
    /// <returns>The absolute amount.</returns>
    internal procedure GetReportedAmount(SignedAmount: Decimal): Decimal
    begin
        exit(Abs(SignedAmount));
    end;

    /// <summary>
    /// Gets the MIME code of a document attachment that is exported as an additional supporting document (BG-24).
    /// </summary>
    /// <param name="DocumentAttachment">The document attachment.</param>
    /// <returns>The MIME code, or an empty text when the file type has none.</returns>
    internal procedure GetAttachmentMimeCode(var DocumentAttachment: Record "Document Attachment"): Text
    begin
        case DocumentAttachment."File Type" of
            "Document Attachment File Type"::Image:
                case LowerCase(DocumentAttachment."File Extension") of
                    'png':
                        exit('image/png');
                    'jpeg', 'jpg':
                        exit('image/jpeg');
                end;
            "Document Attachment File Type"::PDF:
                exit('application/pdf');
            "Document Attachment File Type"::Excel:
                if LowerCase(DocumentAttachment."File Extension") = 'xlsx' then
                    exit('application/vnd.openxmlformats-officedocument.spreadsheetml.sheet');
            "Document Attachment File Type"::Other:
                exit(GetAttachmentMimeCodeFromExtension(DocumentAttachment."File Extension"));
        end;
    end;

    local procedure GetAttachmentMimeCodeFromExtension(FileExtension: Text): Text
    begin
        case LowerCase(FileExtension) of
            'csv':
                exit('text/csv');
            'ods':
                exit('application/vnd.oasis.opendocument.spreadsheet');
        end;
    end;

    /// <summary>
    /// Tells whether an additional supporting document (BT-125) with the given MIME code may be embedded in the e-document.
    /// </summary>
    /// <param name="MimeCode">The MIME code of the attachment.</param>
    /// <returns>True if the MIME code is supported; otherwise, false.</returns>
    internal procedure IsSupportedAttachmentMimeCode(MimeCode: Text): Boolean
    begin
        case MimeCode of
            'application/pdf',
            'image/png',
            'image/jpeg',
            'text/csv',
            'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
            'application/vnd.oasis.opendocument.spreadsheet':
                exit(true);
        end;
        exit(false);
    end;

    [TryFunction]
    local procedure TryValidateRoutingNo(RoutingNo: Text[50])
    begin
        ValidateRoutingNo(RoutingNo);
    end;

    var
        OverallLengthErr: Label 'The E-Invoice Routing No. must be between 5 and 46 characters long. Current length: %1.', Comment = '%1 = actual length';
        SegmentCountErr: Label 'The E-Invoice Routing No. must consist of 2 or 3 segments separated by hyphens (-).';
        CoarseDigitsErr: Label 'The coarse routing segment must contain only digits (0-9). Found: "%1".', Comment = '%1 = coarse routing value';
        CoarseLengthErr: Label 'The coarse routing segment must be 2, 3, 5, 8, 9, or 12 digits long. Current length: %1.', Comment = '%1 = actual length';
        StateCodeErr: Label 'The coarse routing segment must start with a valid German state code (01-16) or federal code (99). Found: "%1".', Comment = '%1 = two-digit state code';
        FineRoutingLengthErr: Label 'The fine routing segment must be between 1 and 30 characters long. Found: "%1".', Comment = '%1 = fine routing value';
        FineRoutingCharsErr: Label 'The fine routing segment must contain only letters (A-Z) and digits (0-9). Found: "%1".', Comment = '%1 = fine routing value';
        CheckDigitFormatErr: Label 'The check digit must be exactly 2 digits. Found: "%1".', Comment = '%1 = check digit value';
        CheckDigitVerifyErr: Label 'The check digit verification failed (Mod 97-10). The E-Invoice Routing No. may contain a typo.';
        SellerContactReasonErr: Label 'must be filled in. It is required for the seller contact (BG-6) of the electronic document';
}