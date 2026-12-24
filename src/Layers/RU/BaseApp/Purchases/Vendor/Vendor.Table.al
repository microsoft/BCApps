// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Purchases.Vendor;

using Microsoft.Bank.BankAccount;
using Microsoft.CRM.BusinessRelation;
using Microsoft.CRM.Contact;
using Microsoft.CRM.Outlook;
using Microsoft.CRM.Setup;
using Microsoft.CRM.Team;
using Microsoft.EServices.EDocument;
using Microsoft.EServices.OnlineMap;
using Microsoft.Finance.Analysis;
using Microsoft.Finance.Currency;
using Microsoft.Finance.Dimension;
using Microsoft.Finance.GeneralLedger.Account;
using Microsoft.Finance.GeneralLedger.Journal;
using Microsoft.Finance.GeneralLedger.Ledger;
using Microsoft.Finance.GeneralLedger.Setup;
using Microsoft.Finance.ReceivablesPayables;
using Microsoft.Finance.SalesTax;
using Microsoft.Finance.VAT.Registration;
using Microsoft.Finance.VAT.Setup;
using Microsoft.Foundation.Address;
using Microsoft.Foundation.Calendar;
using Microsoft.Foundation.Comment;
using Microsoft.Foundation.Enums;
using Microsoft.Foundation.NoSeries;
using Microsoft.Foundation.PaymentTerms;
using Microsoft.Foundation.Period;
using Microsoft.Foundation.Reporting;
using Microsoft.Foundation.Shipping;
using Microsoft.HumanResources.Employee;
using Microsoft.Integration.Dataverse;
using Microsoft.Integration.Graph;
using Microsoft.Intercompany.Partner;
using Microsoft.Inventory;
using Microsoft.Inventory.Intrastat;
using Microsoft.Inventory.Item.Catalog;
using Microsoft.Inventory.Location;
using Microsoft.Inventory.Tracking;
using Microsoft.Pricing.Calculation;
using Microsoft.Pricing.PriceList;
using Microsoft.Pricing.Source;
using Microsoft.Purchases.Archive;
using Microsoft.Purchases.Document;
using Microsoft.Purchases.History;
using Microsoft.Purchases.Payables;
using Microsoft.Purchases.Pricing;
using Microsoft.Purchases.Setup;
using Microsoft.Sales.Customer;
using Microsoft.Sales.FinanceCharge;
using Microsoft.Utilities;
using System;
using System.Automation;
using System.Email;
using System.Globalization;
using System.Reflection;
using System.Security.User;
using System.Utilities;

table 23 Vendor
{
    Caption = 'Vendor';
    DataCaptionFields = "No.", Name;
    DrillDownPageID = "Vendor List";
    LookupPageID = "Vendor Lookup";
    Permissions = TableData "Vendor Ledger Entry" = r,
                  TableData "Price List Header" = rd,
                  TableData "Price List Line" = rd,
                  TableData "Purchase Price" = rd,
                  TableData "Purchase Line Discount" = rd,
                  TableData "Purchase Price Access" = rd,
                  TableData "Purchase Discount Access" = rd,
                  tabledata Language = r,
                  tabledata "Language Selection" = r;
    DataClassification = CustomerContent;

    fields
    {
        field(1; "No."; Code[20])
        {
            Caption = 'No.';
            ToolTip = 'Specifies the number of the vendor. The field is either filled automatically from a defined number series, or you enter the number manually because you have enabled manual number entry in the number-series setup.';
            OptimizeForTextSearch = true;

            trigger OnValidate()
            begin
                if "No." <> xRec."No." then begin
                    PurchSetup.Get();
                    NoSeries.TestManual(PurchSetup."Vendor Nos.");
                    "No. Series" := '';
                end;
                if "Invoice Disc. Code" = '' then
                    "Invoice Disc. Code" := "No.";
                OnAfterValidateNo(Rec, xRec);
            end;
        }
        field(2; Name; Text[100])
        {
            Caption = 'Name';
            ToolTip = 'Specifies the vendor''s name. You can enter a maximum of 30 characters, both numbers and letters.';
            OptimizeForTextSearch = true;

            trigger OnValidate()
            begin
                if ("Search Name" = UpperCase(xRec.Name)) or ("Search Name" = '') then
                    "Search Name" := Name;

                UpdateMyVendor(FieldNo(Name));
            end;
        }
        field(3; "Search Name"; Code[100])
        {
            Caption = 'Search Name';
            ToolTip = 'Specifies an alternate name that you can use to search for the record in question when you cannot remember the value in the Name field.';
            OptimizeForTextSearch = true;
        }
        field(4; "Name 2"; Text[50])
        {
            Caption = 'Name 2';
            ToolTip = 'Specifies an additional part of the name.';
            OptimizeForTextSearch = true;
        }
        field(5; Address; Text[100])
        {
            Caption = 'Address';
            ToolTip = 'Specifies the vendor street address.';
            OptimizeForTextSearch = true;
        }
        field(6; "Address 2"; Text[50])
        {
            Caption = 'Address 2';
            ToolTip = 'Specifies additional address information.';
            OptimizeForTextSearch = true;
        }
        field(7; City; Text[30])
        {
            Caption = 'City';
            ToolTip = 'Specifies the vendor''s city.';
            OptimizeForTextSearch = true;
            TableRelation = if ("Country/Region Code" = const('')) "Post Code".City
            else
            if ("Country/Region Code" = filter(<> '')) "Post Code".City where("Country/Region Code" = field("Country/Region Code"));
            ValidateTableRelation = false;

            trigger OnLookup()
            begin
                OnBeforeLookupCity(Rec, PostCode);

                PostCode.LookupPostCode(City, "Post Code", County, "Country/Region Code");

                OnAfterLookupCity(Rec, PostCode);
            end;

            trigger OnValidate()
            var
                IsHandled: Boolean;
            begin
                IsHandled := false;
                OnBeforeValidateCity(Rec, PostCode, CurrFieldNo, IsHandled);
                if not IsHandled then
                    PostCode.ValidateCity(City, "Post Code", County, "Country/Region Code", (CurrFieldNo <> 0) and GuiAllowed);

                OnAfterValidateCity(Rec, xRec);
            end;
        }
        field(8; Contact; Text[100])
        {
            Caption = 'Contact';
            ToolTip = 'Specifies the name of the person you regularly contact when you do business with this vendor.';
            OptimizeForTextSearch = true;

            trigger OnLookup()
            var
                ContactBusinessRelation: Record "Contact Business Relation";
                Cont: Record Contact;
                TempVend: Record Vendor temporary;
            begin
                if ContactBusinessRelation.FindByRelation(ContactBusinessRelation."Link to Table"::Vendor, "No.") then
                    Cont.SetRange("Company No.", ContactBusinessRelation."Contact No.")
                else
                    Cont.SetRange("Company No.", '');

                if "Primary Contact No." <> '' then
                    if Cont.Get("Primary Contact No.") then;
                if PAGE.RunModal(0, Cont) = ACTION::LookupOK then begin
                    TempVend.Copy(Rec);
                    Find();
                    TransferFields(TempVend, false);
                    Validate("Primary Contact No.", Cont."No.");
                end;
            end;

            trigger OnValidate()
            begin
                if MarketingSetup.Get() then
                    if MarketingSetup."Bus. Rel. Code for Vendors" <> '' then begin
                        if (xRec.Contact = '') and (xRec."Primary Contact No." = '') and (Contact <> '') then begin
                            Modify();
                            UpdateContFromVend.OnModify(Rec);
                            UpdateContFromVend.InsertNewContactPerson(Rec, false);
                            Modify(true);
                        end;
                        exit;
                    end;
            end;
        }
        field(9; "Phone No."; Text[30])
        {
            Caption = 'Phone No.';
            ToolTip = 'Specifies the vendor''s telephone number.';
            OptimizeForTextSearch = true;
            ExtendedDatatype = PhoneNo;

            trigger OnValidate()
            var
                Char: DotNet Char;
                i: Integer;
            begin
                for i := 1 to StrLen("Phone No.") do
                    if Char.IsLetter("Phone No."[i]) then
                        FieldError("Phone No.", PhoneNoCannotContainLettersErr);

                UpdateMyVendor(FieldNo("Phone No."));
            end;
        }
        field(10; "Telex No."; Text[20])
        {
            Caption = 'Telex No.';
            OptimizeForTextSearch = true;
        }
        field(14; "Our Account No."; Text[20])
        {
            Caption = 'Our Account No.';
            MaskType = Concealed;
            ToolTip = 'Specifies your account number with the vendor, if you have one.';
            OptimizeForTextSearch = true;
        }
        field(15; "Territory Code"; Code[10])
        {
            Caption = 'Territory Code';
            TableRelation = Territory;
        }
        field(16; "Global Dimension 1 Code"; Code[20])
        {
            CaptionClass = '1,1,1';
            Caption = 'Global Dimension 1 Code';
            TableRelation = "Dimension Value".Code where("Global Dimension No." = const(1),
                                                          Blocked = const(false));

            trigger OnValidate()
            begin
                Rec.ValidateShortcutDimCode(1, "Global Dimension 1 Code");
            end;
        }
        field(17; "Global Dimension 2 Code"; Code[20])
        {
            CaptionClass = '1,1,2';
            Caption = 'Global Dimension 2 Code';
            TableRelation = "Dimension Value".Code where("Global Dimension No." = const(2),
                                                          Blocked = const(false));

            trigger OnValidate()
            begin
                Rec.ValidateShortcutDimCode(2, "Global Dimension 2 Code");
            end;
        }
        field(19; "Budgeted Amount"; Decimal)
        {
            AutoFormatExpression = Rec."Currency Code";
            AutoFormatType = 1;
            Caption = 'Budgeted Amount';
        }
        field(21; "Vendor Posting Group"; Code[20])
        {
            Caption = 'Vendor Posting Group';
            ToolTip = 'Specifies the vendor''s market type to link business transactions made for the vendor with the appropriate account in the general ledger.';
            TableRelation = "Vendor Posting Group";
        }
        field(22; "Currency Code"; Code[10])
        {
            Caption = 'Currency Code';
            ToolTip = 'Specifies the currency code that is inserted by default when you create purchase documents or journal lines for the vendor.';
            TableRelation = Currency;

            trigger OnValidate()
            begin
                UpdateCurrencyId();
            end;
        }
        field(24; "Language Code"; Code[10])
        {
            Caption = 'Language Code';
            ToolTip = 'Specifies the language that is used when translating specified text on documents to foreign business partner, such as an item description on an order confirmation.';
            TableRelation = Language;

            trigger OnValidate()
            begin
                UpdateFormatRegion();
            end;
        }
        field(25; "Registration Number"; Text[50])
        {
            Caption = 'Registration No.';
            ToolTip = 'Specifies the registration number of the vendor. You can enter a maximum of 20 characters, both numbers and letters.';
            OptimizeForTextSearch = true;

            trigger OnValidate()
            var
                IsHandled: Boolean;
            begin
                IsHandled := false;
                OnBeforeValidateRegistrationNumber(Rec, IsHandled);
                if IsHandled then
                    exit;
                if StrLen("Registration Number") > 20 then
                    FieldError("Registration Number", FieldLengthErr);
            end;
        }
        field(26; "Statistics Group"; Integer)
        {
            Caption = 'Statistics Group';
            ToolTip = 'Specifies the statistics group.';
        }
        field(27; "Payment Terms Code"; Code[10])
        {
            Caption = 'Payment Terms Code';
            ToolTip = 'Specifies a formula that calculates the payment due date, payment discount date, and payment discount amount.';
            TableRelation = "Payment Terms";

            trigger OnValidate()
            begin
                UpdatePaymentTermsId();
            end;
        }
        field(28; "Fin. Charge Terms Code"; Code[10])
        {
            Caption = 'Fin. Charge Terms Code';
            ToolTip = 'Specifies the code for the involved finance charges in case of late payment.';
            TableRelation = "Finance Charge Terms";
        }
        field(29; "Purchaser Code"; Code[20])
        {
            Caption = 'Purchaser Code';
            ToolTip = 'Specifies which purchaser is assigned to the vendor.';
            TableRelation = "Salesperson/Purchaser" where(Blocked = const(false));

            trigger OnValidate()
            begin
                ValidatePurchaserCode();
            end;
        }
        field(30; "Shipment Method Code"; Code[10])
        {
            Caption = 'Shipment Method Code';
            ToolTip = 'Specifies the delivery conditions of the related shipment, such as free on board (FOB).';
            TableRelation = "Shipment Method";
        }
        field(31; "Shipping Agent Code"; Code[10])
        {
            Caption = 'Shipping Agent Code';
            TableRelation = "Shipping Agent";
        }
        field(33; "Invoice Disc. Code"; Code[20])
        {
            Caption = 'Invoice Disc. Code';
            ToolTip = 'Specifies the vendor''s invoice discount code. When you set up a new vendor card, the number you have entered in the No. field is automatically inserted.';
            TableRelation = Vendor;
            ValidateTableRelation = false;
        }
        field(35; "Country/Region Code"; Code[10])
        {
            Caption = 'Country/Region Code';
            ToolTip = 'Specifies the country/region of the address.';
            TableRelation = "Country/Region";

            trigger OnValidate()
            begin
                PostCode.CheckClearPostCodeCityCounty(City, "Post Code", County, "Country/Region Code", xRec."Country/Region Code");

                if "Country/Region Code" <> xRec."Country/Region Code" then
                    VATRegistrationValidation();
            end;
        }
        field(38; Comment; Boolean)
        {
            CalcFormula = exist("Comment Line" where("Table Name" = const(Vendor),
                                                      "No." = field("No.")));
            Caption = 'Comment';
            Editable = false;
            FieldClass = FlowField;
        }
        field(39; Blocked; Enum "Vendor Blocked")
        {
            Caption = 'Blocked';
            ToolTip = 'Specifies whether transactions with this vendor are restricted. Use this field to control vendor activity, such as temporarily halting payments or fully blocking a vendor due to compliance or business decisions. The field can have one of the following values: (blank) - No restrictions, all transactions are allowed. All - All transactions with this vendor are blocked. You cannot create or post any documents or journals with the vendor. Payment - Only payment transactions are blocked. You can still create and post purchase documents, but you cannot make payments to the vendor.';

            trigger OnValidate()
            begin
                if (Blocked <> Blocked::All) and "Privacy Blocked" then
                    if GuiAllowed then
                        if Confirm(ConfirmBlockedPrivacyBlockedQst) then
                            "Privacy Blocked" := false
                        else
                            Error('')
                    else
                        Error(CanNotChangeBlockedDueToPrivacyBlockedErr);
            end;
        }
        field(45; "Pay-to Vendor No."; Code[20])
        {
            Caption = 'Pay-to Vendor No.';
            ToolTip = 'Specifies the number of a different vendor whom you pay for products delivered by the vendor on the vendor card.';
            TableRelation = Vendor;
            OptimizeForTextSearch = true;
        }
        field(46; Priority; Integer)
        {
            Caption = 'Priority';
            ToolTip = 'Specifies the importance of the vendor when suggesting payments using the Suggest Vendor Payments function.';
        }
        field(47; "Payment Method Code"; Code[10])
        {
            Caption = 'Payment Method Code';
            ToolTip = 'Specifies how to make payment, such as with bank transfer, cash, or check.';
            TableRelation = "Payment Method";

            trigger OnValidate()
            begin
                UpdatePaymentMethodId();
            end;
        }
        field(48; "Format Region"; Text[80])
        {
            Caption = 'Format Region';
            ToolTip = 'Specifies the region format to be used on printouts for this vendor.';
            OptimizeForTextSearch = true;
            TableRelation = "Language Selection"."Language Tag";
        }
#pragma warning disable AA0232
        field(52; "First Transaction Date"; Date)
        {
            Caption = 'Vendor Since';
            ToolTip = 'Specifies the date of the first transaction with the vendor.';
            FieldClass = FlowField;
            CalcFormula = min("Vendor Ledger Entry"."Posting Date" where("Vendor No." = field("No.")));
        }
#pragma warning restore AA0232
        field(53; "Last Modified Date Time"; DateTime)
        {
            Caption = 'Last Modified Date Time';
            Editable = false;
        }
        field(54; "Last Date Modified"; Date)
        {
            Caption = 'Last Date Modified';
            ToolTip = 'Specifies when the vendor card was last modified.';
            Editable = false;
        }
        field(55; "Date Filter"; Date)
        {
            Caption = 'Date Filter';
            FieldClass = FlowFilter;
        }
        field(56; "Global Dimension 1 Filter"; Code[20])
        {
            CaptionClass = '1,3,1';
            Caption = 'Global Dimension 1 Filter';
            FieldClass = FlowFilter;
            TableRelation = "Dimension Value".Code where("Global Dimension No." = const(1));
        }
        field(57; "Global Dimension 2 Filter"; Code[20])
        {
            CaptionClass = '1,3,2';
            Caption = 'Global Dimension 2 Filter';
            FieldClass = FlowFilter;
            TableRelation = "Dimension Value".Code where("Global Dimension No." = const(2));
        }
        field(58; Balance; Decimal)
        {
            AutoFormatExpression = Rec."Currency Code";
            AutoFormatType = 1;
            CalcFormula = - sum("Detailed Vendor Ledg. Entry".Amount where("Vendor No." = field("No."),
                                                                           "Initial Entry Global Dim. 1" = field("Global Dimension 1 Filter"),
                                                                           "Initial Entry Global Dim. 2" = field("Global Dimension 2 Filter"),
                                                                           "Currency Code" = field("Currency Filter"),
                                                                           "Excluded from calculation" = const(false),
                                                                           "Agreement No." = field("Agreement Filter"),
                                                                           "Prepmt. Diff. in TA" = const(false)));
            Caption = 'Balance';
            Editable = false;
            FieldClass = FlowField;
        }
        field(59; "Balance (LCY)"; Decimal)
        {
            AutoFormatType = 1;
            AutoFormatExpression = '';
            CalcFormula = - sum("Detailed Vendor Ledg. Entry"."Amount (LCY)" where("Vendor No." = field("No."),
                                                                                   "Initial Entry Global Dim. 1" = field("Global Dimension 1 Filter"),
                                                                                   "Initial Entry Global Dim. 2" = field("Global Dimension 2 Filter"),
                                                                                   "Currency Code" = field("Currency Filter"),
                                                                                   "Excluded from calculation" = const(false),
                                                                                   "Agreement No." = field("Agreement Filter"),
                                                                                   "Prepmt. Diff. in TA" = const(false)));
            Caption = 'Balance (LCY)';
            Editable = false;
            FieldClass = FlowField;
        }
        field(60; "Net Change"; Decimal)
        {
            AutoFormatExpression = Rec."Currency Code";
            AutoFormatType = 1;
            CalcFormula = - sum("Detailed Vendor Ledg. Entry".Amount where("Vendor No." = field("No."),
                                                                           "Initial Entry Global Dim. 1" = field("Global Dimension 1 Filter"),
                                                                           "Initial Entry Global Dim. 2" = field("Global Dimension 2 Filter"),
                                                                           "Posting Date" = field("Date Filter"),
                                                                           "Currency Code" = field("Currency Filter"),
                                                                           "Excluded from calculation" = const(false),
                                                                           "Agreement No." = field("Agreement Filter"),
                                                                           "Prepmt. Diff. in TA" = const(false)));
            Caption = 'Net Change';
            Editable = false;
            FieldClass = FlowField;
        }
        field(61; "Net Change (LCY)"; Decimal)
        {
            AutoFormatType = 1;
            AutoFormatExpression = '';
            CalcFormula = - sum("Detailed Vendor Ledg. Entry"."Amount (LCY)" where("Vendor No." = field("No."),
                                                                                   "Initial Entry Global Dim. 1" = field("Global Dimension 1 Filter"),
                                                                                   "Initial Entry Global Dim. 2" = field("Global Dimension 2 Filter"),
                                                                                   "Posting Date" = field("Date Filter"),
                                                                                   "Currency Code" = field("Currency Filter"),
                                                                                   "Excluded from calculation" = const(false),
                                                                                   "Agreement No." = field("Agreement Filter"),
                                                                                   "Prepmt. Diff. in TA" = const(false)));
            Caption = 'Net Change (LCY)';
            Editable = false;
            FieldClass = FlowField;
        }
        field(62; "Purchases (LCY)"; Decimal)
        {
            AutoFormatType = 1;
            AutoFormatExpression = '';
            CalcFormula = - sum("Vendor Ledger Entry"."Purchase (LCY)" where("Vendor No." = field("No."),
                                                                             "Global Dimension 1 Code" = field("Global Dimension 1 Filter"),
                                                                             "Global Dimension 2 Code" = field("Global Dimension 2 Filter"),
                                                                             "Posting Date" = field("Date Filter"),
                                                                             "Currency Code" = field("Currency Filter"),
                                                                             "Agreement No." = field("Agreement Filter")));
            Caption = 'Purchases (LCY)';
            Editable = false;
            FieldClass = FlowField;
        }
        field(64; "Inv. Discounts (LCY)"; Decimal)
        {
            AutoFormatType = 1;
            AutoFormatExpression = '';
            CalcFormula = - sum("Vendor Ledger Entry"."Inv. Discount (LCY)" where("Vendor No." = field("No."),
                                                                                  "Global Dimension 1 Code" = field("Global Dimension 1 Filter"),
                                                                                  "Global Dimension 2 Code" = field("Global Dimension 2 Filter"),
                                                                                  "Posting Date" = field("Date Filter"),
                                                                                  "Currency Code" = field("Currency Filter"),
                                                                                  "Agreement No." = field("Agreement Filter")));
            Caption = 'Inv. Discounts (LCY)';
            Editable = false;
            FieldClass = FlowField;
        }
        field(65; "Pmt. Discounts (LCY)"; Decimal)
        {
            AutoFormatType = 1;
            AutoFormatExpression = '';
            CalcFormula = sum("Detailed Vendor Ledg. Entry"."Amount (LCY)" where("Vendor No." = field("No."),
                                                                                  "Entry Type" = filter("Payment Discount" .. "Payment Discount (VAT Adjustment)"),
                                                                                  "Initial Entry Global Dim. 1" = field("Global Dimension 1 Filter"),
                                                                                  "Initial Entry Global Dim. 2" = field("Global Dimension 2 Filter"),
                                                                                  "Posting Date" = field("Date Filter"),
                                                                                  "Currency Code" = field("Currency Filter"),
                                                                                  "Agreement No." = field("Agreement Filter")));
            Caption = 'Pmt. Discounts (LCY)';
            Editable = false;
            FieldClass = FlowField;
        }
        field(66; "Balance Due"; Decimal)
        {
            AutoFormatExpression = Rec."Currency Code";
            AutoFormatType = 1;
            CalcFormula = - sum("Detailed Vendor Ledg. Entry".Amount where("Vendor No." = field("No."),
                                                                           "Initial Entry Due Date" = field(upperlimit("Date Filter")),
                                                                           "Initial Entry Global Dim. 1" = field("Global Dimension 1 Filter"),
                                                                           "Initial Entry Global Dim. 2" = field("Global Dimension 2 Filter"),
                                                                           "Currency Code" = field("Currency Filter"),
                                                                           "Excluded from calculation" = const(false),
                                                                           "Agreement No." = field("Agreement Filter"),
                                                                           "Prepmt. Diff. in TA" = const(false)));
            Caption = 'Balance Due';
            Editable = false;
            FieldClass = FlowField;
        }
        field(67; "Balance Due (LCY)"; Decimal)
        {
            AutoFormatType = 1;
            AutoFormatExpression = '';
            CalcFormula = - sum("Detailed Vendor Ledg. Entry"."Amount (LCY)" where("Vendor No." = field("No."),
                                                                                   "Initial Entry Due Date" = field(upperlimit("Date Filter")),
                                                                                   "Initial Entry Global Dim. 1" = field("Global Dimension 1 Filter"),
                                                                                   "Initial Entry Global Dim. 2" = field("Global Dimension 2 Filter"),
                                                                                   "Currency Code" = field("Currency Filter"),
                                                                                   "Excluded from calculation" = const(false),
                                                                                   "Agreement No." = field("Agreement Filter"),
                                                                                   "Prepmt. Diff. in TA" = const(false)));
            Caption = 'Balance Due (LCY)';
            Editable = false;
            FieldClass = FlowField;
        }
        field(69; Payments; Decimal)
        {
            AutoFormatExpression = Rec."Currency Code";
            AutoFormatType = 1;
            CalcFormula = sum("Detailed Vendor Ledg. Entry".Amount where("Initial Document Type" = const(Payment),
                                                                          "Entry Type" = const("Initial Entry"),
                                                                          "Vendor No." = field("No."),
                                                                          "Initial Entry Global Dim. 1" = field("Global Dimension 1 Filter"),
                                                                          "Initial Entry Global Dim. 2" = field("Global Dimension 2 Filter"),
                                                                          "Posting Date" = field("Date Filter"),
                                                                          "Currency Code" = field("Currency Filter"),
                                                                          "Agreement No." = field("Agreement Filter")));
            Caption = 'Payments';
            Editable = false;
            FieldClass = FlowField;
        }
        field(70; "Invoice Amounts"; Decimal)
        {
            AutoFormatExpression = Rec."Currency Code";
            AutoFormatType = 1;
            CalcFormula = - sum("Detailed Vendor Ledg. Entry".Amount where("Initial Document Type" = const(Invoice),
                                                                           "Entry Type" = const("Initial Entry"),
                                                                           "Vendor No." = field("No."),
                                                                           "Initial Entry Global Dim. 1" = field("Global Dimension 1 Filter"),
                                                                           "Initial Entry Global Dim. 2" = field("Global Dimension 2 Filter"),
                                                                           "Posting Date" = field("Date Filter"),
                                                                           "Currency Code" = field("Currency Filter"),
                                                                           "Agreement No." = field("Agreement Filter")));
            Caption = 'Invoice Amounts';
            Editable = false;
            FieldClass = FlowField;
        }
        field(71; "Cr. Memo Amounts"; Decimal)
        {
            AutoFormatExpression = Rec."Currency Code";
            AutoFormatType = 1;
            CalcFormula = sum("Detailed Vendor Ledg. Entry".Amount where("Initial Document Type" = const("Credit Memo"),
                                                                          "Entry Type" = const("Initial Entry"),
                                                                          "Vendor No." = field("No."),
                                                                          "Initial Entry Global Dim. 1" = field("Global Dimension 1 Filter"),
                                                                          "Initial Entry Global Dim. 2" = field("Global Dimension 2 Filter"),
                                                                          "Posting Date" = field("Date Filter"),
                                                                          "Currency Code" = field("Currency Filter"),
                                                                          "Agreement No." = field("Agreement Filter")));
            Caption = 'Cr. Memo Amounts';
            Editable = false;
            FieldClass = FlowField;
        }
        field(72; "Finance Charge Memo Amounts"; Decimal)
        {
            AutoFormatExpression = Rec."Currency Code";
            AutoFormatType = 1;
            CalcFormula = - sum("Detailed Vendor Ledg. Entry".Amount where("Initial Document Type" = const("Finance Charge Memo"),
                                                                           "Entry Type" = const("Initial Entry"),
                                                                           "Vendor No." = field("No."),
                                                                           "Initial Entry Global Dim. 1" = field("Global Dimension 1 Filter"),
                                                                           "Initial Entry Global Dim. 2" = field("Global Dimension 2 Filter"),
                                                                           "Posting Date" = field("Date Filter"),
                                                                           "Currency Code" = field("Currency Filter"),
                                                                           "Agreement No." = field("Agreement Filter")));
            Caption = 'Finance Charge Memo Amounts';
            Editable = false;
            FieldClass = FlowField;
        }
        field(74; "Payments (LCY)"; Decimal)
        {
            AutoFormatType = 1;
            AutoFormatExpression = '';
            CalcFormula = sum("Detailed Vendor Ledg. Entry"."Amount (LCY)" where("Initial Document Type" = const(Payment),
                                                                                  "Entry Type" = const("Initial Entry"),
                                                                                  "Vendor No." = field("No."),
                                                                                  "Initial Entry Global Dim. 1" = field("Global Dimension 1 Filter"),
                                                                                  "Initial Entry Global Dim. 2" = field("Global Dimension 2 Filter"),
                                                                                  "Posting Date" = field("Date Filter"),
                                                                                  "Currency Code" = field("Currency Filter"),
                                                                                  "Agreement No." = field("Agreement Filter")));
            Caption = 'Payments (LCY)';
            Editable = false;
            FieldClass = FlowField;
        }
        field(75; "Inv. Amounts (LCY)"; Decimal)
        {
            AutoFormatType = 1;
            AutoFormatExpression = '';
            CalcFormula = - sum("Detailed Vendor Ledg. Entry"."Amount (LCY)" where("Initial Document Type" = const(Invoice),
                                                                                   "Entry Type" = const("Initial Entry"),
                                                                                   "Vendor No." = field("No."),
                                                                                   "Initial Entry Global Dim. 1" = field("Global Dimension 1 Filter"),
                                                                                   "Initial Entry Global Dim. 2" = field("Global Dimension 2 Filter"),
                                                                                   "Posting Date" = field("Date Filter"),
                                                                                   "Currency Code" = field("Currency Filter"),
                                                                                   "Agreement No." = field("Agreement Filter")));
            Caption = 'Inv. Amounts (LCY)';
            Editable = false;
            FieldClass = FlowField;
        }
        field(76; "Cr. Memo Amounts (LCY)"; Decimal)
        {
            AutoFormatType = 1;
            AutoFormatExpression = '';
            CalcFormula = sum("Detailed Vendor Ledg. Entry"."Amount (LCY)" where("Initial Document Type" = const("Credit Memo"),
                                                                                  "Entry Type" = const("Initial Entry"),
                                                                                  "Vendor No." = field("No."),
                                                                                  "Initial Entry Global Dim. 1" = field("Global Dimension 1 Filter"),
                                                                                  "Initial Entry Global Dim. 2" = field("Global Dimension 2 Filter"),
                                                                                  "Posting Date" = field("Date Filter"),
                                                                                  "Currency Code" = field("Currency Filter"),
                                                                                  "Agreement No." = field("Agreement Filter")));
            Caption = 'Cr. Memo Amounts (LCY)';
            Editable = false;
            FieldClass = FlowField;
        }
        field(77; "Fin. Charge Memo Amounts (LCY)"; Decimal)
        {
            AutoFormatType = 1;
            AutoFormatExpression = '';
            CalcFormula = - sum("Detailed Vendor Ledg. Entry"."Amount (LCY)" where("Initial Document Type" = const("Finance Charge Memo"),
                                                                                   "Entry Type" = const("Initial Entry"),
                                                                                   "Vendor No." = field("No."),
                                                                                   "Initial Entry Global Dim. 1" = field("Global Dimension 1 Filter"),
                                                                                   "Initial Entry Global Dim. 2" = field("Global Dimension 2 Filter"),
                                                                                   "Posting Date" = field("Date Filter"),
                                                                                   "Currency Code" = field("Currency Filter"),
                                                                                   "Agreement No." = field("Agreement Filter")));
            Caption = 'Fin. Charge Memo Amounts (LCY)';
            Editable = false;
            FieldClass = FlowField;
        }
        field(78; "Outstanding Orders"; Decimal)
        {
            AccessByPermission = TableData "Purch. Rcpt. Header" = R;
            AutoFormatExpression = Rec."Currency Code";
            AutoFormatType = 1;
            CalcFormula = sum("Purchase Line"."Outstanding Amount" where("Document Type" = const(Order),
                                                                          "Pay-to Vendor No." = field("No."),
                                                                          "Shortcut Dimension 1 Code" = field("Global Dimension 1 Filter"),
                                                                          "Shortcut Dimension 2 Code" = field("Global Dimension 2 Filter"),
                                                                          "Currency Code" = field("Currency Filter"),
                                                                          "Agreement No." = field("Agreement Filter")));
            Caption = 'Outstanding Orders';
            Editable = false;
            FieldClass = FlowField;
        }
        field(79; "Amt. Rcd. Not Invoiced"; Decimal)
        {
            AccessByPermission = TableData "Purch. Rcpt. Header" = R;
            AutoFormatExpression = Rec."Currency Code";
            AutoFormatType = 1;
            CalcFormula = sum("Purchase Line"."Amt. Rcd. Not Invoiced" where("Document Type" = const(Order),
                                                                              "Pay-to Vendor No." = field("No."),
                                                                              "Shortcut Dimension 1 Code" = field("Global Dimension 1 Filter"),
                                                                              "Shortcut Dimension 2 Code" = field("Global Dimension 2 Filter"),
                                                                              "Currency Code" = field("Currency Filter"),
                                                                              "Agreement No." = field("Agreement Filter")));
            Caption = 'Amt. Rcd. Not Invoiced';
            Editable = false;
            FieldClass = FlowField;
        }
        field(80; "Application Method"; Enum "Application Method")
        {
            Caption = 'Application Method';
            ToolTip = 'Specifies how to apply payments to entries for this vendor.';
        }
        field(82; "Prices Including VAT"; Boolean)
        {
            Caption = 'Prices Including VAT';
            ToolTip = 'Specifies if the Unit Price and Line Amount fields on document lines should be shown with or without VAT.';
        }
        field(84; "Fax No."; Text[30])
        {
            Caption = 'Fax No.';
            ToolTip = 'Specifies the vendor''s fax number.';
            OptimizeForTextSearch = true;
        }
        field(85; "Telex Answer Back"; Text[20])
        {
            Caption = 'Telex Answer Back';
            OptimizeForTextSearch = true;
        }
        field(86; "VAT Registration No."; Text[20])
        {
            Caption = 'VAT Registration No.';
            ToolTip = 'Specifies the vendor''s VAT registration number.';
            OptimizeForTextSearch = true;

            trigger OnValidate()
            var
                IsHandled: Boolean;
            begin
                IsHandled := false;
                OnBeforeValidateVATRegistrationNo(Rec, xRec, CurrFieldNo, IsHandled);
                if IsHandled then
                    exit;
                "VAT Registration No." := UpperCase("VAT Registration No.");
                if "VAT Registration No." <> xRec."VAT Registration No." then
                    VATRegistrationValidation();
            end;
        }
        field(88; "Gen. Bus. Posting Group"; Code[20])
        {
            Caption = 'Gen. Bus. Posting Group';
            ToolTip = 'Specifies the vendor''s trade type to link transactions made for this vendor with the appropriate general ledger account according to the general posting setup.';
            TableRelation = "Gen. Business Posting Group";

            trigger OnValidate()
            begin
                if xRec."Gen. Bus. Posting Group" <> "Gen. Bus. Posting Group" then
                    if GenBusPostingGrp.ValidateVatBusPostingGroup(GenBusPostingGrp, "Gen. Bus. Posting Group") then
                        Validate("VAT Bus. Posting Group", GenBusPostingGrp."Def. VAT Bus. Posting Group");
            end;
        }
        field(90; GLN; Code[13])
        {
            Caption = 'GLN';
            ToolTip = 'Specifies the vendor in connection with electronic document receiving.';
            Numeric = true;

            trigger OnValidate()
            var
                GLNCalculator: Codeunit "GLN Calculator";
            begin
                if GLN <> '' then
                    GLNCalculator.AssertValidCheckDigit13(GLN);
            end;
        }
        field(91; "Post Code"; Code[20])
        {
            Caption = 'Post Code';
            ToolTip = 'Specifies the postal code.';
            TableRelation = if ("Country/Region Code" = const('')) "Post Code"
            else
            if ("Country/Region Code" = filter(<> '')) "Post Code" where("Country/Region Code" = field("Country/Region Code"));
            ValidateTableRelation = false;

            trigger OnLookup()
            begin
                OnBeforeLookupPostCode(Rec, PostCode);

                PostCode.LookupPostCode(City, "Post Code", County, "Country/Region Code");

                OnAfterLookupPostCode(Rec, PostCode);
            end;

            trigger OnValidate()
            var
                IsHandled: Boolean;
            begin
                IsHandled := false;
                OnBeforeValidatePostCode(Rec, PostCode, CurrFieldNo, IsHandled);
                if not IsHandled then
                    PostCode.ValidatePostCode(City, "Post Code", County, "Country/Region Code", (CurrFieldNo <> 0) and GuiAllowed);

                OnAfterValidatePostCode(Rec, xRec);
            end;
        }
        field(92; County; Text[30])
        {
            CaptionClass = '5,1,' + "Country/Region Code";
            Caption = 'County';
            ToolTip = 'Specifies the state, province or county as a part of the address.';
            OptimizeForTextSearch = true;
        }
        field(93; "EORI Number"; Text[40])
        {
            Caption = 'EORI Number';
            ToolTip = 'Specifies the Economic Operators Registration and Identification number that is used when you exchange information with the customs authorities due to trade into or out of the European Union.';
            OptimizeForTextSearch = true;
        }
        field(97; "Debit Amount"; Decimal)
        {
            AutoFormatExpression = Rec."Currency Code";
            AutoFormatType = 1;
            BlankZero = true;
            CalcFormula = sum("Detailed Vendor Ledg. Entry"."Debit Amount" where("Vendor No." = field("No."),
                                                                                  "Entry Type" = filter(<> Application),
                                                                                  "Initial Entry Global Dim. 1" = field("Global Dimension 1 Filter"),
                                                                                  "Initial Entry Global Dim. 2" = field("Global Dimension 2 Filter"),
                                                                                  "Posting Date" = field("Date Filter"),
                                                                                  "Currency Code" = field("Currency Filter"),
                                                                                  "Agreement No." = field("Agreement Filter"),
                                                                                  "Prepmt. Diff. in TA" = const(false)));
            Caption = 'Debit Amount';
            Editable = false;
            FieldClass = FlowField;
        }
        field(98; "Credit Amount"; Decimal)
        {
            AutoFormatExpression = Rec."Currency Code";
            AutoFormatType = 1;
            BlankZero = true;
            CalcFormula = sum("Detailed Vendor Ledg. Entry"."Credit Amount" where("Vendor No." = field("No."),
                                                                                   "Entry Type" = filter(<> Application),
                                                                                   "Initial Entry Global Dim. 1" = field("Global Dimension 1 Filter"),
                                                                                   "Initial Entry Global Dim. 2" = field("Global Dimension 2 Filter"),
                                                                                   "Posting Date" = field("Date Filter"),
                                                                                   "Currency Code" = field("Currency Filter"),
                                                                                   "Agreement No." = field("Agreement Filter"),
                                                                                   "Prepmt. Diff. in TA" = const(false)));
            Caption = 'Credit Amount';
            Editable = false;
            FieldClass = FlowField;
        }
        field(99; "Debit Amount (LCY)"; Decimal)
        {
            AutoFormatType = 1;
            AutoFormatExpression = '';
            BlankZero = true;
            CalcFormula = sum("Detailed Vendor Ledg. Entry"."Debit Amount (LCY)" where("Vendor No." = field("No."),
                                                                                        "Entry Type" = filter(<> Application),
                                                                                        "Initial Entry Global Dim. 1" = field("Global Dimension 1 Filter"),
                                                                                        "Initial Entry Global Dim. 2" = field("Global Dimension 2 Filter"),
                                                                                        "Posting Date" = field("Date Filter"),
                                                                                        "Currency Code" = field("Currency Filter"),
                                                                                        "Agreement No." = field("Agreement Filter"),
                                                                                        "Prepmt. Diff. in TA" = const(false)));
            Caption = 'Debit Amount (LCY)';
            Editable = false;
            FieldClass = FlowField;
        }
        field(100; "Credit Amount (LCY)"; Decimal)
        {
            AutoFormatType = 1;
            AutoFormatExpression = '';
            BlankZero = true;
            CalcFormula = sum("Detailed Vendor Ledg. Entry"."Credit Amount (LCY)" where("Vendor No." = field("No."),
                                                                                         "Entry Type" = filter(<> Application),
                                                                                         "Initial Entry Global Dim. 1" = field("Global Dimension 1 Filter"),
                                                                                         "Initial Entry Global Dim. 2" = field("Global Dimension 2 Filter"),
                                                                                         "Posting Date" = field("Date Filter"),
                                                                                         "Currency Code" = field("Currency Filter"),
                                                                                         "Agreement No." = field("Agreement Filter"),
                                                                                         "Prepmt. Diff. in TA" = const(false)));
            Caption = 'Credit Amount (LCY)';
            Editable = false;
            FieldClass = FlowField;
        }
        field(102; "E-Mail"; Text[80])
        {
            Caption = 'Email';
            ToolTip = 'Specifies the vendor''s email address.';
            OptimizeForTextSearch = true;
            ExtendedDatatype = EMail;

            trigger OnValidate()
            var
                MailManagement: Codeunit "Mail Management";
            begin
                if "E-Mail" = '' then
                    exit;
                MailManagement.CheckValidEmailAddresses("E-Mail");
            end;
        }
        field(103; "Home Page"; Text[255])
        {
            Caption = 'Home Page';
            ToolTip = 'Specifies the vendor''s web site.';
            OptimizeForTextSearch = true;
            ExtendedDatatype = URL;
        }
        field(104; "Reminder Amounts"; Decimal)
        {
            AutoFormatExpression = Rec."Currency Code";
            AutoFormatType = 1;
            CalcFormula = - sum("Detailed Vendor Ledg. Entry".Amount where("Initial Document Type" = const(Reminder),
                                                                           "Entry Type" = const("Initial Entry"),
                                                                           "Vendor No." = field("No."),
                                                                           "Initial Entry Global Dim. 1" = field("Global Dimension 1 Filter"),
                                                                           "Initial Entry Global Dim. 2" = field("Global Dimension 2 Filter"),
                                                                           "Posting Date" = field("Date Filter"),
                                                                           "Currency Code" = field("Currency Filter"),
                                                                           "Agreement No." = field("Agreement Filter")));
            Caption = 'Reminder Amounts';
            Editable = false;
            FieldClass = FlowField;
        }
        field(105; "Reminder Amounts (LCY)"; Decimal)
        {
            AutoFormatType = 1;
            AutoFormatExpression = '';
            CalcFormula = - sum("Detailed Vendor Ledg. Entry"."Amount (LCY)" where("Initial Document Type" = const(Reminder),
                                                                                   "Entry Type" = const("Initial Entry"),
                                                                                   "Vendor No." = field("No."),
                                                                                   "Initial Entry Global Dim. 1" = field("Global Dimension 1 Filter"),
                                                                                   "Initial Entry Global Dim. 2" = field("Global Dimension 2 Filter"),
                                                                                   "Posting Date" = field("Date Filter"),
                                                                                   "Currency Code" = field("Currency Filter"),
                                                                                   "Agreement No." = field("Agreement Filter")));
            Caption = 'Reminder Amounts (LCY)';
            Editable = false;
            FieldClass = FlowField;
        }
        field(107; "No. Series"; Code[20])
        {
            Caption = 'No. Series';
            Editable = false;
            TableRelation = "No. Series";
        }
        field(108; "Tax Area Code"; Code[20])
        {
            Caption = 'Tax Area Code';
            ToolTip = 'Specifies a tax area code for the company.';
            TableRelation = "Tax Area";
        }
        field(109; "Tax Liable"; Boolean)
        {
            Caption = 'Tax Liable';
            ToolTip = 'Specifies if the customer is liable for sales tax.';
        }
        field(110; "VAT Bus. Posting Group"; Code[20])
        {
            Caption = 'VAT Bus. Posting Group';
            ToolTip = 'Specifies the VAT specification of the involved customer or vendor to link transactions made for this record with the appropriate general ledger account according to the VAT posting setup.';
            TableRelation = "VAT Business Posting Group";
        }
        field(111; "Currency Filter"; Code[10])
        {
            Caption = 'Currency Filter';
            FieldClass = FlowFilter;
            TableRelation = Currency;
        }
        field(113; "Outstanding Orders (LCY)"; Decimal)
        {
            AccessByPermission = TableData "Purch. Rcpt. Header" = R;
            AutoFormatType = 1;
            AutoFormatExpression = '';
            CalcFormula = sum("Purchase Line"."Outstanding Amount (LCY)" where("Document Type" = const(Order),
                                                                                "Pay-to Vendor No." = field("No."),
                                                                                "Shortcut Dimension 1 Code" = field("Global Dimension 1 Filter"),
                                                                                "Shortcut Dimension 2 Code" = field("Global Dimension 2 Filter"),
                                                                                "Currency Code" = field("Currency Filter"),
                                                                                "Agreement No." = field("Agreement Filter")));
            Caption = 'Outstanding Orders (LCY)';
            Editable = false;
            FieldClass = FlowField;
        }
        field(114; "Amt. Rcd. Not Invoiced (LCY)"; Decimal)
        {
            AccessByPermission = TableData "Purch. Rcpt. Header" = R;
            AutoFormatType = 1;
            AutoFormatExpression = '';
            CalcFormula = sum("Purchase Line"."Amt. Rcd. Not Invoiced (LCY)" where("Document Type" = const(Order),
                                                                                    "Pay-to Vendor No." = field("No."),
                                                                                    "Shortcut Dimension 1 Code" = field("Global Dimension 1 Filter"),
                                                                                    "Shortcut Dimension 2 Code" = field("Global Dimension 2 Filter"),
                                                                                    "Currency Code" = field("Currency Filter"),
                                                                                    "Agreement No." = field("Agreement Filter")));
            Caption = 'Amt. Rcd. Not Invoiced (LCY)';
            Editable = false;
            FieldClass = FlowField;
        }
        field(116; "Block Payment Tolerance"; Boolean)
        {
            Caption = 'Block Payment Tolerance';
            ToolTip = 'Specifies if the vendor allows payment tolerance.';
        }
        field(117; "Pmt. Disc. Tolerance (LCY)"; Decimal)
        {
            AutoFormatType = 1;
            AutoFormatExpression = '';
            CalcFormula = sum("Detailed Vendor Ledg. Entry"."Amount (LCY)" where("Vendor No." = field("No."),
                                                                                  "Entry Type" = filter("Payment Discount Tolerance" | "Payment Discount Tolerance (VAT Adjustment)" | "Payment Discount Tolerance (VAT Excl.)"),
                                                                                  "Initial Entry Global Dim. 1" = field("Global Dimension 1 Filter"),
                                                                                  "Initial Entry Global Dim. 2" = field("Global Dimension 2 Filter"),
                                                                                  "Posting Date" = field("Date Filter"),
                                                                                  "Currency Code" = field("Currency Filter"),
                                                                                  "Agreement No." = field("Agreement Filter")));
            Caption = 'Pmt. Disc. Tolerance (LCY)';
            Editable = false;
            FieldClass = FlowField;
        }
        field(118; "Pmt. Tolerance (LCY)"; Decimal)
        {
            AutoFormatType = 1;
            AutoFormatExpression = '';
            CalcFormula = sum("Detailed Vendor Ledg. Entry"."Amount (LCY)" where("Vendor No." = field("No."),
                                                                                  "Entry Type" = filter("Payment Tolerance" | "Payment Tolerance (VAT Adjustment)" | "Payment Tolerance (VAT Excl.)"),
                                                                                  "Initial Entry Global Dim. 1" = field("Global Dimension 1 Filter"),
                                                                                  "Initial Entry Global Dim. 2" = field("Global Dimension 2 Filter"),
                                                                                  "Posting Date" = field("Date Filter"),
                                                                                  "Currency Code" = field("Currency Filter"),
                                                                                  "Agreement No." = field("Agreement Filter")));
            Caption = 'Pmt. Tolerance (LCY)';
            Editable = false;
            FieldClass = FlowField;
        }
        field(119; "IC Partner Code"; Code[20])
        {
            Caption = 'IC Partner Code';
            ToolTip = 'Specifies the vendor''s intercompany partner code.';
            TableRelation = "IC Partner";

            trigger OnValidate()
            var
                VendLedgEntry: Record "Vendor Ledger Entry";
                AccountingPeriod: Record "Accounting Period";
                ICPartner: Record "IC Partner";
                ConfirmManagement: Codeunit "Confirm Management";
            begin
                if xRec."IC Partner Code" <> "IC Partner Code" then begin
                    if not VendLedgEntry.SetCurrentKey("Vendor No.", Open) then
                        VendLedgEntry.SetCurrentKey("Vendor No.");
                    VendLedgEntry.SetRange("Vendor No.", "No.");
                    VendLedgEntry.SetRange(Open, true);
                    if VendLedgEntry.FindLast() then
                        Error(Text010, FieldCaption("IC Partner Code"), TableCaption);

                    VendLedgEntry.Reset();
                    VendLedgEntry.SetCurrentKey("Vendor No.", "Posting Date");
                    VendLedgEntry.SetRange("Vendor No.", "No.");
                    AccountingPeriod.SetRange(Closed, false);
                    if AccountingPeriod.FindFirst() then begin
                        VendLedgEntry.SetFilter("Posting Date", '>=%1', AccountingPeriod."Starting Date");
                        if VendLedgEntry.FindFirst() then
                            if not ConfirmManagement.GetResponseOrDefault(StrSubstNo(Text009, TableCaption), true) then
                                "IC Partner Code" := xRec."IC Partner Code";
                    end;
                end;

                if "IC Partner Code" <> '' then begin
                    ICPartner.Get("IC Partner Code");
                    if (ICPartner."Vendor No." <> '') and (ICPartner."Vendor No." <> "No.") then
                        Error(Text008, FieldCaption("IC Partner Code"), "IC Partner Code", TableCaption(), ICPartner."Vendor No.");
                    ICPartner."Vendor No." := "No.";
                    ICPartner.Modify();
                end;

                if (xRec."IC Partner Code" <> "IC Partner Code") and ICPartner.Get(xRec."IC Partner Code") then begin
                    ICPartner."Vendor No." := '';
                    ICPartner.Modify();
                end;
            end;
        }
        field(120; Refunds; Decimal)
        {
            AutoFormatType = 1;
            AutoFormatExpression = Rec."Currency Code";
            CalcFormula = - sum("Detailed Vendor Ledg. Entry".Amount where("Initial Document Type" = const(Refund),
                                                                           "Entry Type" = const("Initial Entry"),
                                                                           "Vendor No." = field("No."),
                                                                           "Initial Entry Global Dim. 1" = field("Global Dimension 1 Filter"),
                                                                           "Initial Entry Global Dim. 2" = field("Global Dimension 2 Filter"),
                                                                           "Posting Date" = field("Date Filter"),
                                                                           "Currency Code" = field("Currency Filter"),
                                                                           "Agreement No." = field("Agreement Filter")));
            Caption = 'Refunds';
            FieldClass = FlowField;
        }
        field(121; "Refunds (LCY)"; Decimal)
        {
            AutoFormatType = 1;
            AutoFormatExpression = '';
            CalcFormula = - sum("Detailed Vendor Ledg. Entry"."Amount (LCY)" where("Initial Document Type" = const(Refund),
                                                                                   "Entry Type" = const("Initial Entry"),
                                                                                   "Vendor No." = field("No."),
                                                                                   "Initial Entry Global Dim. 1" = field("Global Dimension 1 Filter"),
                                                                                   "Initial Entry Global Dim. 2" = field("Global Dimension 2 Filter"),
                                                                                   "Posting Date" = field("Date Filter"),
                                                                                   "Currency Code" = field("Currency Filter"),
                                                                                   "Agreement No." = field("Agreement Filter")));
            Caption = 'Refunds (LCY)';
            FieldClass = FlowField;
        }
        field(122; "Other Amounts"; Decimal)
        {
            AutoFormatType = 1;
            AutoFormatExpression = Rec."Currency Code";
            CalcFormula = - sum("Detailed Vendor Ledg. Entry".Amount where("Initial Document Type" = const(" "),
                                                                           "Entry Type" = const("Initial Entry"),
                                                                           "Vendor No." = field("No."),
                                                                           "Initial Entry Global Dim. 1" = field("Global Dimension 1 Filter"),
                                                                           "Initial Entry Global Dim. 2" = field("Global Dimension 2 Filter"),
                                                                           "Posting Date" = field("Date Filter"),
                                                                           "Currency Code" = field("Currency Filter"),
                                                                           "Agreement No." = field("Agreement Filter")));
            Caption = 'Other Amounts';
            FieldClass = FlowField;
        }
        field(123; "Other Amounts (LCY)"; Decimal)
        {
            AutoFormatType = 1;
            AutoFormatExpression = '';
            CalcFormula = - sum("Detailed Vendor Ledg. Entry"."Amount (LCY)" where("Initial Document Type" = const(" "),
                                                                                   "Entry Type" = const("Initial Entry"),
                                                                                   "Vendor No." = field("No."),
                                                                                   "Initial Entry Global Dim. 1" = field("Global Dimension 1 Filter"),
                                                                                   "Initial Entry Global Dim. 2" = field("Global Dimension 2 Filter"),
                                                                                   "Posting Date" = field("Date Filter"),
                                                                                   "Currency Code" = field("Currency Filter"),
                                                                                   "Agreement No." = field("Agreement Filter")));
            Caption = 'Other Amounts (LCY)';
            FieldClass = FlowField;
        }
        field(124; "Prepayment %"; Decimal)
        {
            AutoFormatType = 0;
            Caption = 'Prepayment %';
            ToolTip = 'Specifies a prepayment percentage that applies to all orders for this vendor, regardless of the items or services on the order lines.';
            DecimalPlaces = 0 : 5;
            MaxValue = 100;
            MinValue = 0;
        }
        field(125; "Outstanding Invoices"; Decimal)
        {
            AccessByPermission = TableData "Purch. Rcpt. Header" = R;
            AutoFormatExpression = Rec."Currency Code";
            AutoFormatType = 1;
            CalcFormula = sum("Purchase Line"."Outstanding Amount" where("Document Type" = const(Invoice),
                                                                          "Pay-to Vendor No." = field("No."),
                                                                          "Shortcut Dimension 1 Code" = field("Global Dimension 1 Filter"),
                                                                          "Shortcut Dimension 2 Code" = field("Global Dimension 2 Filter"),
                                                                          "Currency Code" = field("Currency Filter"),
                                                                          "Agreement No." = field("Agreement Filter")));
            Caption = 'Outstanding Invoices';
            Editable = false;
            FieldClass = FlowField;
        }
        field(126; "Outstanding Invoices (LCY)"; Decimal)
        {
            AccessByPermission = TableData "Purch. Rcpt. Header" = R;
            AutoFormatType = 1;
            AutoFormatExpression = '';
            CalcFormula = sum("Purchase Line"."Outstanding Amount (LCY)" where("Document Type" = const(Invoice),
                                                                                "Pay-to Vendor No." = field("No."),
                                                                                "Shortcut Dimension 1 Code" = field("Global Dimension 1 Filter"),
                                                                                "Shortcut Dimension 2 Code" = field("Global Dimension 2 Filter"),
                                                                                "Currency Code" = field("Currency Filter"),
                                                                                "Agreement No." = field("Agreement Filter")));
            Caption = 'Outstanding Invoices (LCY)';
            Editable = false;
            FieldClass = FlowField;
        }
        field(130; "Pay-to No. Of Archived Doc."; Integer)
        {
            CalcFormula = count("Purchase Header Archive" where("Document Type" = const(Order),
                                                                 "Pay-to Vendor No." = field("No.")));
            Caption = 'Pay-to No. Of Archived Doc.';
            FieldClass = FlowField;
        }
        field(131; "Buy-from No. Of Archived Doc."; Integer)
        {
            CalcFormula = count("Purchase Header Archive" where("Document Type" = const(Order),
                                                                 "Buy-from Vendor No." = field("No.")));
            Caption = 'Buy-from No. Of Archived Doc.';
            FieldClass = FlowField;
        }
        field(132; "Partner Type"; Enum "Partner Type")
        {
            Caption = 'Partner Type';
            ToolTip = 'Specifies if the vendor is a person or a company.';
        }
        field(133; "Intrastat Partner Type"; Enum "Partner Type")
        {
            Caption = 'Intrastat Partner Type';
            ToolTip = 'Specifies for Intrastat reporting if the vendor is a person or a company.';
        }
        field(134; "Exclude from Pmt. Practices"; Boolean)
        {
            Caption = 'Exclude from Payment Practices';
            ToolTip = 'Specifies that the vendor must be excluded from Payment Practices calculations.';
        }
        field(135; "Company Size Code"; Code[20])
        {
            Caption = 'Company Size Code';
            ToolTip = 'Specifies the size of the vendor''s company.';
            TableRelation = "Company Size";
        }
        field(140; Image; Media)
        {
            Caption = 'Image';
            ToolTip = 'Specifies the picture of the vendor, for example, a logo.';
            ExtendedDatatype = Person;
        }
        field(150; "Privacy Blocked"; Boolean)
        {
            Caption = 'Privacy Blocked';
            ToolTip = 'Specifies whether to limit access to data for the data subject during daily operations. This is useful, for example, when protecting data from changes while it is under privacy review.';

            trigger OnValidate()
            begin
                if "Privacy Blocked" then
                    Blocked := Blocked::All
                else
                    Blocked := Blocked::" ";
            end;
        }
        field(160; "Disable Search by Name"; Boolean)
        {
            Caption = 'Disable Search by Name';
            ToolTip = 'Specifies that you can change the vendor name on open purchase documents. The change applies only to the documents.';
            DataClassification = SystemMetadata;
        }
        field(170; "Creditor No."; Code[20])
        {
            Caption = 'Creditor No.';
            ToolTip = 'Specifies the number of the vendor.';
        }
        field(175; "Allow Multiple Posting Groups"; Boolean)
        {
            Caption = 'Allow Multiple Posting Groups';
            ToolTip = 'Specifies if multiple posting groups can be used for posting business transactions for this vendor.';
            DataClassification = SystemMetadata;
        }
        field(180; "Self-Billing Agreement"; Boolean)
        {
            Caption = 'Self-Billing Agreement';
            ToolTip = 'Specifies the value of the Self-Billing Agreement field.';

            trigger OnValidate()
            begin
                if not Rec."Self-Billing Agreement" then
                    Rec.TestField("Self-Billing Invoice Nos.", '');
            end;
        }
        field(181; "Self-Billing Invoice Nos."; Code[20])
        {
            Caption = 'Self-Billing Invoice Nos.';
            ToolTip = 'Specifies the number series that is used to assign numbers to self-billed purchase invoices for this vendor. If it is empty, the number series from the Posted Self-Billing Inv. Nos. field in Purchases & Payables Setup is used.';
            TableRelation = "No. Series";
        }
        field(288; "Preferred Bank Account Code"; Code[20])
        {
            Caption = 'Preferred Bank Account Code';
            ToolTip = 'Specifies the vendor bank account that will be used by default on payment journal lines for export to a payment bank file.';
            TableRelation = "Vendor Bank Account".Code where("Vendor No." = field("No."));
        }
#if not CLEANSCHEMA26
        field(720; "Coupled to CRM"; Boolean)
        {
            Caption = 'Coupled to Dataverse';
            Editable = false;
            ObsoleteReason = 'Replaced by flow field Coupled to Dataverse';
            ObsoleteState = Removed;
            ObsoleteTag = '26.0';
        }
#endif
        field(721; "Coupled to Dataverse"; Boolean)
        {
            FieldClass = FlowField;
            Caption = 'Coupled to Dataverse';
            ToolTip = 'Specifies that the vendor is coupled to an account in Dataverse.';
            Editable = false;
            CalcFormula = exist("CRM Integration Record" where("Integration ID" = field(SystemId), "Table ID" = const(Database::Vendor)));
        }
        field(840; "Cash Flow Payment Terms Code"; Code[10])
        {
            Caption = 'Cash Flow Payment Terms Code';
            ToolTip = 'Specifies a payment term that will be used for calculating cash flow.';
            TableRelation = "Payment Terms";
        }
        field(5049; "Primary Contact No."; Code[20])
        {
            Caption = 'Primary Contact No.';
            ToolTip = 'Specifies the primary contact number for the vendor.';
            TableRelation = Contact;

            trigger OnLookup()
            var
                Cont: Record Contact;
                ContBusRel: Record "Contact Business Relation";
                TempVend: Record Vendor temporary;
            begin
                Cont.FilterGroup(2);
                ContBusRel.SetCurrentKey("Link to Table", "No.");
                ContBusRel.SetRange("Link to Table", ContBusRel."Link to Table"::Vendor);
                ContBusRel.SetRange("No.", "No.");
                if ContBusRel.FindFirst() then
                    Cont.SetRange("Company No.", ContBusRel."Contact No.")
                else
                    Cont.SetRange("No.", '');

                if "Primary Contact No." <> '' then
                    if Cont.Get("Primary Contact No.") then;
                if PAGE.RunModal(0, Cont) = ACTION::LookupOK then begin
                    TempVend.Copy(Rec);
                    Find();
                    TransferFields(TempVend, false);
                    Validate("Primary Contact No.", Cont."No.");
                end;
            end;

            trigger OnValidate()
            var
                Cont: Record Contact;
                ContBusRel: Record "Contact Business Relation";
            begin
                Contact := '';
                if "Primary Contact No." <> '' then begin
                    Cont.Get("Primary Contact No.");

                    ContBusRel.FindOrRestoreContactBusinessRelation(Cont, Rec, ContBusRel."Link to Table"::Vendor);

                    if Cont."Company No." <> ContBusRel."Contact No." then
                        Error(Text004, Cont."No.", Cont.Name, "No.", Name);

                    if Cont.Type = Cont.Type::Person then begin
                        Contact := Cont.Name;
                        exit;
                    end;

                    if Cont."Phone No." <> '' then begin
                        "Phone No." := Cont."Phone No.";
                        UpdateMyVendor(FieldNo("Phone No."));
                    end;
                    if Cont."E-Mail" <> '' then
                        "E-Mail" := Cont."E-Mail";
                end;
            end;
        }
        field(5061; "Mobile Phone No."; Text[30])
        {
            Caption = 'Mobile Phone No.';
            ToolTip = 'Specifies the vendor''s mobile telephone number.';
            OptimizeForTextSearch = true;
            ExtendedDatatype = PhoneNo;

            trigger OnValidate()
            var
                Char: DotNet Char;
                i: Integer;
            begin
                for i := 1 to StrLen("Mobile Phone No.") do
                    if Char.IsLetter("Mobile Phone No."[i]) then
                        FieldError("Mobile Phone No.", PhoneNoCannotContainLettersErr);
            end;
        }

        field(5700; "Responsibility Center"; Code[10])
        {
            Caption = 'Responsibility Center';
            ToolTip = 'Specifies the code of the responsibility center, such as a distribution hub, that is associated with the involved user, company, customer, or vendor.';
            TableRelation = "Responsibility Center";
        }
        field(5701; "Location Code"; Code[10])
        {
            Caption = 'Location Code';
            ToolTip = 'Specifies the warehouse location where items from the vendor must be received by default.';
            TableRelation = Location where("Use As In-Transit" = const(false));
        }
        field(5790; "Lead Time Calculation"; DateFormula)
        {
            AccessByPermission = TableData "Purch. Rcpt. Header" = R;
            Caption = 'Lead Time Calculation';
            ToolTip = 'Specifies a date formula for the amount of time it takes to replenish the item.';

            trigger OnValidate()
            begin
                LeadTimeMgt.CheckLeadTimeIsNotNegative("Lead Time Calculation");
            end;
        }
        field(7000; "Price Calculation Method"; Enum "Price Calculation Method")
        {
            Caption = 'Price Calculation Method';
            ToolTip = 'Specifies the default price calculation method.';

            trigger OnValidate()
            var
                PriceCalculationMgt: Codeunit "Price Calculation Mgt.";
                PriceType: Enum "Price Type";
            begin
                if "Price Calculation Method" <> "Price Calculation Method"::" " then
                    PriceCalculationMgt.VerifyMethodImplemented("Price Calculation Method", PriceType::Purchase);
            end;
        }
        field(7177; "No. of Pstd. Receipts"; Integer)
        {
            CalcFormula = count("Purch. Rcpt. Header" where("Buy-from Vendor No." = field("No.")));
            Caption = 'No. of Pstd. Receipts';
            ToolTip = 'Specifies the number of posted purchase receipts that exist for the vendor.';
            Editable = false;
            FieldClass = FlowField;
        }
        field(7178; "No. of Pstd. Invoices"; Integer)
        {
            CalcFormula = count("Purch. Inv. Header" where("Buy-from Vendor No." = field("No.")));
            Caption = 'No. of Pstd. Invoices';
            ToolTip = 'Specifies the number of posted purchase invoices that exist for the vendor.';
            Editable = false;
            FieldClass = FlowField;
        }
        field(7179; "No. of Pstd. Return Shipments"; Integer)
        {
            CalcFormula = count("Return Shipment Header" where("Buy-from Vendor No." = field("No.")));
            Caption = 'No. of Pstd. Return Shipments';
            ToolTip = 'Specifies the number of posted return shipments that exist for the vendor.';
            Editable = false;
            FieldClass = FlowField;
        }
        field(7180; "No. of Pstd. Credit Memos"; Integer)
        {
            CalcFormula = count("Purch. Cr. Memo Hdr." where("Buy-from Vendor No." = field("No.")));
            Caption = 'No. of Pstd. Credit Memos';
            ToolTip = 'Specifies the number of posted purchase credit memos that exist for the vendor.';
            Editable = false;
            FieldClass = FlowField;
        }
        field(7181; "Pay-to No. of Orders"; Integer)
        {
            AccessByPermission = TableData "Purch. Rcpt. Header" = R;
            CalcFormula = count("Purchase Header" where("Document Type" = const(Order),
                                                         "Pay-to Vendor No." = field("No.")));
            Caption = 'Pay-to No. of Orders';
            ToolTip = 'Specifies the number of posted orders that exist for the customer.';
            Editable = false;
            FieldClass = FlowField;
        }
        field(7182; "Pay-to No. of Invoices"; Integer)
        {
            CalcFormula = count("Purchase Header" where("Document Type" = const(Invoice),
                                                         "Pay-to Vendor No." = field("No.")));
            Caption = 'Pay-to No. of Invoices';
            ToolTip = 'Specifies the amount that relates to invoices.';
            Editable = false;
            FieldClass = FlowField;
        }
        field(7183; "Pay-to No. of Return Orders"; Integer)
        {
            AccessByPermission = TableData "Return Shipment Header" = R;
            CalcFormula = count("Purchase Header" where("Document Type" = const("Return Order"),
                                                         "Pay-to Vendor No." = field("No.")));
            Caption = 'Pay-to No. of Return Orders';
            ToolTip = 'Specifies how many return orders have been registered for the customer when the customer acts as the pay-to customer.';
            Editable = false;
            FieldClass = FlowField;
        }
        field(7184; "Pay-to No. of Credit Memos"; Integer)
        {
            CalcFormula = count("Purchase Header" where("Document Type" = const("Credit Memo"),
                                                         "Pay-to Vendor No." = field("No.")));
            Caption = 'Pay-to No. of Credit Memos';
            ToolTip = 'Specifies the amount that relates to credit memos.';
            Editable = false;
            FieldClass = FlowField;
        }
        field(7185; "Pay-to No. of Pstd. Receipts"; Integer)
        {
            CalcFormula = count("Purch. Rcpt. Header" where("Pay-to Vendor No." = field("No.")));
            Caption = 'Pay-to No. of Pstd. Receipts';
            ToolTip = 'Specifies the number of posted receipts that exist for the vendor.';
            Editable = false;
            FieldClass = FlowField;
        }
        field(7186; "Pay-to No. of Pstd. Invoices"; Integer)
        {
            CalcFormula = count("Purch. Inv. Header" where("Pay-to Vendor No." = field("No.")));
            Caption = 'Pay-to No. of Pstd. Invoices';
            ToolTip = 'Specifies the amount that relates to posted invoices.';
            Editable = false;
            FieldClass = FlowField;
        }
        field(7187; "Pay-to No. of Pstd. Return S."; Integer)
        {
            CalcFormula = count("Return Shipment Header" where("Pay-to Vendor No." = field("No.")));
            Caption = 'Pay-to No. of Pstd. Return S.';
            ToolTip = 'Specifies the number of posted return shipments that exist for the vendor.';
            Editable = false;
            FieldClass = FlowField;
        }
        field(7188; "Pay-to No. of Pstd. Cr. Memos"; Integer)
        {
            CalcFormula = count("Purch. Cr. Memo Hdr." where("Pay-to Vendor No." = field("No.")));
            Caption = 'Pay-to No. of Pstd. Cr. Memos';
            ToolTip = 'Specifies the amount that relates to credit memos.';
            Editable = false;
            FieldClass = FlowField;
        }
        field(7189; "No. of Quotes"; Integer)
        {
            CalcFormula = count("Purchase Header" where("Document Type" = const(Quote),
                                                         "Buy-from Vendor No." = field("No.")));
            Caption = 'No. of Quotes';
            ToolTip = 'Specifies the number of purchase quotes that exist for the vendor.';
            Editable = false;
            FieldClass = FlowField;
        }
        field(7190; "No. of Blanket Orders"; Integer)
        {
            AccessByPermission = TableData "Purch. Rcpt. Header" = R;
            CalcFormula = count("Purchase Header" where("Document Type" = const("Blanket Order"),
                                                         "Buy-from Vendor No." = field("No.")));
            Caption = 'No. of Blanket Orders';
            ToolTip = 'Specifies the number of purchase blanket orders that exist for the vendor.';
            Editable = false;
            FieldClass = FlowField;
        }
        field(7191; "No. of Orders"; Integer)
        {
            AccessByPermission = TableData "Purch. Rcpt. Header" = R;
            CalcFormula = count("Purchase Header" where("Document Type" = const(Order),
                                                         "Buy-from Vendor No." = field("No.")));
            Caption = 'No. of Orders';
            ToolTip = 'Specifies the number of purchase orders that exist for the vendor.';
            FieldClass = FlowField;
        }
        field(7192; "No. of Invoices"; Integer)
        {
            CalcFormula = count("Purchase Header" where("Document Type" = const(Invoice),
                                                         "Buy-from Vendor No." = field("No.")));
            Caption = 'No. of Invoices';
            ToolTip = 'Specifies the number of unposted purchase invoices that exist for the vendor.';
            Editable = false;
            FieldClass = FlowField;
        }
        field(7193; "No. of Return Orders"; Integer)
        {
            AccessByPermission = TableData "Return Shipment Header" = R;
            CalcFormula = count("Purchase Header" where("Document Type" = const("Return Order"),
                                                         "Buy-from Vendor No." = field("No.")));
            Caption = 'No. of Return Orders';
            ToolTip = 'Specifies the number of purchase return orders that exist for the vendor.';
            Editable = false;
            FieldClass = FlowField;
        }
        field(7194; "No. of Credit Memos"; Integer)
        {
            CalcFormula = count("Purchase Header" where("Document Type" = const("Credit Memo"),
                                                         "Buy-from Vendor No." = field("No.")));
            Caption = 'No. of Credit Memos';
            ToolTip = 'Specifies the number of unposted purchase credit memos that exist for the vendor.';
            Editable = false;
            FieldClass = FlowField;
        }
        field(7195; "No. of Order Addresses"; Integer)
        {
            CalcFormula = count("Order Address" where("Vendor No." = field("No.")));
            Caption = 'No. of Order Addresses';
            Editable = false;
            FieldClass = FlowField;
        }
        field(7196; "Pay-to No. of Quotes"; Integer)
        {
            CalcFormula = count("Purchase Header" where("Document Type" = const(Quote),
                                                         "Pay-to Vendor No." = field("No.")));
            Caption = 'Pay-to No. of Quotes';
            ToolTip = 'Specifies the number of quotes that exist for the vendor.';
            Editable = false;
            FieldClass = FlowField;
        }
        field(7197; "Pay-to No. of Blanket Orders"; Integer)
        {
            AccessByPermission = TableData "Purch. Rcpt. Header" = R;
            CalcFormula = count("Purchase Header" where("Document Type" = const("Blanket Order"),
                                                         "Pay-to Vendor No." = field("No.")));
            Caption = 'Pay-to No. of Blanket Orders';
            ToolTip = 'Specifies the number of blanket orders.';
            FieldClass = FlowField;
        }
        field(7198; "No. of Incoming Documents"; Integer)
        {
            CalcFormula = count("Incoming Document" where("Vendor No." = field("No.")));
            Caption = 'No. of Incoming Documents';
            ToolTip = 'Specifies incoming documents, such as vendor invoices in PDF or as image files, that you can manually or automatically convert to document records, such as purchase invoices. The external files that represent incoming documents can be attached at any process stage, including to posted documents and to the resulting vendor, customer, and general ledger entries.';
            Editable = false;
            FieldClass = FlowField;
        }
        field(7600; "Base Calendar Code"; Code[10])
        {
            Caption = 'Base Calendar Code';
            ToolTip = 'Specifies a customizable calendar for delivery planning that holds the vendor''s working days and holidays.';
            TableRelation = "Base Calendar";
        }
        field(7601; "Document Sending Profile"; Code[20])
        {
            Caption = 'Document Sending Profile';
            ToolTip = 'Specifies the preferred method of sending documents to this vendor, so that you do not have to select a sending option every time that you post and send a document to the vendor. Documents to this vendor will be sent using the specified sending profile and will override the default document sending profile.';
            TableRelation = "Document Sending Profile".Code;
        }
        field(7602; "Validate EU Vat Reg. No."; Boolean)
        {
            Caption = 'Validate EU VAT Reg. No.';
        }
        field(7603; "Copy Buy-from Add. to Qte From"; Enum "Contact Type")
        {
            AccessByPermission = TableData Contact = R;
            Caption = 'Copy Buy-from Addr. to Qte From';
            ToolTip = 'Specifies which vendor address is inserted on purchase quotes that you create for the vendor.';
        }
        field(8001; "Currency Id"; Guid)
        {
            Caption = 'Currency Id';
            TableRelation = Currency.SystemId;

            trigger OnValidate()
            begin
                UpdateCurrencyCode();
            end;
        }
        field(8002; "Payment Terms Id"; Guid)
        {
            Caption = 'Payment Terms Id';
            TableRelation = "Payment Terms".SystemId;

            trigger OnValidate()
            begin
                UpdatePaymentTermsCode();
            end;
        }
        field(8003; "Payment Method Id"; Guid)
        {
            Caption = 'Payment Method Id';
            TableRelation = "Payment Method".SystemId;

            trigger OnValidate()
            begin
                UpdatePaymentMethodCode();
            end;
        }
        field(8510; "Over-Receipt Code"; Code[20])
        {
            Caption = 'Over-Receipt Code';
            ToolTip = 'Specifies the policy that will be used for the vendor if more items than ordered are received.';
            TableRelation = "Over-Receipt Code";
        }
        field(8551; "Receipt on Invoice Policy"; Enum "Receipt on Invoice Policy")
        {
            Caption = 'Receipt on Invoice Policy';
            ToolTip = 'Specifies whether receipt on invoice is enabled automatically for new purchase orders from this vendor.';
        }
        field(12400; "Default Bank Code"; Code[20])
        {
            Caption = 'Default Bank Code';
            TableRelation = "Vendor Bank Account".Code where("Vendor No." = field("No."));
        }
        field(12401; "OKPO Code"; Code[10])
        {
            Caption = 'OKPO Code';
        }
        field(12402; "OKONX Code"; Code[10])
        {
            Caption = 'OKONX Code';
        }
        field(12403; "Customer No."; Code[20])
        {
            Caption = 'Customer No.';
            TableRelation = Customer;

            trigger OnValidate()
            begin
                if Cust.Get(xRec."Customer No.") then begin
                    Cust."Vendor No." := "No.";
                    Cust.Modify();
                end;
                if Cust.Get("Customer No.") then begin
                    Cust."Vendor No." := "No.";
                    Cust.Modify();
                end;
            end;
        }
#pragma warning disable AL0685 // Accepted: changing the field length is a breaking schema change
        field(12404; "Customer Name"; Text[50])
#pragma warning restore AL0685
        {
            CalcFormula = lookup(Customer.Name where("No." = field("Customer No.")));
            Caption = 'Customer Name';
            Editable = false;
            FieldClass = FlowField;
        }
        field(12405; "Employee No."; Code[20])
        {
            Caption = 'Employee No.';
            TableRelation = Employee;

            trigger OnValidate()
            var
                VendLedgerEntry: Record "Vendor Ledger Entry";
            begin
                TestField("Vendor Type", "Vendor Type"::"Resp. Employee");

                if "Employee No." <> xRec."Employee No." then begin
                    VendLedgerEntry.SetCurrentKey("Vendor No.");
                    VendLedgerEntry.SetRange("Vendor No.", "No.");
                    if not VendLedgerEntry.IsEmpty() then
                        Error(Text012, FieldCaption("Employee No."));
                end;
            end;
        }
        field(12406; "Tax Authority Code"; Code[8])
        {
            Caption = 'Tax Authority Code';
        }
        field(12409; "Full Name"; Text[250])
        {
            Caption = 'Full Name';
            OptimizeForTextSearch = true;
        }
        field(12410; "VAT Agent"; Boolean)
        {
            Caption = 'VAT Agent';
        }
        field(12411; "VAT Agent Prod. Posting Group"; Code[20])
        {
            Caption = 'VAT Agent Prod. Posting Group';
            TableRelation = "VAT Product Posting Group";
        }
        field(12412; "VAT Payment Source Type"; Option)
        {
            Caption = 'VAT Payment Source Type';
            OptionCaption = 'Vendor Funds,Internal Funds';
            OptionMembers = "Vendor Funds","Internal Funds";
        }
        field(12413; "VAT Agent Type"; Option)
        {
            Caption = 'VAT Agent Type';
            OptionCaption = ' ,Non-resident,State Authority';
            OptionMembers = " ","Non-resident","State Authority";
        }
        field(12414; "Tax Authority No."; Code[20])
        {
            Caption = 'Tax Authority No.';
            TableRelation = Vendor where("Vendor Type" = const("Tax Authority"));
        }
        field(12425; "G/L Account Filter"; Code[20])
        {
            Caption = 'G/L Account Filter';
            FieldClass = FlowFilter;
            TableRelation = "G/L Account";
        }
        field(12426; "G/L Starting Date Filter"; Date)
        {
            Caption = 'G/L Starting Date Filter';
            FieldClass = FlowFilter;
        }
        field(12427; "G/L Starting Balance"; Decimal)
        {
            AutoFormatType = 1;
            AutoFormatExpression = '';
            CalcFormula = sum("G/L Entry".Amount where("Source Type" = const(Vendor),
                                                        "Source No." = field("No."),
                                                        "G/L Account No." = field("G/L Account Filter"),
                                                        "Global Dimension 1 Code" = field("Global Dimension 1 Filter"),
                                                        "Global Dimension 2 Code" = field("Global Dimension 2 Filter"),
                                                        "Agreement No." = field("Agreement Filter"),
                                                        "Posting Date" = field(upperlimit("G/L Starting Date Filter"))));
            Caption = 'G/L Starting Balance';
            Editable = false;
            FieldClass = FlowField;
        }
        field(12428; "G/L Net Change"; Decimal)
        {
            AutoFormatType = 1;
            AutoFormatExpression = '';
            CalcFormula = sum("G/L Entry".Amount where("Source Type" = const(Vendor),
                                                        "Source No." = field("No."),
                                                        "G/L Account No." = field("G/L Account Filter"),
                                                        "Global Dimension 1 Code" = field("Global Dimension 1 Filter"),
                                                        "Global Dimension 2 Code" = field("Global Dimension 2 Filter"),
                                                        "Agreement No." = field("Agreement Filter"),
                                                        "Posting Date" = field("Date Filter")));
            Caption = 'G/L Net Change';
            Editable = false;
            FieldClass = FlowField;
        }
        field(12429; "G/L Debit Amount"; Decimal)
        {
            AutoFormatType = 1;
            AutoFormatExpression = '';
            CalcFormula = sum("G/L Entry"."Debit Amount" where("Source Type" = const(Vendor),
                                                                "Source No." = field("No."),
                                                                "G/L Account No." = field("G/L Account Filter"),
                                                                "Global Dimension 1 Code" = field("Global Dimension 1 Filter"),
                                                                "Global Dimension 2 Code" = field("Global Dimension 2 Filter"),
                                                                "Agreement No." = field("Agreement Filter"),
                                                                "Posting Date" = field("Date Filter")));
            Caption = 'G/L Debit Amount';
            Editable = false;
            FieldClass = FlowField;
        }
        field(12430; "G/L Credit Amount"; Decimal)
        {
            AutoFormatType = 1;
            AutoFormatExpression = '';
            CalcFormula = sum("G/L Entry"."Credit Amount" where("Source Type" = const(Vendor),
                                                                 "Source No." = field("No."),
                                                                 "G/L Account No." = field("G/L Account Filter"),
                                                                 "Global Dimension 1 Code" = field("Global Dimension 1 Filter"),
                                                                 "Global Dimension 2 Code" = field("Global Dimension 2 Filter"),
                                                                 "Agreement No." = field("Agreement Filter"),
                                                                 "Posting Date" = field("Date Filter")));
            Caption = 'G/L Credit Amount';
            Editable = false;
            FieldClass = FlowField;
        }
        field(12431; "G/L Balance to Date"; Decimal)
        {
            AutoFormatType = 1;
            AutoFormatExpression = '';
            CalcFormula = sum("G/L Entry".Amount where("Source Type" = const(Vendor),
                                                        "Source No." = field("No."),
                                                        "G/L Account No." = field("G/L Account Filter"),
                                                        "Global Dimension 1 Code" = field("Global Dimension 1 Filter"),
                                                        "Global Dimension 2 Code" = field("Global Dimension 2 Filter"),
                                                        "Agreement No." = field("Agreement Filter"),
                                                        "Posting Date" = field(upperlimit("Date Filter"))));
            Caption = 'G/L Balance to Date';
            Editable = false;
            FieldClass = FlowField;
        }
#pragma warning disable AS0044
        field(12432; "Vendor Type"; Option)
        {
            Caption = 'Vendor Type';
            OptionCaption = 'Vendor,Resp. Employee,Tax Authority';
            OptionMembers = Vendor,"Resp. Employee","Tax Authority";
        }
#pragma warning restore AS0044
        field(12480; "KPP Code"; Code[10])
        {
            Caption = 'KPP Code';
        }
        field(12481; "Control Tax Organ"; Text[30])
        {
            Caption = 'Control Tax Organ';
            OptimizeForTextSearch = true;
        }
        field(12490; "Agreement Posting"; Option)
        {
            Caption = 'Agreement Posting';
            OptionCaption = 'No Agreement,Mandatory';
            OptionMembers = "No Agreement",Mandatory;

            trigger OnValidate()
            var
                VendLedgEntry: Record "Vendor Ledger Entry";
            begin
                if "Agreement Posting" = "Agreement Posting"::Mandatory then begin
                    VendLedgEntry.Reset();
                    VendLedgEntry.SetCurrentKey("Vendor No.");
                    VendLedgEntry.SetRange("Vendor No.", "No.");
                    VendLedgEntry.SetRange("Agreement No.", '');
                    if VendLedgEntry.FindFirst() then
                        AgrmtMgt.CreateAgrmtFromVend(Rec, '');
                end;
                if "Agreement Posting" = "Agreement Posting"::"No Agreement" then begin
                    VendLedgEntry.Reset();
                    VendLedgEntry.SetCurrentKey("Vendor No.");
                    VendLedgEntry.SetRange("Vendor No.", "No.");
                    VendLedgEntry.SetFilter("Agreement No.", '<> %1', '');
                    VendLedgEntry.SetRange(Open, true);
                    if VendLedgEntry.FindFirst() then
                        Error(Text010, FieldCaption("Agreement Posting"), TableCaption);
                end;
            end;
        }
        field(12491; "Agreement Filter"; Code[20])
        {
            Caption = 'Agreement Filter';
            FieldClass = FlowFilter;
            TableRelation = "Vendor Agreement"."No." where("Vendor No." = field("No."));
        }
        field(12494; "Agreement Nos."; Code[20])
        {
            Caption = 'Agreement Nos.';
            TableRelation = "No. Series";
        }
    }

    keys
    {
        key(Key1; "No.")
        {
            Clustered = true;
        }
        key(Key2; "Search Name")
        {
        }
        key(Key3; "Vendor Posting Group")
        {
        }
        key(Key4; "Currency Code")
        {
        }
        key(Key5; Priority)
        {
        }
        key(Key6; "Country/Region Code")
        {
        }
        key(Key7; "Gen. Bus. Posting Group")
        {
        }
        key(Key8; "VAT Registration No.")
        {
        }
        key(Key9; Name)
        {
        }
        key(Key10; City)
        {
        }
        key(Key11; "Post Code")
        {
        }
        key(Key12; "Phone No.")
        {
        }
        key(Key13; Contact)
        {
        }
        key(Key14; "Vendor Type")
        {
        }
        key(Key15; Blocked)
        {
        }
        key(Key16; SystemModifiedAt)
        {
        }
        key(Key21; "IC Partner Code")
        {
        }
    }

    fieldgroups
    {
        fieldgroup(DropDown; "No.", Name, Address, City, "Post Code", "Phone No.", Contact, "E-Mail", "Pay-to Vendor No.", "Registration Number", "VAT Registration No.")
        {
        }
        fieldgroup(Brick; "No.", Name, "Balance (LCY)", Contact, "Balance Due (LCY)", Image)
        {
        }
    }

    trigger OnDelete()
    var
        ItemVendor: Record "Item Vendor";
        PurchPrepmtPct: Record "Purchase Prepayment %";
        CustomReportSelection: Record "Custom Report Selection";
        ItemReference: Record "Item Reference";
        MyVendor: Record "My Vendor";
        VATRegistrationLogMgt: Codeunit "VAT Registration Log Mgt.";
    begin
        ApprovalsMgmt.OnCancelVendorApprovalRequest(Rec);

        MoveEntries.MoveVendorEntries(Rec);

        CommentLine.SetRange("Table Name", CommentLine."Table Name"::Vendor);
        CommentLine.SetRange("No.", "No.");
        if not CommentLine.IsEmpty() then
            CommentLine.DeleteAll();

        VendBankAcc.SetRange("Vendor No.", "No.");
        if not VendBankAcc.IsEmpty() then
            VendBankAcc.DeleteAll();

        VendAgrmt.SetRange("Vendor No.", "No.");
        VendAgrmt.DeleteAll(true);

        OrderAddr.SetRange("Vendor No.", "No.");
        if not OrderAddr.IsEmpty() then
            OrderAddr.DeleteAll();

        CheckOutstandingPurchaseDocuments();

        ItemReference.SetCurrentKey("Reference Type", "Reference Type No.");
        ItemReference.SetRange("Reference Type", ItemReference."Reference Type"::Vendor);
        ItemReference.SetRange("Reference Type No.", Rec."No.");
        ItemReference.DeleteAll();

        UpdateContFromVend.OnDelete(Rec);

        DimMgt.DeleteDefaultDim(DATABASE::Vendor, "No.");

        ItemVendor.SetRange("Vendor No.", "No.");
        if not ItemVendor.IsEmpty() then
            ItemVendor.DeleteAll(true);

        CustomReportSelection.SetRange("Source Type", DATABASE::Vendor);
        CustomReportSelection.SetRange("Source No.", "No.");
        if not CustomReportSelection.IsEmpty() then
            CustomReportSelection.DeleteAll();

        PurchPrepmtPct.SetCurrentKey("Vendor No.");
        PurchPrepmtPct.SetRange("Vendor No.", "No.");
        if not PurchPrepmtPct.IsEmpty() then
            PurchPrepmtPct.DeleteAll(true);

        VATRegistrationLogMgt.DeleteVendorLog(Rec);
        CalendarManagement.DeleteCustomizedBaseCalendarData(CustomizedCalendarChange."Source Type"::Vendor, "No.");

        MyVendor.SetRange("Vendor No.", "No.");
        MyVendor.DeleteAll();
    end;

    trigger OnInsert()
    var
        Vendor: Record Vendor;
        IsHandled: Boolean;
    begin
        IsHandled := false;
        OnBeforeOnInsert(Rec, IsHandled);
        if IsHandled then
            exit;

        if "No." = '' then begin
            PurchSetup.Get();
            PurchSetup.TestField("Vendor Nos.");
            "No. Series" := PurchSetup."Vendor Nos.";
            if NoSeries.AreRelated("No. Series", xRec."No. Series") then
                "No. Series" := xRec."No. Series";
            "No." := NoSeries.GetNextNo("No. Series");
            Vendor.ReadIsolation(IsolationLevel::ReadUncommitted);
            Vendor.SetLoadFields("No.");
            while Vendor.Get("No.") do
                "No." := NoSeries.GetNextNo("No. Series");
        end;

        "Agreement Nos." := PurchSetup."Vendor Agreement Nos.";

        if "Invoice Disc. Code" = '' then
            "Invoice Disc. Code" := "No.";

        if (not (InsertFromContact or (InsertFromTemplate and (Contact <> '')))) or ForceUpdateContact then
            UpdateContFromVend.OnInsert(Rec);

        if "Purchaser Code" = '' then
            SetDefaultPurchaser();

        DimMgt.UpdateDefaultDim(
          DATABASE::Vendor, "No.",
          "Global Dimension 1 Code", "Global Dimension 2 Code");

        UpdateReferencedIds();
        SetLastModifiedDateTime();

        OnAfterOnInsert(Rec);
    end;

    trigger OnModify()
    begin
        UpdateReferencedIds();
        SetLastModifiedDateTime();

        if IsContactUpdateNeeded() then begin
            Modify();
            UpdateContFromVend.OnModify(Rec);
            if not Find() then begin
                Reset();
                if Find() then;
            end;
        end;
    end;

    trigger OnRename()
    var
        IsHandled: Boolean;
    begin
        IsHandled := false;
        OnBeforeOnRename(Rec, xRec, IsHandled);
        if IsHandled then
            exit;

        ApprovalsMgmt.OnRenameRecordInApprovalRequest(xRec.RecordId, RecordId);
        DimMgt.RenameDefaultDim(DATABASE::Vendor, xRec."No.", "No.");
        CommentLine.RenameCommentLine(CommentLine."Table Name"::Vendor, xRec."No.", "No.");

        SetLastModifiedDateTime();
        if xRec."Invoice Disc. Code" = xRec."No." then
            "Invoice Disc. Code" := "No.";

        CalendarManagement.RenameCustomizedBaseCalendarData(CustomizedCalendarChange."Source Type"::Vendor, "No.", xRec."No.");
    end;

    var
        PurchSetup: Record "Purchases & Payables Setup";
        CommentLine: Record "Comment Line";
        PostCode: Record "Post Code";
        VendBankAcc: Record "Vendor Bank Account";
        OrderAddr: Record "Order Address";
        GenBusPostingGrp: Record "Gen. Business Posting Group";
        MarketingSetup: Record "Marketing Setup";
        SalespersonPurchaser: Record "Salesperson/Purchaser";
        CustomizedCalendarChange: Record "Customized Calendar Change";
        VendAgrmt: Record "Vendor Agreement";
        AgrmtMgt: Codeunit "Agreement Management";
        NoSeries: Codeunit "No. Series";
        Cust: Record Customer;
        MoveEntries: Codeunit MoveEntries;
        UpdateContFromVend: Codeunit "VendCont-Update";
        DimMgt: Codeunit DimensionManagement;
        LeadTimeMgt: Codeunit "Lead-Time Management";
        ApprovalsMgmt: Codeunit "Approvals Mgmt.";
        CalendarManagement: Codeunit "Calendar Management";
        InsertFromContact: Boolean;
        ForceUpdateContact: Boolean;

#pragma warning disable AA0074
#pragma warning disable AA0470
        Text000: Label 'You cannot delete %1 %2 because there is at least one outstanding Purchase %3 for this vendor.';
#pragma warning restore AA0470
#pragma warning restore AA0074
#pragma warning disable AA0074
#pragma warning disable AA0470
        Text003: Label 'Do you wish to create a contact for %1 %2?';
#pragma warning restore AA0470
#pragma warning restore AA0074
#pragma warning disable AA0074
#pragma warning disable AA0470
        Text004: Label 'Contact %1 %2 is not related to vendor %3 %4.';
#pragma warning restore AA0470
#pragma warning restore AA0074
#pragma warning disable AA0074
        Text005: Label 'post';
#pragma warning restore AA0074
#pragma warning disable AA0074
        Text006: Label 'create';
#pragma warning restore AA0074
#pragma warning disable AA0074
#pragma warning disable AA0470
        Text007: Label 'You cannot %1 this type of document when Vendor %2 is blocked with type %3';
#pragma warning restore AA0470
#pragma warning restore AA0074
#pragma warning disable AA0074
#pragma warning disable AA0470
        Text008: Label 'The %1 %2 has been assigned to %3 %4.\The same %1 cannot be entered on more than one %3.';
#pragma warning restore AA0470
#pragma warning restore AA0074
#pragma warning disable AA0074
#pragma warning disable AA0470
        Text009: Label 'Reconciling IC transactions may be difficult if you change IC Partner Code because this %1 has ledger entries in a fiscal year that has not yet been closed.\ Do you still want to change the IC Partner Code?';
#pragma warning restore AA0470
#pragma warning restore AA0074
#pragma warning disable AA0074
#pragma warning disable AA0470
        Text010: Label 'You cannot change the contents of the %1 field because this %2 has one or more open ledger entries.';
#pragma warning restore AA0470
#pragma warning restore AA0074
#pragma warning disable AA0074
#pragma warning disable AA0470
        Text012: Label 'The field %1 cannot be changed for a vendor with ledger entries.';
#pragma warning restore AA0470
#pragma warning restore AA0074
        SelectVendorErr: Label 'You must select an existing vendor.';
        CreateNewVendTxt: Label 'Create a new vendor card for %1.', Comment = '%1 is the name to be used to create the customer. ';
        VendNotRegisteredTxt: Label 'This vendor is not registered. To continue, choose one of the following options:';
        SelectVendTxt: Label 'Select an existing vendor.';
        InsertFromTemplate: Boolean;
        PrivacyBlockedActionErr: Label 'You cannot %1 this type of document when Vendor %2 is blocked for privacy.', Comment = '%1 = action (create or post), %2 = vendor code.';
        PrivacyBlockedGenericTxt: Label 'Privacy Blocked must not be true for vendor %1.', Comment = '%1 = vendor code';
        ConfirmBlockedPrivacyBlockedQst: Label 'If you change the Blocked field, the Privacy Blocked field is changed to No. Do you want to continue?';
        CanNotChangeBlockedDueToPrivacyBlockedErr: Label 'The Blocked field cannot be changed because the user is blocked for privacy reasons.';
        PhoneNoCannotContainLettersErr: Label 'must not contain letters';
        FieldLengthErr: Label 'must not have the length more than 20 symbols';
        TotalAmountUnavailableErr: Label 'The vendor total cannot be calculated because you do not have read permission for purchase lines, matched order lines, or purchase receipt lines.';

    procedure AssistEdit(OldVend: Record Vendor): Boolean
    var
        Vend: Record Vendor;
    begin
        Vend := Rec;
        PurchSetup.Get();
        PurchSetup.TestField("Vendor Nos.");
        if NoSeries.LookupRelatedNoSeries(PurchSetup."Vendor Nos.", OldVend."No. Series", Vend."No. Series") then begin
            Vend."No." := NoSeries.GetNextNo(Vend."No. Series");
            Rec := Vend;
            OnAssistEditOnBeforeExit(Rec);
            exit(true);
        end;
    end;

    procedure ValidateShortcutDimCode(FieldNumber: Integer; var ShortcutDimCode: Code[20])
    var
        IsHandled: Boolean;
    begin
        IsHandled := false;
        OnBeforeValidateShortcutDimCode(Rec, xRec, FieldNumber, ShortcutDimCode, IsHandled);
        if IsHandled then
            exit;

        DimMgt.ValidateDimValueCode(FieldNumber, ShortcutDimCode);
        if not IsTemporary then begin
            DimMgt.SaveDefaultDim(DATABASE::Vendor, "No.", FieldNumber, ShortcutDimCode);
            Modify();
        end;

        OnAfterValidateShortcutDimCode(Rec, xRec, FieldNumber, ShortcutDimCode);
    end;

    procedure ShowContact()
    var
        ContBusRel: Record "Contact Business Relation";
        Cont: Record Contact;
        OfficeContact: Record Contact;
        OfficeMgt: Codeunit "Office Management";
        ConfirmManagement: Codeunit "Confirm Management";
        ContactPageID: Integer;
        ShouldExit: Boolean;
    begin
        OnBeforeShowContact(Rec);
        if OfficeMgt.GetContact(OfficeContact, "No.") and (OfficeContact.Count = 1) then begin
            ContactPageID := PAGE::"Contact Card";
            OnShowContactOnBeforeOpenContactCard(OfficeContact, ContactPageID);
            PAGE.Run(ContactPageID, OfficeContact);
        end else begin
            ShouldExit := "No." = '';
            OnShowContactOnAfterCalcShouldExit(Rec, ContactPageID, ShouldExit);
            if ShouldExit then
                exit;

            ContBusRel.SetCurrentKey("Link to Table", "No.");
            ContBusRel.SetRange("Link to Table", ContBusRel."Link to Table"::Vendor);
            ContBusRel.SetRange("No.", "No.");
            if not ContBusRel.FindFirst() then begin
                if not ConfirmManagement.GetResponseOrDefault(StrSubstNo(Text003, TableCaption(), "No."), true) then
                    exit;
                UpdateContFromVend.InsertNewContact(Rec, false);
                ContBusRel.FindFirst();
            end;
            Commit();

            Cont.FilterGroup(2);
            Cont.SetRange("Company No.", ContBusRel."Contact No.");
            COntactPageID := PAGE::"Contact List";
            OnShowContactOnBeforeOpenContactList(Cont, ContactPageID);
            PAGE.Run(ContactPageID, Cont);
        end;
    end;

    procedure SetInsertFromContact(FromContact: Boolean)
    begin
        InsertFromContact := FromContact;
    end;

    procedure CheckBlockedVendOnDocs(Vend2: Record Vendor; Transaction: Boolean)
    var
        Source: Option Journal,Document;
    begin
        if IsOnBeforeCheckBlockedVendHandled(Vend2, Source::Document, Enum::"Gen. Journal Document Type"::" ", Transaction) then
            exit;

        if Vend2."Privacy Blocked" then
            VendPrivacyBlockedErrorMessage(Vend2, Transaction);

        if Vend2.Blocked = Vend2.Blocked::All then
            VendBlockedErrorMessage(Vend2, Transaction);
    end;

    procedure CheckBlockedVendOnJnls(Vend2: Record Vendor; DocType: Enum "Gen. Journal Document Type"; Transaction: Boolean)
    var
        Source: Option Journal,Document;
    begin
        if IsOnBeforeCheckBlockedVendHandled(Vend2, Source::Journal, DocType::" ", Transaction) then
            exit;

        if Vend2."Privacy Blocked" then
            Vend2.VendPrivacyBlockedErrorMessage(Vend2, Transaction);

        if (Vend2.Blocked = Vend2.Blocked::All) or
           (Vend2.Blocked = Vend2.Blocked::Payment) and (DocType = DocType::Payment)
        then
            Vend2.VendBlockedErrorMessage(Vend2, Transaction);
    end;

    local procedure CheckOutstandingPurchaseDocuments()
    var
        PurchOrderLine: Record "Purchase Line";
        IsHandled: Boolean;
    begin
        IsHandled := false;
        OnBeforeCheckOutstandingPurchaseDocuments(Rec, IsHandled);
        if IsHandled then
            exit;

        PurchOrderLine.SetCurrentKey("Document Type", "Pay-to Vendor No.");
        PurchOrderLine.SetRange("Pay-to Vendor No.", "No.");
        if PurchOrderLine.FindFirst() then
            Error(
              Text000,
              TableCaption, "No.",
              PurchOrderLine."Document Type");

        PurchOrderLine.SetRange("Pay-to Vendor No.");
        PurchOrderLine.SetRange("Buy-from Vendor No.", "No.");
        if not PurchOrderLine.IsEmpty() then
            Error(
              Text000,
              TableCaption, "No.");
    end;

    procedure CreateAndShowNewInvoice()
    var
        PurchaseHeader: Record "Purchase Header";
    begin
        PurchaseHeader."Document Type" := PurchaseHeader."Document Type"::Invoice;
        PurchaseHeader.SetRange("Buy-from Vendor No.", "No.");
        PurchaseHeader.Insert(true);
        Commit();
        PAGE.Run(PAGE::"Purchase Invoice", PurchaseHeader)
    end;

    procedure CreateAndShowNewCreditMemo()
    var
        PurchaseHeader: Record "Purchase Header";
    begin
        PurchaseHeader."Document Type" := PurchaseHeader."Document Type"::"Credit Memo";
        PurchaseHeader.SetRange("Buy-from Vendor No.", "No.");
        PurchaseHeader.Insert(true);
        Commit();
        PAGE.Run(PAGE::"Purchase Credit Memo", PurchaseHeader)
    end;

    procedure CreateAndShowNewPurchaseOrder()
    var
        PurchaseHeader: Record "Purchase Header";
    begin
        PurchaseHeader."Document Type" := PurchaseHeader."Document Type"::Order;
        PurchaseHeader.SetRange("Buy-from Vendor No.", "No.");
        PurchaseHeader.Insert(true);
        Commit();
        PAGE.Run(PAGE::"Purchase Order", PurchaseHeader);
    end;

    procedure VendBlockedErrorMessage(Vend2: Record Vendor; Transaction: Boolean)
    var
        "Action": Text[30];
    begin
        if Transaction then
            Action := Text005
        else
            Action := Text006;
        Error(
            ErrorInfo.Create(
                StrSubstNo(Text007, Action, Vend2."No.", Vend2.Blocked),
                true,
                Rec));
    end;

    procedure VendPrivacyBlockedErrorMessage(Vend2: Record Vendor; Transaction: Boolean)
    var
        "Action": Text[30];
    begin
        if Transaction then
            Action := Text005
        else
            Action := Text006;

        Error(
            ErrorInfo.Create(
                StrSubstNo(PrivacyBlockedActionErr, Action, Vend2."No."),
                true,
                Rec));
    end;

    procedure GetPrivacyBlockedGenericErrorText(Vend2: Record Vendor): Text[250]
    begin
        exit(StrSubstNo(PrivacyBlockedGenericTxt, Vend2."No."));
    end;

    procedure DisplayMap()
    var
        OnlineMapManagement: Codeunit "Online Map Management";
    begin
        OnlineMapManagement.MakeSelectionIfMapEnabled(Database::Vendor, GetPosition());
    end;

    procedure CalcOverDueBalance() OverDueBalance: Decimal
    var
        [SecurityFiltering(SecurityFilter::Filtered)]
        VendLedgEntryRemainAmtQuery: Query "Vend. Ledg. Entry Remain. Amt.";
        IsHandled: Boolean;
    begin
        IsHandled := false;
        OnBeforeCalcOverdueBalance(Rec, OverDueBalance, IsHandled);
        if IsHandled then
            exit(OverDueBalance);

        VendLedgEntryRemainAmtQuery.SetRange(Vendor_No, "No.");
        VendLedgEntryRemainAmtQuery.SetRange(IsOpen, true);
        VendLedgEntryRemainAmtQuery.SetFilter(Due_Date, '<%1', WorkDate());
        VendLedgEntryRemainAmtQuery.Open();

        if VendLedgEntryRemainAmtQuery.Read() then
            OverDueBalance := -VendLedgEntryRemainAmtQuery.Sum_Remaining_Amt_LCY;
    end;

    procedure GetInvoicedPrepmtAmountLCY() InvoicedPrepmtAmountLCY: Decimal
    var
        PurchLine: Record "Purchase Line";
        IsHandled: Boolean;
    begin
        IsHandled := false;
        OnBeforeGetInvoicedPrepmtAmountLCY(Rec, InvoicedPrepmtAmountLCY, IsHandled);
        if IsHandled then
            exit(InvoicedPrepmtAmountLCY);

        PurchLine.SetCurrentKey("Document Type", "Pay-to Vendor No.");
        PurchLine.SetRange("Document Type", PurchLine."Document Type"::Order);
        PurchLine.SetRange("Pay-to Vendor No.", "No.");
        CopyFilter("Global Dimension 1 Filter", PurchLine."Shortcut Dimension 1 Code");
        CopyFilter("Global Dimension 2 Filter", PurchLine."Shortcut Dimension 2 Code");
        CopyFilter("Currency Filter", PurchLine."Currency Code");
        CopyFilter("Agreement Filter", PurchLine."Agreement No.");
        PurchLine.CalcSums("Prepmt. Amount Inv. (LCY)", "Prepmt. VAT Amount Inv. (LCY)");
        exit(PurchLine."Prepmt. Amount Inv. (LCY)" + PurchLine."Prepmt. VAT Amount Inv. (LCY)");
    end;

    procedure GetPriceCalculationMethod() Method: Enum "Price Calculation Method";
    begin
        if "Price Calculation Method" <> Method::" " then
            Method := "Price Calculation Method"
        else begin
            PurchSetup.Get();
            Method := PurchSetup."Price Calculation Method";
        end;
    end;

    procedure GetTotalAmountLCY() TotalAmountLCY: Decimal
    var
        IsHandled: Boolean;
    begin
        IsHandled := false;
        OnBeforeGetTotalAmountLCY(Rec, TotalAmountLCY, IsHandled);
        if IsHandled then
            exit(TotalAmountLCY);

        CheckTotalAmountLCYAvailable();
        CalcFields(
          "Balance (LCY)", "Outstanding Orders (LCY)", "Amt. Rcd. Not Invoiced (LCY)", "Outstanding Invoices (LCY)");

        exit(
          "Balance (LCY)" + "Outstanding Orders (LCY)" +
          "Amt. Rcd. Not Invoiced (LCY)" + "Outstanding Invoices (LCY)" - GetInvoicedPrepmtAmountLCY() - GetMatchedOrderAmountLCY() -
          GetReturnShpdNotInvAmountLCY());
    end;

    /// <summary>
    /// Specifies whether all purchase data needed to calculate an accurate vendor total can be read.
    /// </summary>
    internal procedure IsTotalAmountLCYAvailable(): Boolean
    var
        PurchaseLine: Record "Purchase Line";
        MatchedOrderLine: Record "Matched Order Line";
        PurchaseReceiptLine: Record "Purch. Rcpt. Line";
    begin
        exit(PurchaseLine.ReadPermission() and MatchedOrderLine.ReadPermission() and PurchaseReceiptLine.ReadPermission());
    end;

    local procedure CheckTotalAmountLCYAvailable()
    begin
        if not IsTotalAmountLCYAvailable() then
            Error(TotalAmountUnavailableErr);
    end;

    /// <summary>
    /// Gets the shipped, uninvoiced purchase return amount in LCY within the vendor's flowfilters.
    /// </summary>
    internal procedure GetReturnShpdNotInvAmountLCY(): Decimal
    var
        [SecurityFiltering(SecurityFilter::Filtered)]
        PurchaseLine: Record "Purchase Line";
    begin
        PurchaseLine.SetCurrentKey("Document Type", "Pay-to Vendor No.");
        PurchaseLine.SetRange("Document Type", PurchaseLine."Document Type"::"Return Order");
        PurchaseLine.SetRange("Pay-to Vendor No.", "No.");
        CopyFilter("Global Dimension 1 Filter", PurchaseLine."Shortcut Dimension 1 Code");
        CopyFilter("Global Dimension 2 Filter", PurchaseLine."Shortcut Dimension 2 Code");
        CopyFilter("Currency Filter", PurchaseLine."Currency Code");
        CopyFilter("Agreement Filter", PurchaseLine."Agreement No.");
        PurchaseLine.CalcSums("Return Shpd. Not Invd. (LCY)");
        exit(PurchaseLine."Return Shpd. Not Invd. (LCY)");
    end;

    internal procedure TryGetMatchedOrderAmountLCY(var MatchedOrderAmountLCY: Decimal): Boolean
    begin
        Clear(MatchedOrderAmountLCY);
        if not IsTotalAmountLCYAvailable() then
            exit(false);

        MatchedOrderAmountLCY := GetMatchedOrderAmountLCY();
        exit(true);
    end;

    /// <summary>
    /// Gets the order amount in LCY already represented by matched or receipt-linked purchase invoices within the vendor's flowfilters.
    /// Invoice matches and candidate orders are read in bounded batches. Received and outstanding amounts retain their separate rounding.
    /// </summary>
    internal procedure GetMatchedOrderAmountLCY() MatchedOrderAmountLCY: Decimal
    var
        [SecurityFiltering(SecurityFilter::Filtered)]
        PurchaseLineOrder: Record "Purchase Line";
        TempPurchaseLineInvoice: Record "Purchase Line" temporary;
        TempMatchedOrderLine: Record "Matched Order Line" temporary;
        MatchedOrderLineMgmt: Codeunit "Matched Order Line Mgmt.";
        InvoiceRemainingQuantities: Dictionary of [Guid, Decimal];
        OrderLineSystemIds: Dictionary of [Guid, Boolean];
        OrderLineSystemId: Guid;
        SystemIdFilter: Text;
        FilterValueCount: Integer;
    begin
        PurchaseLineOrder.SetCurrentKey("Document Type", "Pay-to Vendor No.");
        PurchaseLineOrder.SetRange("Document Type", PurchaseLineOrder."Document Type"::Order);
        PurchaseLineOrder.SetRange("Pay-to Vendor No.", "No.");
        CopyFilter("Global Dimension 1 Filter", PurchaseLineOrder."Shortcut Dimension 1 Code");
        CopyFilter("Global Dimension 2 Filter", PurchaseLineOrder."Shortcut Dimension 2 Code");
        CopyFilter("Currency Filter", PurchaseLineOrder."Currency Code");
        CopyFilter("Agreement Filter", PurchaseLineOrder."Agreement No.");
        if PurchaseLineOrder.IsEmpty() then
            exit;

        LoadVendorInvoiceMatches(PurchaseLineOrder.GetView(false), TempPurchaseLineInvoice, TempMatchedOrderLine, OrderLineSystemIds);
        foreach OrderLineSystemId in OrderLineSystemIds.Keys() do begin
            SystemIdFilter += Format(OrderLineSystemId) + '|';
            FilterValueCount += 1;
            if FilterValueCount = MatchedOrderLineMgmt.MaxFilterValues() then begin
                PurchaseLineOrder.SetFilter(SystemId, CopyStr(SystemIdFilter, 1, StrLen(SystemIdFilter) - 1));
                MatchedOrderAmountLCY += GetMatchedOrderAmountLCYForBatch(
                    PurchaseLineOrder, TempPurchaseLineInvoice, TempMatchedOrderLine, InvoiceRemainingQuantities);
                Clear(SystemIdFilter);
                FilterValueCount := 0;
            end;
        end;
        if SystemIdFilter <> '' then begin
            PurchaseLineOrder.SetFilter(SystemId, CopyStr(SystemIdFilter, 1, StrLen(SystemIdFilter) - 1));
            MatchedOrderAmountLCY += GetMatchedOrderAmountLCYForBatch(
                PurchaseLineOrder, TempPurchaseLineInvoice, TempMatchedOrderLine, InvoiceRemainingQuantities);
        end;
    end;

    local procedure LoadVendorInvoiceMatches(PurchaseLineOrderView: Text; var TempPurchaseLineInvoice: Record "Purchase Line" temporary; var TempMatchedOrderLine: Record "Matched Order Line" temporary; var OrderLineSystemIds: Dictionary of [Guid, Boolean])
    var
        [SecurityFiltering(SecurityFilter::Filtered)]
        PurchaseLineInvoice: Record "Purchase Line";
        [SecurityFiltering(SecurityFilter::Filtered)]
        LinkedPurchaseLineOrder: Record "Purchase Line";
        [SecurityFiltering(SecurityFilter::Filtered)]
        PurchaseReceiptLine: Record "Purch. Rcpt. Line";
        MatchedOrderLineMgmt: Codeunit "Matched Order Line Mgmt.";
        SystemIdFilter: Text;
        FilterValueCount: Integer;
    begin
        PurchaseLineInvoice.SetView(PurchaseLineOrderView);
        PurchaseLineInvoice.SetRange("Document Type", PurchaseLineInvoice."Document Type"::Invoice);
        PurchaseLineInvoice.SetFilter("Outstanding Qty. (Base)", '<>0');
        PurchaseLineInvoice.SetLoadFields(SystemId, "Outstanding Qty. (Base)", "Receipt No.", "Receipt Line No.");
        LinkedPurchaseLineOrder.SetLoadFields(SystemId);
        if PurchaseLineInvoice.FindSet() then begin
            CheckTotalAmountLCYAvailable();
            repeat
                TempPurchaseLineInvoice.Init();
                TempPurchaseLineInvoice."Document Type" := PurchaseLineInvoice."Document Type";
                TempPurchaseLineInvoice."Document No." := PurchaseLineInvoice."Document No.";
                TempPurchaseLineInvoice."Line No." := PurchaseLineInvoice."Line No.";
                TempPurchaseLineInvoice.SystemId := PurchaseLineInvoice.SystemId;
                TempPurchaseLineInvoice."Outstanding Qty. (Base)" := PurchaseLineInvoice."Outstanding Qty. (Base)";
                TempPurchaseLineInvoice."Receipt No." := PurchaseLineInvoice."Receipt No.";
                TempPurchaseLineInvoice."Receipt Line No." := PurchaseLineInvoice."Receipt Line No.";
                TempPurchaseLineInvoice.Insert(false, true);
                if PurchaseLineInvoice."Receipt No." <> '' then
                    if PurchaseReceiptLine.Get(PurchaseLineInvoice."Receipt No.", PurchaseLineInvoice."Receipt Line No.") then
                        if LinkedPurchaseLineOrder.Get(
                            LinkedPurchaseLineOrder."Document Type"::Order, PurchaseReceiptLine."Order No.", PurchaseReceiptLine."Order Line No.")
                        then
                            OrderLineSystemIds.Set(LinkedPurchaseLineOrder.SystemId, true);

                SystemIdFilter += Format(PurchaseLineInvoice.SystemId) + '|';
                FilterValueCount += 1;
                if FilterValueCount = MatchedOrderLineMgmt.MaxFilterValues() then begin
                    LoadVendorInvoiceMatchBatch(SystemIdFilter, TempMatchedOrderLine, OrderLineSystemIds);
                    Clear(SystemIdFilter);
                    FilterValueCount := 0;
                end;
            until PurchaseLineInvoice.Next() = 0;
        end;
        if SystemIdFilter <> '' then
            LoadVendorInvoiceMatchBatch(SystemIdFilter, TempMatchedOrderLine, OrderLineSystemIds);
    end;

    local procedure LoadVendorInvoiceMatchBatch(SystemIdFilter: Text; var TempMatchedOrderLine: Record "Matched Order Line" temporary; var OrderLineSystemIds: Dictionary of [Guid, Boolean])
    var
        [SecurityFiltering(SecurityFilter::Filtered)]
        MatchedOrderLine: Record "Matched Order Line";
    begin
        MatchedOrderLine.SetFilter("Document Line SystemId", CopyStr(SystemIdFilter, 1, StrLen(SystemIdFilter) - 1));
        if MatchedOrderLine.FindSet() then
            repeat
                TempMatchedOrderLine := MatchedOrderLine;
                TempMatchedOrderLine.Insert();
                if not IsNullGuid(MatchedOrderLine."Matched Order Line SystemId") then
                    OrderLineSystemIds.Set(MatchedOrderLine."Matched Order Line SystemId", true);
            until MatchedOrderLine.Next() = 0;
    end;

    local procedure GetMatchedOrderAmountLCYForBatch(var PurchaseLineOrder: Record "Purchase Line"; var PurchaseLineInvoice: Record "Purchase Line" temporary; var MatchedOrderLine: Record "Matched Order Line" temporary; var InvoiceRemainingQuantities: Dictionary of [Guid, Decimal]) MatchedOrderAmountLCY: Decimal
    var
        GeneralLedgerSetup: Record "General Ledger Setup";
        MatchedReceiptLine: Record "Matched Order Line" temporary;
        [SecurityFiltering(SecurityFilter::Filtered)]
        PurchaseReceiptLine: Record "Purch. Rcpt. Line";
        ReceiptRemainingQuantities: Dictionary of [Guid, Decimal];
        ReceiptLinkedInvoices: Dictionary of [Guid, Boolean];
        EmptyGuid: Guid;
        RemainingQuantityBase: Decimal;
        MatchedQuantityBase: Decimal;
        MatchedReceiptQuantityBase: Decimal;
        OutstandingMatchedQuantityBase: Decimal;
        QuantityBase: Decimal;
        HasReceiptMatches: Boolean;
    begin
        PurchaseLineInvoice.Reset();
        MatchedOrderLine.Reset();
        MatchedReceiptLine.Copy(MatchedOrderLine, true);
        MatchedOrderLine.SetCurrentKey("Matched Order Line SystemId");
        MatchedOrderLine.SetRange("Matched Rcpt./Shpt. Line SysId", EmptyGuid);
        if PurchaseLineOrder.FindSet() then begin
            GeneralLedgerSetup.Get();
            repeat
                RemainingQuantityBase := PurchaseLineOrder."Outstanding Qty. (Base)" + PurchaseLineOrder."Qty. Rcd. Not Invoiced (Base)";
                if RemainingQuantityBase <> 0 then begin
                    MatchedQuantityBase := 0;
                    MatchedReceiptQuantityBase := 0;
                    Clear(ReceiptRemainingQuantities);
                    Clear(ReceiptLinkedInvoices);
                    PurchaseLineInvoice.SetRange(SystemId);
                    PurchaseReceiptLine.SetCurrentKey("Order No.", "Order Line No.");
                    PurchaseReceiptLine.SetRange("Order No.", PurchaseLineOrder."Document No.");
                    PurchaseReceiptLine.SetRange("Order Line No.", PurchaseLineOrder."Line No.");
                    if PurchaseLineOrder."Qty. Rcd. Not Invoiced (Base)" <> 0 then
                        if PurchaseReceiptLine.FindSet() then
                            repeat
                                ReceiptRemainingQuantities.Set(
                                    PurchaseReceiptLine.SystemId,
                                    PurchaseReceiptLine."Quantity (Base)" - PurchaseReceiptLine."Qty. Invoiced (Base)");
                                PurchaseLineInvoice.SetRange("Receipt No.", PurchaseReceiptLine."Document No.");
                                PurchaseLineInvoice.SetRange("Receipt Line No.", PurchaseReceiptLine."Line No.");
                                if PurchaseLineInvoice.FindSet() then
                                    repeat
                                        ReceiptLinkedInvoices.Set(PurchaseLineInvoice.SystemId, true);
                                        QuantityBase := GetReceiptMatchedQuantityBase(
                                            InvoiceRemainingQuantities, ReceiptRemainingQuantities, PurchaseLineInvoice, PurchaseReceiptLine.SystemId,
                                            PurchaseLineInvoice."Outstanding Qty. (Base)",
                                            PurchaseLineOrder."Qty. Rcd. Not Invoiced (Base)" - MatchedReceiptQuantityBase);
                                        MatchedReceiptQuantityBase += QuantityBase;
                                        MatchedQuantityBase += QuantityBase;
                                    until PurchaseLineInvoice.Next() = 0;
                            until PurchaseReceiptLine.Next() = 0;
                    PurchaseLineInvoice.SetRange("Receipt No.");
                    PurchaseLineInvoice.SetRange("Receipt Line No.");

                    MatchedOrderLine.SetRange("Matched Order Line SystemId", PurchaseLineOrder.SystemId);
                    if MatchedOrderLine.FindSet() then
                        repeat
                            PurchaseLineInvoice.SetRange(SystemId, MatchedOrderLine."Document Line SystemId");
                            if PurchaseLineInvoice.FindFirst() and not ReceiptLinkedInvoices.ContainsKey(PurchaseLineInvoice.SystemId) then begin
                                QuantityBase := MatchedOrderLine."Qty. to Invoice (Base)";
                                HasReceiptMatches := false;
                                if not MatchedOrderLine."Receipt on Invoice" then begin
                                    // Receipt matches carry the current allocation; the order-level match also exists.
                                    MatchedReceiptLine.SetRange("Document Line SystemId", MatchedOrderLine."Document Line SystemId");
                                    MatchedReceiptLine.SetRange("Matched Order Line SystemId", PurchaseLineOrder.SystemId);
                                    MatchedReceiptLine.SetFilter("Matched Rcpt./Shpt. Line SysId", '<>%1', EmptyGuid);
                                    if MatchedReceiptLine.FindSet() then begin
                                        HasReceiptMatches := true;
                                        QuantityBase := 0;
                                        repeat
                                            QuantityBase += GetReceiptMatchedQuantityBase(
                                                InvoiceRemainingQuantities, ReceiptRemainingQuantities, PurchaseLineInvoice,
                                                MatchedReceiptLine."Matched Rcpt./Shpt. Line SysId", MatchedReceiptLine."Qty. to Invoice (Base)",
                                                PurchaseLineOrder."Qty. Rcd. Not Invoiced (Base)" - MatchedReceiptQuantityBase - QuantityBase);
                                        until MatchedReceiptLine.Next() = 0;
                                    end;
                                end;
                                if HasReceiptMatches then
                                    MatchedReceiptQuantityBase += QuantityBase
                                else begin
                                    QuantityBase := GetInvoiceMatchedQuantityBase(
                                        InvoiceRemainingQuantities, PurchaseLineInvoice, QuantityBase, RemainingQuantityBase - MatchedQuantityBase);
                                    OutstandingMatchedQuantityBase := PurchaseLineOrder."Outstanding Qty. (Base)" -
                                        (MatchedQuantityBase - MatchedReceiptQuantityBase);
                                    if Abs(QuantityBase) < Abs(OutstandingMatchedQuantityBase) then
                                        OutstandingMatchedQuantityBase := QuantityBase;
                                    MatchedReceiptQuantityBase += QuantityBase - OutstandingMatchedQuantityBase;
                                end;
                                MatchedQuantityBase += QuantityBase;
                            end;
                        until MatchedOrderLine.Next() = 0;

                    if (MatchedQuantityBase <> 0) and ((MatchedQuantityBase > 0) = (RemainingQuantityBase > 0)) then begin
                        if PurchaseLineOrder."Outstanding Qty. (Base)" <> 0 then
                            MatchedOrderAmountLCY += Round(
                                PurchaseLineOrder."Outstanding Amount (LCY)" * (MatchedQuantityBase - MatchedReceiptQuantityBase) /
                                PurchaseLineOrder."Outstanding Qty. (Base)", GeneralLedgerSetup."Amount Rounding Precision");
                        if PurchaseLineOrder."Qty. Rcd. Not Invoiced (Base)" <> 0 then
                            MatchedOrderAmountLCY += Round(
                                PurchaseLineOrder."Amt. Rcd. Not Invoiced (LCY)" * MatchedReceiptQuantityBase /
                                PurchaseLineOrder."Qty. Rcd. Not Invoiced (Base)", GeneralLedgerSetup."Amount Rounding Precision");
                    end;
                end;
            until PurchaseLineOrder.Next() = 0;
        end;
    end;

    local procedure GetMatchedPurchaseOrderFilter(var PurchaseLineOrder: Record "Purchase Line"; var PurchaseLineInvoice: Record "Purchase Line") MatchedOrderFilter: Text
    var
        [SecurityFiltering(SecurityFilter::Filtered)]
        PurchaseReceiptLine: Record "Purch. Rcpt. Line";
        MatchedOrderLine: Record "Matched Order Line";
        MatchedOrderSystemIds: Dictionary of [Guid, Boolean];
        MatchedOrderSystemId: Guid;
        EmptyGuid: Guid;
    begin
        MatchedOrderLine.SetRange("Matched Rcpt./Shpt. Line SysId", EmptyGuid);
        if PurchaseLineInvoice.FindSet() then
            repeat
                if (PurchaseLineInvoice."Receipt No." <> '') and
                   PurchaseReceiptLine.Get(PurchaseLineInvoice."Receipt No.", PurchaseLineInvoice."Receipt Line No.")
                then begin
                    PurchaseLineOrder.SetRange("Document No.", PurchaseReceiptLine."Order No.");
                    PurchaseLineOrder.SetRange("Line No.", PurchaseReceiptLine."Order Line No.");
                    if PurchaseLineOrder.FindFirst() then
                        MatchedOrderSystemIds.Set(PurchaseLineOrder.SystemId, true);
                    PurchaseLineOrder.SetRange("Document No.");
                    PurchaseLineOrder.SetRange("Line No.");
                end;

                MatchedOrderLine.SetRange("Document Line SystemId", PurchaseLineInvoice.SystemId);
                if MatchedOrderLine.FindSet() then
                    repeat
                        MatchedOrderSystemIds.Set(MatchedOrderLine."Matched Order Line SystemId", true);
                    until MatchedOrderLine.Next() = 0;
            until PurchaseLineInvoice.Next() = 0;

        foreach MatchedOrderSystemId in MatchedOrderSystemIds.Keys() do begin
            if MatchedOrderFilter <> '' then
                MatchedOrderFilter += '|';
            MatchedOrderFilter += Format(MatchedOrderSystemId);
        end;
    end;

    local procedure GetReceiptMatchedQuantityBase(var InvoiceRemainingQuantities: Dictionary of [Guid, Decimal]; var ReceiptRemainingQuantities: Dictionary of [Guid, Decimal]; PurchaseLineInvoice: Record "Purchase Line"; ReceiptLineSystemId: Guid; QuantityBase: Decimal; OrderRemainingQuantityBase: Decimal): Decimal
    var
        ReceiptRemainingQuantityBase: Decimal;
    begin
        if not ReceiptRemainingQuantities.Get(ReceiptLineSystemId, ReceiptRemainingQuantityBase) then
            exit(0);
        if (QuantityBase > 0) <> (ReceiptRemainingQuantityBase > 0) then
            exit(0);

        if Abs(QuantityBase) > Abs(ReceiptRemainingQuantityBase) then
            QuantityBase := ReceiptRemainingQuantityBase;
        QuantityBase := GetInvoiceMatchedQuantityBase(
            InvoiceRemainingQuantities, PurchaseLineInvoice, QuantityBase, OrderRemainingQuantityBase);
        ReceiptRemainingQuantities.Set(ReceiptLineSystemId, ReceiptRemainingQuantityBase - QuantityBase);
        exit(QuantityBase);
    end;

    local procedure GetInvoiceMatchedQuantityBase(var InvoiceRemainingQuantities: Dictionary of [Guid, Decimal]; PurchaseLineInvoice: Record "Purchase Line"; QuantityBase: Decimal; OrderRemainingQuantityBase: Decimal): Decimal
    var
        InvoiceRemainingQuantityBase: Decimal;
    begin
        if not InvoiceRemainingQuantities.Get(PurchaseLineInvoice.SystemId, InvoiceRemainingQuantityBase) then
            InvoiceRemainingQuantityBase := PurchaseLineInvoice."Outstanding Qty. (Base)";
        if (QuantityBase = 0) or
           ((QuantityBase > 0) <> (InvoiceRemainingQuantityBase > 0)) or
           ((QuantityBase > 0) <> (OrderRemainingQuantityBase > 0))
        then
            exit(0);

        if Abs(QuantityBase) > Abs(InvoiceRemainingQuantityBase) then
            QuantityBase := InvoiceRemainingQuantityBase;
        if Abs(QuantityBase) > Abs(OrderRemainingQuantityBase) then
            QuantityBase := OrderRemainingQuantityBase;
        InvoiceRemainingQuantities.Set(PurchaseLineInvoice.SystemId, InvoiceRemainingQuantityBase - QuantityBase);
        exit(QuantityBase);
    end;

    [Scope('OnPrem')]
    procedure CopyFromCustomer(var Vend: Record Vendor)
    var
        Cust: Record Customer;
#pragma warning disable AA0074
#pragma warning disable AA0470
        Text12400: Label 'Copy General information\from Customer %3 (%4)\to Vendor %2 (%1)?';
#pragma warning restore AA0470
#pragma warning restore AA0074
    begin
        Vend.TestField("Customer No.");
        Vend.CalcFields("Customer Name");

        if Cust.Get("Customer No.") then
            if Confirm(Text12400, true, Name, "No.", "Customer No.", "Customer Name") then begin
                Vend.Get("No.");
                Vend.Name := Cust.Name;
                Vend."Search Name" := Cust."Search Name";
                Vend."Name 2" := Cust."Name 2";
                Vend.Address := Cust.Address;
                Vend."Address 2" := Cust."Address 2";
                Vend.City := Cust.City;
                Vend.Contact := Cust.Contact;
                Vend."Phone No." := Cust."Phone No.";
                Vend."Telex No." := Cust."Telex No.";
                Vend."Fax No." := Cust."Fax No.";
                Vend."E-Mail" := Cust."E-Mail";
                Vend."Home Page" := Cust."Home Page";
                Vend."Post Code" := Cust."Post Code";
                Vend.County := Cust.County;
                Vend."Customer No." := Cust."No.";
                Vend."VAT Registration No." := Cust."VAT Registration No.";
                Vend.Modify();
            end;
    end;

    [Scope('OnPrem')]
    procedure CheckPrepaymentDocNo(var GenJnlLine: Record "Gen. Journal Line"; Post: Boolean)
    var
        PurchHeader: Record "Purchase Header";
    begin
        GenJnlLine.TestField("Prepayment Document No.");
        PurchHeader.Get(PurchHeader."Document Type"::Order, GenJnlLine."Prepayment Document No.");
        PurchHeader.TestField("Buy-from Vendor No.", GenJnlLine."Account No.");
        PurchHeader.TestField("Prices Including VAT", true);
        PurchHeader.TestField(Status, PurchHeader.Status::Released);
        PurchHeader.TestField("Agreement No.", GenJnlLine."Agreement No.");
        if not Post then
            if GenJnlLine.Amount = 0 then begin
                GenJnlLine.Validate("Currency Code", PurchHeader."Currency Code");
                PurchHeader.CalcFields("Amount Including VAT");
                GenJnlLine.Validate(Amount, PurchHeader."Amount Including VAT");
            end;
    end;

    procedure HasAddress() Result: Boolean
    begin
        Result := (Address <> '') or
                  ("Address 2" <> '') or
                  (City <> '') or
                  ("Country/Region Code" <> '') or
                  (County <> '') or
                  ("Post Code" <> '') or
                  (Contact <> '');
        OnAfterHasAddress(Rec, Result);
    end;

    procedure GetBalanceAsCustomer(var LinkedCustomerNo: Code[20]) BalanceAsCustomer: Decimal;
    var
        Customer: Record Customer;
    begin
        BalanceAsCustomer := 0;
        LinkedCustomerNo := GetLinkedCustomer();
        if Customer.Get(LinkedCustomerNo) then begin
            OnGetBalanceAsCustomerOnBeforeCalcBalance(Customer);
            Customer.CalcFields("Balance (LCY)");
            BalanceAsCustomer := Customer."Balance (LCY)";
        end;
    end;

    procedure GetLinkedCustomer(): Code[20];
    var
        ContBusRel: Record "Contact Business Relation";
    begin
        exit(
            ContBusRel.GetLinkedTables(
                Enum::"Contact Business Relation Link To Table"::Vendor, "No.",
                Enum::"Contact Business Relation Link To Table"::Customer))
    end;

    procedure GetVendorNo(VendorText: Text[100]): Code[20]
    begin
        exit(GetVendorNoOpenCard(VendorText, true));
    end;

    procedure GetVendorNoOpenCard(VendorText: Text[100]; ShowVendorCard: Boolean): Code[20]
    var
        Vendor: Record Vendor;
        VendorNo: Code[20];
        NoFiltersApplied: Boolean;
        VendorWithoutQuote: Text;
        VendorFilterFromStart: Text;
        VendorFilterContains: Text;
        ShowCreateVendorOption, IsHandled : Boolean;
    begin
        ShowCreateVendorOption := true;
        IsHandled := false;
        OnBeforeGetVendorNoOpenCard(VendorText, ShowVendorCard, VendorNo, IsHandled, ShowCreateVendorOption);
        if IsHandled then
            exit(VendorNo);

        if VendorText = '' then
            exit('');

        if StrLen(VendorText) <= MaxStrLen(Vendor."No.") then
            if Vendor.Get(VendorText) then
                exit(Vendor."No.");

        Vendor.SetRange(Blocked, Vendor.Blocked::" ");
        Vendor.SetRange(Name, VendorText);
        OnGetVendorNoOpenCardOnBeforeVendorFindSet(Vendor);
        if Vendor.FindFirst() then
            exit(Vendor."No.");

        VendorWithoutQuote := ConvertStr(VendorText, '''', '?');

        Vendor.SetFilter(Name, '''@' + VendorWithoutQuote + '''');
        OnGetVendorNoOpenCardOnAfterSetVendorWithoutQuote(Vendor);
        if Vendor.FindFirst() then
            if Vendor.Count() = 1 then
                exit(Vendor."No.");
        Vendor.SetRange(Name);

        VendorFilterFromStart := '''@' + VendorWithoutQuote + '*''';

        Vendor.FilterGroup := -1;
        Vendor.SetFilter("No.", VendorFilterFromStart);
        Vendor.SetFilter(Name, VendorFilterFromStart);
        OnGetVendorNoOpenCardOnAfterVendorSetFilterFromStart(Vendor);
        if Vendor.FindFirst() then
            if Vendor.Count() = 1 then
                exit(Vendor."No.");

        VendorFilterContains := '''@*' + VendorWithoutQuote + '*''';

        Vendor.SetFilter("No.", VendorFilterContains);
        Vendor.SetFilter(Name, VendorFilterContains);
        Vendor.SetFilter(City, VendorFilterContains);
        Vendor.SetFilter(Contact, VendorFilterContains);
        Vendor.SetFilter("Phone No.", VendorFilterContains);
        Vendor.SetFilter("Post Code", VendorFilterContains);
        OnGetVendorNoOpenCardonAfterSetvendorFilters(Vendor, VendorFilterContains);

        if Vendor.Count() = 0 then
            MarkVendorsWithSimilarName(Vendor, VendorText);

        if Vendor.Count() = 1 then begin
            Vendor.FindFirst();
            exit(Vendor."No.");
        end;

        if not GuiAllowed() then
            Error(SelectVendorErr);

        OnGetVendorNoOpenCardOnAfterMarkCustomersWithSimilarName(Vendor);

        OnGetVendorNoOpenCardOnBeforeSelectVendor(Vendor);
        if Vendor.Count = 0 then begin
            if Vendor.WritePermission then
                if ShowCreateVendorOption then
                    case StrMenu(StrSubstNo('%1,%2', StrSubstNo(CreateNewVendTxt, VendorText), SelectVendTxt), 1, VendNotRegisteredTxt) of
                        0:
                            Error(SelectVendorErr);
                        1:
                            exit(CreateNewVendor(CopyStr(VendorText, 1, MaxStrLen(Vendor.Name)), ShowVendorCard));
                    end
                else
                    exit('');
            Vendor.Reset();
            NoFiltersApplied := true;
        end;

        if ShowVendorCard then
            VendorNo := PickVendor(Vendor, NoFiltersApplied)
        else
            exit('');

        if VendorNo <> '' then
            exit(VendorNo);

        Error(SelectVendorErr);
    end;

    local procedure MarkVendorsWithSimilarName(var Vendor: Record Vendor; VendorText: Text)
    var
        TypeHelper: Codeunit "Type Helper";
        VendorCount: Integer;
        VendorTextLenght: Integer;
        Treshold: Integer;
    begin
        if VendorText = '' then
            exit;
        if StrLen(VendorText) > MaxStrLen(Vendor.Name) then
            exit;
        VendorTextLenght := StrLen(VendorText);
        Treshold := VendorTextLenght div 5;
        if Treshold = 0 then
            exit;
        Vendor.Reset();
        Vendor.Ascending(false); // most likely to search for newest Vendors
        OnMarkVendorsWithSimilarNameOnBeforeVendorFindSet(Vendor);
        if Vendor.FindSet() then
            repeat
                VendorCount += 1;
                if Abs(VendorTextLenght - StrLen(Vendor.Name)) <= Treshold then
                    if TypeHelper.TextDistance(UpperCase(VendorText), UpperCase(Vendor.Name)) <= Treshold then
                        Vendor.Mark(true);
            until Vendor.Mark() or (Vendor.Next() = 0) or (VendorCount > 1000);
        Vendor.MarkedOnly(true);
    end;

    local procedure CreateNewVendor(VendorName: Text[100]; ShowVendorCard: Boolean) Result: Code[20]
    var
        Vendor: Record Vendor;
        xRecVendor: Record Vendor;
        VendorTemplMgt: Codeunit "Vendor Templ. Mgt.";
        WorkflowEventHandling: Codeunit "Workflow Event Handling";
        VendorCard: Page "Vendor Card";
        IsHandled: Boolean;
    begin
        IsHandled := false;
        OnBeforeCreateNewVendor(VendorName, ShowVendorCard, Result, IsHandled);
        if IsHandled then
            exit(Result);

        if not VendorTemplMgt.InsertVendorFromTemplate(Vendor) then
            Error(SelectVendorErr);

        Vendor.Name := VendorName;
        Vendor.Modify(true);

        WorkflowEventHandling.RunWorkflowOnVendorChanged(Vendor, xRecVendor, false);

        Commit();
        if not ShowVendorCard then
            exit(Vendor."No.");
        Vendor.SetRange("No.", Vendor."No.");
        VendorCard.SetTableView(Vendor);
        if not (VendorCard.RunModal() = ACTION::OK) then
            Error(SelectVendorErr);

        exit(Vendor."No.");
    end;

    local procedure PickVendor(var Vendor: Record Vendor; NoFiltersApplied: Boolean): Code[20]
    var
        VendorList: Page "Vendor List";
    begin
        if not NoFiltersApplied then
            MarkVendorsByFilters(Vendor);

        VendorList.SetTableView(Vendor);
        VendorList.SetRecord(Vendor);
        VendorList.LookupMode := true;
        if VendorList.RunModal() = ACTION::LookupOK then
            VendorList.GetRecord(Vendor)
        else
            Clear(Vendor);

        exit(Vendor."No.");
    end;

    procedure SelectVendor(var Vendor: Record Vendor): Boolean
    var
        VendorLookup: Page "Vendor Lookup";
        PreviousVendorCode: Code[20];
        Result: Boolean;
    begin
        VendorLookup.SetTableView(Vendor);
        VendorLookup.SetRecord(Vendor);
        VendorLookup.LookupMode := true;
        PreviousVendorCode := Vendor."No.";

        VendorLookup.RunModal();
        VendorLookup.GetRecord(Vendor);
        Result := Vendor."No." <> PreviousVendorCode;

        if not Result then
            Clear(Vendor);

        exit(Result);
    end;


    local procedure MarkVendorsByFilters(var Vendor: Record Vendor)
    begin
        if Vendor.FindSet() then
            repeat
                Vendor.Mark(true);
            until Vendor.Next() = 0;
        if Vendor.FindFirst() then;
        Vendor.MarkedOnly := true;
    end;

    procedure OpenVendorLedgerEntries(FilterOnDueEntries: Boolean)
    var
        DetailedVendorLedgEntry: Record "Detailed Vendor Ledg. Entry";
        VendorLedgerEntry: Record "Vendor Ledger Entry";
        IsHandled: Boolean;
    begin
        OnBeforeOpenVendorLedgerEntries(Rec, DetailedVendorLedgEntry);
        DetailedVendorLedgEntry.SetRange("Vendor No.", "No.");
        CopyFilter("Global Dimension 1 Filter", DetailedVendorLedgEntry."Initial Entry Global Dim. 1");
        CopyFilter("Global Dimension 2 Filter", DetailedVendorLedgEntry."Initial Entry Global Dim. 2");
        if FilterOnDueEntries and (GetFilter("Date Filter") <> '') then begin
            CopyFilter("Date Filter", DetailedVendorLedgEntry."Initial Entry Due Date");
            DetailedVendorLedgEntry.SetFilter("Posting Date", '<=%1', GetRangeMax("Date Filter"));
        end;
        CopyFilter("Currency Filter", DetailedVendorLedgEntry."Currency Code");
        IsHandled := false;
        OnOpenVendorLedgerEntriesOnBeforeDrillDownEntries(DetailedVendorLedgEntry, FilterOnDueEntries, IsHandled);
        if not IsHandled then
            VendorLedgerEntry.DrillDownOnEntries(DetailedVendorLedgEntry);
    end;

    local procedure IsContactUpdateNeeded(): Boolean
    var
        VendorBeforeModify: Record Vendor;
        VendContUpdate: Codeunit "VendCont-Update";
        UpdateNeeded: Boolean;
    begin
        VendorBeforeModify.Copy(xRec);

        if not IsTemporary then begin
            VendorBeforeModify.Get("No.");
            if VendorBeforeModify.SystemRowVersion <> xRec.SystemRowVersion then
                VendorBeforeModify := xRec;
        end;

        UpdateNeeded :=
          (Name <> VendorBeforeModify.Name) or
          ("Search Name" <> VendorBeforeModify."Search Name") or
          ("Name 2" <> VendorBeforeModify."Name 2") or
          (Address <> VendorBeforeModify.Address) or
          ("Address 2" <> VendorBeforeModify."Address 2") or
          (City <> VendorBeforeModify.City) or
          ("Phone No." <> VendorBeforeModify."Phone No.") or
          ("Mobile Phone No." <> VendorBeforeModify."Mobile Phone No.") or
          ("Telex No." <> VendorBeforeModify."Telex No.") or
          ("Territory Code" <> VendorBeforeModify."Territory Code") or
          ("Currency Code" <> VendorBeforeModify."Currency Code") or
          ("Language Code" <> VendorBeforeModify."Language Code") or
          ("Purchaser Code" <> VendorBeforeModify."Purchaser Code") or
          ("Country/Region Code" <> VendorBeforeModify."Country/Region Code") or
          ("Fax No." <> VendorBeforeModify."Fax No.") or
          ("Telex Answer Back" <> VendorBeforeModify."Telex Answer Back") or
          ("Registration Number" <> VendorBeforeModify."Registration Number") or
          ("VAT Registration No." <> VendorBeforeModify."VAT Registration No.") or
          ("Post Code" <> VendorBeforeModify."Post Code") or
          (County <> VendorBeforeModify.County) or
          ("E-Mail" <> VendorBeforeModify."E-Mail") or
          ("Home Page" <> VendorBeforeModify."Home Page");

        if not UpdateNeeded and not IsTemporary then
            UpdateNeeded := VendContUpdate.ContactNameIsBlank("No.");

        if ForceUpdateContact then
            UpdateNeeded := true;

        OnBeforeIsContactUpdateNeeded(Rec, VendorBeforeModify, UpdateNeeded, ForceUpdateContact);
        exit(UpdateNeeded);
    end;

    procedure GetInsertFromContact(): Boolean
    begin
        exit(InsertFromContact);
    end;

    procedure GetInsertFromTemplate(): Boolean
    begin
        exit(InsertFromTemplate);
    end;

    procedure SetInsertFromTemplate(FromTemplate: Boolean)
    begin
        InsertFromTemplate := FromTemplate;
    end;

    procedure SetAddress(VendorAddress: Text[100]; VendorAddress2: Text[50]; VendorPostCode: Code[20]; VendorCity: Text[30]; VendorCounty: Text[30]; VendorCountryCode: Code[10]; VendorContact: Text[100])
    begin
        Address := VendorAddress;
        "Address 2" := VendorAddress2;
        "Post Code" := VendorPostCode;
        City := VendorCity;
        County := VendorCounty;
        "Country/Region Code" := VendorCountryCode;
        UpdateContFromVend.OnModify(Rec);
        Contact := VendorContact;
    end;

    protected procedure SetDefaultPurchaser()
    var
        UserSetup: Record "User Setup";
        IsHandled: Boolean;
    begin
        IsHandled := false;
        OnBeforeSetDefaultPurchaser(Rec, IsHandled);
        if IsHandled then
            exit;

        if not UserSetup.Get(UserId) then
            exit;

        if UserSetup."Salespers./Purch. Code" <> '' then
            Validate("Purchaser Code", UserSetup."Salespers./Purch. Code");
    end;

    protected procedure SetLastModifiedDateTime()
    begin
        "Last Modified Date Time" := CurrentDateTime();
        "Last Date Modified" := Today();

        OnAfterSetLastModifiedDateTime(Rec);
    end;

    procedure ToPriceSource(var PriceSource: Record "Price Source")
    begin
        PriceSource.Init();
        PriceSource."Price Type" := PriceSource."Price Type"::Purchase;
        PriceSource.Validate("Source Type", PriceSource."Source Type"::Vendor);
        PriceSource.Validate("Source No.", "No.");
    end;

    procedure VATRegistrationValidation()
    var
        VATRegistrationLog: Record "VAT Registration Log";
        VATRegistrationNoFormat: Record "VAT Registration No. Format";
        VATRegNoSrvConfig: Record "VAT Reg. No. Srv Config";
        VATRegistrationLogMgt: Codeunit "VAT Registration Log Mgt.";
        ResultRecordRef: RecordRef;
        ApplicableCountryCode: Code[10];
        IsHandled: Boolean;
        LogNotVerified: Boolean;
    begin
        IsHandled := false;
        OnBeforeVATRegistrationValidation(Rec, IsHandled, CurrFieldNo);
        if IsHandled then
            exit;

        if not VATRegistrationNoFormat.Test("VAT Registration No.", "Country/Region Code", "No.", DATABASE::Vendor) then
            exit;

        LogNotVerified := true;
        if ("Country/Region Code" <> '') or (VATRegistrationNoFormat."Country/Region Code" <> '') then begin
            ApplicableCountryCode := "Country/Region Code";
            if ApplicableCountryCode = '' then
                ApplicableCountryCode := VATRegistrationNoFormat."Country/Region Code";
            if VATRegNoSrvConfig.VATRegNoSrvIsEnabled() then begin
                LogNotVerified := false;
                VATRegistrationLogMgt.ValidateVATRegNoWithVIES(
                    ResultRecordRef, Rec, "No.", VATRegistrationLog."Account Type"::Vendor.AsInteger(), ApplicableCountryCode);
                ResultRecordRef.SetTable(Rec);
            end;
        end;

        if LogNotVerified then
            VATRegistrationLogMgt.LogVendor(Rec);
    end;

    procedure UpdateCurrencyId()
    var
        Currency: Record Currency;
    begin
        if "Currency Code" = '' then begin
            Clear("Currency Id");
            exit;
        end;

        Currency.SetLoadFields(SystemId);
        if not Currency.Get("Currency Code") then
            exit;

        "Currency Id" := Currency.SystemId;
    end;

    procedure UpdatePaymentTermsId()
    var
        PaymentTerms: Record "Payment Terms";
    begin
        if "Payment Terms Code" = '' then begin
            Clear("Payment Terms Id");
            exit;
        end;

        PaymentTerms.SetLoadFields(SystemId);
        if not PaymentTerms.Get("Payment Terms Code") then
            exit;

        "Payment Terms Id" := PaymentTerms.SystemId;
    end;

    procedure UpdatePaymentMethodId()
    var
        PaymentMethod: Record "Payment Method";
    begin
        if "Payment Method Code" = '' then begin
            Clear("Payment Method Id");
            exit;
        end;

        PaymentMethod.SetLoadFields(SystemId);
        if not PaymentMethod.Get("Payment Method Code") then
            exit;

        "Payment Method Id" := PaymentMethod.SystemId;
    end;

    procedure SetForceUpdateContact(NewForceUpdateContact: Boolean)
    begin
        ForceUpdateContact := NewForceUpdateContact;
    end;

    local procedure UpdateCurrencyCode()
    var
        Currency: Record Currency;
    begin
        Currency.SetLoadFields(Code);
        if not IsNullGuid("Currency Id") then
            Currency.GetBySystemId("Currency Id");

        Validate("Currency Code", Currency.Code);
    end;

    local procedure UpdatePaymentTermsCode()
    var
        PaymentTerms: Record "Payment Terms";
    begin
        PaymentTerms.SetLoadFields(Code);
        if not IsNullGuid("Payment Terms Id") then
            PaymentTerms.GetBySystemId("Payment Terms Id");

        Validate("Payment Terms Code", PaymentTerms.Code);
    end;

    procedure FindVendorByVATRegistrationNo(VATRegistrationNo: Text[20]): Code[20]
    var
        Vendor: Record Vendor;
        VATRegistrationNoFilterTxt: Label '*%1', Comment = '%1 - Filter value', Locked = true;
    begin
        Vendor.SetLoadFields("VAT Registration No.", "Country/Region Code");
        Vendor.SetFilter("VAT Registration No.", StrSubstNo(VATRegistrationNoFilterTxt, CopyStr(VATRegistrationNo, 1, MaxStrLen(VATRegistrationNo))));
        if Vendor.FindSet() then
            repeat
                if ExtractVatRegNo(Vendor."VAT Registration No.", Vendor."Country/Region Code") = ExtractVatRegNo(VATRegistrationNo, Vendor."Country/Region Code") then
                    exit(Vendor."No.");
            until Vendor.Next() = 0;
    end;

    local procedure ExtractVatRegNo(VatRegNo: Text; CountryRegionCode: Text): Text
    var
        CompanyInformation: Record Microsoft.Foundation.Company."Company Information";
    begin
        if CountryRegionCode = '' then begin
            CompanyInformation.Get();
            CountryRegionCode := CompanyInformation."Country/Region Code";
        end;
        VatRegNo := UpperCase(VatRegNo);
        VatRegNo := DelChr(VatRegNo, '=', DelChr(VatRegNo, '=', 'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789'));
        if StrPos(VatRegNo, UpperCase(CountryRegionCode)) = 1 then
            VatRegNo := DelStr(VatRegNo, 1, StrLen(CountryRegionCode));
        exit(VatRegNo);
    end;


    local procedure UpdatePaymentMethodCode()
    var
        PaymentMethod: Record "Payment Method";
    begin
        PaymentMethod.SetLoadFields(Code);
        if not IsNullGuid("Payment Method Id") then
            PaymentMethod.GetBySystemId("Payment Method Id");

        Validate("Payment Method Code", PaymentMethod.Code);
    end;

    procedure UpdateReferencedIds()
    var
        GraphMgtGeneralTools: Codeunit "Graph Mgt - General Tools";
    begin
        if IsTemporary then
            exit;

        if not GraphMgtGeneralTools.IsApiEnabled() then
            exit;

        UpdateCurrencyId();
        UpdatePaymentTermsId();
        UpdatePaymentMethodId();
    end;

    procedure UpdateReferencedIds(var PrevVendor: Record Vendor)
    var
        GraphMgtGeneralTools: Codeunit "Graph Mgt - General Tools";
    begin
        if IsTemporary then
            exit;

        if not GraphMgtGeneralTools.IsApiEnabled() then
            exit;

        if Rec."Currency Code" <> PrevVendor."Currency Code" then
            UpdateCurrencyId();
        if Rec."Payment Terms Code" <> PrevVendor."Payment Terms Code" then
            UpdatePaymentTermsId();
        if Rec."Payment Method Code" <> PrevVendor."Payment Method Code" then
            UpdatePaymentMethodId();
    end;

    procedure GetReferencedIds(var TempField: Record "Field" temporary)
    var
        DataTypeManagement: Codeunit "Data Type Management";
    begin
        DataTypeManagement.InsertFieldToBuffer(TempField, DATABASE::Vendor, FieldNo("Currency Id"));
        DataTypeManagement.InsertFieldToBuffer(TempField, DATABASE::Vendor, FieldNo("Payment Terms Id"));
        DataTypeManagement.InsertFieldToBuffer(TempField, DATABASE::Vendor, FieldNo("Payment Method Id"));
    end;

    local procedure ValidatePurchaserCode()
    begin
        if "Purchaser Code" <> '' then
            if SalespersonPurchaser.Get("Purchaser Code") then
                if SalespersonPurchaser.VerifySalesPersonPurchaserPrivacyBlocked(SalespersonPurchaser) then
                    Error(SalespersonPurchaser.GetPrivacyBlockedGenericText(SalespersonPurchaser, false))
    end;

    procedure CheckAllowMultiplePostingGroups()
    var
        IsHandled: Boolean;
    begin
        OnBeforeCheckAllowMultiplePostingGroups(IsHandled);
        if IsHandled then
            exit;

        PurchSetup.Get();
        if PurchSetup."Allow Multiple Posting Groups" then
            TestField("Allow Multiple Posting Groups");
    end;

    local procedure UpdateFormatRegion();
    var
        Language: Record Language;
        LanguageSelection: Record "Language Selection";
    begin
        if (Rec."Format Region" <> '') then
            exit;
        if not Language.Get("Language Code") then
            exit;

        LanguageSelection.SetRange("Language ID", Language."Windows Language ID");
        if LanguageSelection.FindFirst() then
            Rec.Validate("Format Region", LanguageSelection."Language Tag");
    end;

    [InherentPermissions(PermissionObjectType::TableData, Database::"My Vendor", 'rm')]
    local procedure UpdateMyVendor(CallingFieldNo: Integer)
    var
        MyVendor: Record "My Vendor";
    begin
        case CallingFieldNo of
            FieldNo(Name):
                begin
                    MyVendor.SetRange("Vendor No.", "No.");
                    if not MyVendor.IsEmpty() then
                        MyVendor.ModifyAll(Name, Name);
                end;
            FieldNo("Phone No."):
                begin
                    MyVendor.SetRange("Vendor No.", "No.");
                    if not MyVendor.IsEmpty() then
                        MyVendor.ModifyAll("Phone No.", "Phone No.");
                end;
        end;
    end;

    procedure FormatVATRegistrationNo(VATRegistrationNo: Text; CountryCode: Code[10]): Text
    var
        CountryRegion: Record "Country/Region";
    begin
        if VATRegistrationNo = '' then
            exit;

        VATRegistrationNo := DelChr(VATRegistrationNo);

        if CountryRegion.Get(CountryCode) and (CountryRegion."ISO Code" <> '') then
            if StrPos(VATRegistrationNo, CountryRegion."ISO Code") <> 1 then
                VATRegistrationNo := CountryRegion."ISO Code" + VATRegistrationNo;

        exit(VATRegistrationNo);
    end;

    [IntegrationEvent(false, false)]
    local procedure OnAfterHasAddress(Vendor: Record Vendor; var Result: Boolean)
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnAfterValidateCity(var Vendor: Record Vendor; xVendor: Record Vendor)
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnAfterValidateNo(var Vendor: Record Vendor; xVendor: Record Vendor)
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnAfterValidatePostCode(var Vendor: Record Vendor; xVendor: Record Vendor)
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnAfterValidateShortcutDimCode(var Vendor: Record Vendor; xVendor: Record Vendor; FieldNumber: Integer; var ShortcutDimCode: Code[20])
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnAfterLookupCity(var Vendor: Record Vendor; var PostCodeRec: Record "Post Code")
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnAfterLookupPostCode(var Vendor: Record Vendor; var PostCodeRec: Record "Post Code")
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnAfterOnInsert(var Vendor: Record Vendor)
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnAssistEditOnBeforeExit(var Vendor: Record Vendor)
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnBeforeIsContactUpdateNeeded(Vendor: Record Vendor; xVendor: Record Vendor; var UpdateNeeded: Boolean; ForceUpdateContact: Boolean)
    begin
    end;

    local procedure IsOnBeforeCheckBlockedVendHandled(Vendor: Record Vendor; Source: Option Journal,Document; DocType: Enum "Gen. Journal Document Type"; Transaction: Boolean) IsHandled: Boolean
    begin
        OnBeforeCheckBlockedVend(Vendor, Source, DocType.AsInteger(), Transaction, IsHandled)
    end;

    [IntegrationEvent(false, false)]
    local procedure OnBeforeCheckBlockedVend(Vendor: Record Vendor; Source: Option Journal,Document; DocType: Option; Transaction: Boolean; var IsHandled: Boolean)
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnBeforeCheckOutstandingPurchaseDocuments(Vendor: Record Vendor; var IsHandled: Boolean)
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnBeforeCreateNewVendor(VendorName: Text[100]; ShowVendorCard: Boolean; var Result: Code[20]; var IsHandled: Boolean)
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnBeforeGetVendorNoOpenCard(VendorText: Text; ShowVendorCard: Boolean; var VendorNo: Code[20]; var IsHandled: Boolean; var ShowCreateVendorOption: Boolean)
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnBeforeCalcOverdueBalance(var Vendor: Record Vendor; var OverdueBalance: Decimal; var IsHandled: Boolean)
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnBeforeGetInvoicedPrepmtAmountLCY(var Vendor: Record Vendor; var InvoicedPrepmtAmountLCY: Decimal; var IsHandled: Boolean)
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnBeforeGetTotalAmountLCY(var Vendor: Record Vendor; var TotalAmountLCY: Decimal; var IsHandled: Boolean)
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnAfterSetLastModifiedDateTime(var Vendor: Record Vendor)
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnBeforeOnInsert(var Vendor: Record Vendor; var IsHandled: Boolean)
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnBeforeOnRename(var Vendor: Record Vendor; xVendor: Record Vendor; var IsHandled: Boolean)
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnBeforeOpenVendorLedgerEntries(var Vendor: Record Vendor; var DetailedVendorLedgEntry: Record "Detailed Vendor Ledg. Entry")
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnBeforeLookupCity(var Vendor: Record Vendor; var PostCodeRec: Record "Post Code")
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnBeforeLookupPostCode(var Vendor: Record Vendor; var PostCodeRec: Record "Post Code")
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnBeforeSetDefaultPurchaser(var Vendor: Record Vendor; var IsHandled: Boolean)
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnBeforeValidateCity(var Vendor: Record Vendor; var PostCodeRec: Record "Post Code"; CurrentFieldNo: Integer; var IsHandled: Boolean)
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnBeforeValidatePostCode(var Vendor: Record Vendor; var PostCodeRec: Record "Post Code"; CurrentFieldNo: Integer; var IsHandled: Boolean)
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnBeforeValidateVATRegistrationNo(var Rec: Record "Vendor"; xRec: Record "Vendor"; CurrFieldNo: Integer; var IsHandled: Boolean)
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnBeforeValidateShortcutDimCode(var Vendor: Record Vendor; var xVendor: Record Vendor; FieldNumber: Integer; var ShortcutDimCode: Code[20]; var IsHandled: Boolean)
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnBeforeVATRegistrationValidation(var Vendor: Record Vendor; var IsHandled: Boolean; CurrFieldNo: Integer)
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnGetVendorNoOpenCardOnBeforeVendorFindSet(var Vendor: Record Vendor)
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnGetVendorNoOpenCardOnAfterVendorSetFilterFromStart(var Vendor: Record Vendor)
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnGetVendorNoOpenCardOnAfterSetVendorWithoutQuote(var Vendor: Record Vendor)
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnGetVendorNoOpenCardonAfterSetvendorFilters(var Vendor: Record Vendor; var VendorFilterContains: Text)
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnMarkVendorsWithSimilarNameOnBeforeVendorFindSet(var Vendor: Record Vendor)
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnBeforeShowContact(var Vendor: Record Vendor)
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnShowContactOnAfterCalcShouldExit(var Vendor: Record Vendor; var ContactPageID: Integer; var ShouldExit: Boolean)
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnShowContactOnBeforeOpenContactCard(var Contact: Record Contact; var ContactPageID: Integer)
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnShowContactOnBeforeOpenContactList(var Contact: Record Contact; var ContactPageID: Integer)
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnGetBalanceAsCustomerOnBeforeCalcBalance(var Customer: Record Customer)
    begin
    end;

    [Scope('OnPrem')]
    procedure ValidatePricesIncludingVATOnAfterGetVATPostingSetup(var VATPostingSetup: Record "VAT Posting Setup")
    begin
        OnValidatePricesIncludingVATOnAfterGetVATPostingSetup(VATPostingSetup);
    end;

    [IntegrationEvent(false, false)]
    local procedure OnValidatePricesIncludingVATOnAfterGetVATPostingSetup(var VATPostingSetup: Record "VAT Posting Setup")
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnBeforeValidateRegistrationNumber(var Vendor: Record Vendor; var IsHandled: Boolean)
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnBeforeCheckAllowMultiplePostingGroups(var IsHandled: Boolean)
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnGetVendorNoOpenCardOnAfterMarkCustomersWithSimilarName(var Vendor: Record Vendor)
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnGetVendorNoOpenCardOnBeforeSelectVendor(var Vendor: Record Vendor)
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnOpenVendorLedgerEntriesOnBeforeDrillDownEntries(var DetailedVendorLedgEntry: Record "Detailed Vendor Ledg. Entry"; FilterOnDueEntries: Boolean; var IsHandled: Boolean)
    begin
    end;

}