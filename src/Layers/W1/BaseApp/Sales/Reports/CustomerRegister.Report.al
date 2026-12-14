// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Sales.Reports;

/// <summary>
/// Displays customer ledger entries grouped by G/L register showing posting details and amounts.
/// </summary>

using Microsoft.Finance.GeneralLedger.Ledger;
using Microsoft.Sales.Customer;
using Microsoft.Sales.Receivables;

report 103 "Customer Register"
{
    ApplicationArea = Basic, Suite;
    Caption = 'Customer Register';
    ToolTip = 'View posted customer ledger entries divided into, and sorted according to, registers. By using a filter, you can select exactly the entries in the registers that you need to see. If you have created many entries and you do not set a filter, the report will print a large amount of information.';
    UsageCategory = ReportsAndAnalysis;
    DefaultRenderingLayout = RDLCLayout;

    dataset
    {
        dataitem("G/L Register"; "G/L Register")
        {
            DataItemTableView = sorting("No.");
            PrintOnlyIfDetail = true;
            RequestFilterFields = "No.";
            column(COMPANYNAME; COMPANYPROPERTY.DisplayName())
            {
            }
            column(PrintAmountsInLCY; PrintAmountsInLCY)
            {
            }
            column(G_L_Register__TABLECAPTION__________GLRegFilter; TableCaption + ': ' + GLRegFilter)
            {
            }
            column(GLRegFilter; GLRegFilter)
            {
            }
            column(G_L_Register__No__; "No.")
            {
            }
            column(CustDebitAmountLCY; CustDebitAmountLCY)
            {
                AutoFormatType = 1;
            }
            column(CustCreditAmountLCY; CustCreditAmountLCY)
            {
                AutoFormatType = 1;
            }
            column(CustAmountLCY; CustAmountLCY)
            {
                AutoFormatType = 1;
            }
            column(Customer_RegisterCaption; Customer_RegisterCaptionLbl)
            {
            }
            column(CurrReport_PAGENOCaption; CurrReport_PAGENOCaptionLbl)
            {
            }
            column(All_amounts_are_in_LCYCaption; All_amounts_are_in_LCYCaptionLbl)
            {
            }
            column(Cust__Ledger_Entry__Posting_Date_Caption; Cust__Ledger_Entry__Posting_Date_CaptionLbl)
            {
            }
            column(Cust__Ledger_Entry__Document_Type_Caption; Cust__Ledger_Entry__Document_Type_CaptionLbl)
            {
            }
            column(Cust__Ledger_Entry__Document_No__Caption; "Cust. Ledger Entry".FieldCaption("Document No."))
            {
            }
            column(Cust__Ledger_Entry_DescriptionCaption; "Cust. Ledger Entry".FieldCaption(Description))
            {
            }
            column(Cust__Ledger_Entry__Customer_No__Caption; "Cust. Ledger Entry".FieldCaption("Customer No."))
            {
            }
            column(Cust_NameCaption; Cust_NameCaptionLbl)
            {
            }
            column(CustAmountCaption; CustAmountCaptionLbl)
            {
            }
            column(Cust__Ledger_Entry__Applies_to_Doc__No__Caption; Cust__Ledger_Entry__Applies_to_Doc__No__CaptionLbl)
            {
            }
            column(Cust__Ledger_Entry__Due_Date_Caption; Cust__Ledger_Entry__Due_Date_CaptionLbl)
            {
            }
            column(Cust__Ledger_Entry__Entry_No__Caption; "Cust. Ledger Entry".FieldCaption("Entry No."))
            {
            }
            column(G_L_Register__No__Caption; G_L_Register__No__CaptionLbl)
            {
            }
            column(RemainingAmountCaption; RemainingAmountCaptionLbl)
            {
            }
            column(OriginalAmountLCYCaption; OriginalAmountLCYCaptionLbl)
            {
            }
            column(CustVATRegistrationNoCaption; Cust.FieldCaption("VAT Registration No."))
            {
            }
            column(TotalCaption; TotalCaptionLbl)
            {
            }
            column(CustDebitAmountLCYCaption; CustDebitAmountLCYCaptionLbl)
            {
            }
            column(CustCreditAmountLCYCaption; CustCreditAmountLCYCaptionLbl)
            {
            }
            column(CustAmountLCYCaption; CustAmountLCYCaptionLbl)
            {
            }
            dataitem("Cust. Ledger Entry"; "Cust. Ledger Entry")
            {
                DataItemTableView = sorting("Entry No.");
                column(Cust__Ledger_Entry__Posting_Date_; Format("Posting Date"))
                {
                }
                column(Cust__Ledger_Entry__Document_Type_; "Document Type")
                {
                }
                column(Cust__Ledger_Entry__Document_No__; "Document No.")
                {
                }
                column(Cust__Ledger_Entry_Description; Description)
                {
                }
                column(Cust__Ledger_Entry__Customer_No__; "Customer No.")
                {
                }
                column(Cust_Name; Cust.Name)
                {
                }
                column(CustAmount; CustAmount)
                {
                    AutoFormatExpression = "Currency Code";
                    AutoFormatType = 1;
                }
                column(Cust__Ledger_Entry__Currency_Code_; "Currency Code")
                {
                    IncludeCaption = true;
                }
                column(Cust__Ledger_Entry__Applies_to_Doc__No__; "Applies-to Doc. No.")
                {
                }
                column(Cust__Ledger_Entry__Due_Date_; Format("Due Date"))
                {
                }
                column(Cust__Ledger_Entry__Entry_No__; "Entry No.")
                {
                }
                column(ExternalDocumentNo; "External Document No.")
                {
                    IncludeCaption = true;
                }
                column(RemainingAmount; RemainingAmount)
                {
                    AutoFormatExpression = "Currency Code";
                    AutoFormatType = 1;
                }
                column(OriginalAmountLCY; OriginalAmountLCY)
                {
                    AutoFormatType = 1;
                }
                column(CustVATRegistrationNo; Cust."VAT Registration No.")
                {
                }
                column(ICPartnerCode; "IC Partner Code")
                {
                    IncludeCaption = true;
                }
                column(CustDebitAmountLCY_Control65; CustDebitAmountLCY)
                {
                    AutoFormatType = 1;
                }
                column(CustCreditAmountLCY_Control68; CustCreditAmountLCY)
                {
                    AutoFormatType = 1;
                }
                column(CustAmountLCY_Control71; CustAmountLCY)
                {
                    AutoFormatType = 1;
                }
                column(CustDebitAmountLCY_Control65Caption; CustDebitAmountLCY_Control65CaptionLbl)
                {
                }
                column(CustCreditAmountLCY_Control68Caption; CustCreditAmountLCY_Control68CaptionLbl)
                {
                }
                column(CustAmountLCY_Control71Caption; CustAmountLCY_Control71CaptionLbl)
                {
                }

                trigger OnAfterGetRecord()
                begin
                    if not Cust.Get("Customer No.") then
                        Cust.Init();

                    DtldCustLedgEntry.SetRange("Cust. Ledger Entry No.", "Entry No.");
                    DtldCustLedgEntry.CalcSums(Amount, "Amount (LCY)", "Debit Amount (LCY)", "Credit Amount (LCY)");

                    if PrintAmountsInLCY then begin
                        CustAmount := DtldCustLedgEntry."Amount (LCY)";
                        "Currency Code" := '';
                    end else
                        CustAmount := DtldCustLedgEntry.Amount;

                    if PrintAmountsInLCY then
                        RemainingAmount := "Remaining Amt. (LCY)"
                    else
                        RemainingAmount := "Remaining Amount";

                    // Per entry, always in LCY, regardless of the Show Amounts in LCY option. Not accumulated like CustAmountLCY.
                    OriginalAmountLCY := DtldCustLedgEntry."Amount (LCY)";
                    CustAmountLCY := DtldCustLedgEntry."Amount (LCY)";
                    CustDebitAmountLCY := DtldCustLedgEntry."Debit Amount (LCY)";
                    CustCreditAmountLCY := DtldCustLedgEntry."Credit Amount (LCY)";

                    if ("Document Type" = "Document Type"::Payment) or ("Document Type" = "Document Type"::Refund) then
                        "Due Date" := 0D;
                end;

                trigger OnPreDataItem()
                begin
                    SetRange("Entry No.", "G/L Register"."From Entry No.", "G/L Register"."To Entry No.");
                    SetFilter("G/L Register No.", '0|%1', "G/L Register"."No.");
                    SetAutoCalcFields("Remaining Amount", "Remaining Amt. (LCY)");
                    ClearAmounts();
                end;
            }

            trigger OnPreDataItem()
            begin
                ClearAmounts();
            end;
        }
    }

    requestpage
    {
        AboutTitle = 'About Customer Register';
        AboutText = 'Review posted customer ledger entries grouped by G/L register. See posting date, document, customer, original and remaining amounts, and the debit, credit, and total amounts in LCY for each register.';
        SaveValues = true;

        layout
        {
            area(content)
            {
                group(Options)
                {
                    Caption = 'Options';
                    field(ShowAmountsInLCY; PrintAmountsInLCY)
                    {
                        ApplicationArea = Basic, Suite;
                        Caption = 'Show Amounts in LCY';
                        ToolTip = 'Specifies if the reported amounts are shown in the local currency.';
                    }
                }
            }
        }

        actions
        {
        }
    }

    rendering
    {
        layout(RDLCLayout)
        {
            Type = RDLC;
            LayoutFile = './Sales/Reports/CustomerRegister.rdlc';
            Summary = 'Report layout made in the legacy RDLC format. Use an RDLC editor to modify the layout.';
        }
        layout(Excel)
        {
            Type = Excel;
            LayoutFile = './Sales/Reports/CustomerRegister.xlsx';
            Caption = 'Customer Register Excel';
            Summary = 'Report layout primarily made for data analysis. Use an Excel editor to modify the layout.';
        }
        layout(WordBody)
        {
            Type = Word;
            Subtype = Body;
            LayoutFile = './Sales/Reports/CustomerRegisterBody.docx';
            Caption = 'Body-only: Customer Register Word';
            Summary = 'Landscape orientated. Lists customer ledger entries grouped by G/L register with posting date, document, customer, original and remaining amounts, and totals in LCY.';
        }
    }

    labels
    {
        CustomerRegisterLabel = 'Customer Register';
        CustomerRegisterPrint = 'Customer Register (Print)', MaxLength = 31, Comment = 'Excel worksheet name.';
        CustomerRegisterAnalysis = 'Customer Register (Analysis)', MaxLength = 31, Comment = 'Excel worksheet name.';
        DataRetrieved = 'Data retrieved:';
        RegisterNoLabel = 'Register No.';
        PostingDateLabel = 'Posting Date';
        DueDateLabel = 'Due Date';
        DocumentTypeLabel = 'Document Type';
        DocumentNoLabel = 'Document No.';
        DescriptionLabel = 'Description';
        CustomerNoLabel = 'Customer No.';
        AppliesToDocNoLabel = 'Applies-to Doc. No.';
        EntryNoLabel = 'Entry No.';
        CustomerNameLabel = 'Name';
        AmountLabel = 'Original Amount';
        RemainingAmountLabel = 'Remaining Amount';
        OriginalAmountLCYLabel = 'Original Amount (LCY)';
        VATRegistrationNoLabel = 'VAT Registration No.';
        DebitLCYLabel = 'Debit (LCY)';
        CreditLCYLabel = 'Credit (LCY)';
        TotalLCYLabel = 'Total (LCY)';
        TotalsLabel = 'Total';
        // About the report labels
        AboutTheReportLabel = 'About the report';
        EnvironmentLabel = 'Environment';
        CompanyLabel = 'Company';
        UserLabel = 'User';
        RunOnLabel = 'Run on';
        ReportNameLabel = 'Report name';
        DocumentationLabel = 'Documentation';
    }

    trigger OnPreReport()
    begin
        GLRegFilter := "G/L Register".GetFilters();
        DtldCustLedgEntry.SetCurrentKey("Cust. Ledger Entry No.", "Entry Type");
        DtldCustLedgEntry.SetRange("Entry Type", DtldCustLedgEntry."Entry Type"::"Initial Entry");
    end;

    var
        Cust: Record Customer;
        DtldCustLedgEntry: Record "Detailed Cust. Ledg. Entry";
        GLRegFilter: Text;
        CustAmount: Decimal;
        RemainingAmount: Decimal;
        OriginalAmountLCY: Decimal;
        CustAmountLCY: Decimal;
        CustDebitAmountLCY: Decimal;
        CustCreditAmountLCY: Decimal;
        PrintAmountsInLCY: Boolean;
        Customer_RegisterCaptionLbl: Label 'Customer Register';
        CurrReport_PAGENOCaptionLbl: Label 'Page';
        All_amounts_are_in_LCYCaptionLbl: Label 'All amounts are in LCY';
        Cust__Ledger_Entry__Posting_Date_CaptionLbl: Label 'Posting Date';
        Cust__Ledger_Entry__Document_Type_CaptionLbl: Label 'Document Type';
        Cust_NameCaptionLbl: Label 'Name';
        CustAmountCaptionLbl: Label 'Original Amount';
        Cust__Ledger_Entry__Applies_to_Doc__No__CaptionLbl: Label 'Applies-to Doc. No.';
        Cust__Ledger_Entry__Due_Date_CaptionLbl: Label 'Due Date';
        G_L_Register__No__CaptionLbl: Label 'Register No.';
        RemainingAmountCaptionLbl: Label 'Remaining Amount';
        OriginalAmountLCYCaptionLbl: Label 'Original Amount (LCY)';
        TotalCaptionLbl: Label 'Total';
        CustDebitAmountLCYCaptionLbl: Label 'Debit (LCY)';
        CustCreditAmountLCYCaptionLbl: Label 'Credit (LCY)';
        CustAmountLCYCaptionLbl: Label 'Total (LCY)';
        CustDebitAmountLCY_Control65CaptionLbl: Label 'Debit (LCY)';
        CustCreditAmountLCY_Control68CaptionLbl: Label 'Credit (LCY)';
        CustAmountLCY_Control71CaptionLbl: Label 'Total (LCY)';

    /// <summary>
    /// Initializes the report request options for the Customer Register report.
    /// </summary>
    /// <param name="ShowAmountInLCY">True to show amounts in local currency.</param>
    procedure InitializeRequest(ShowAmountInLCY: Boolean)
    begin
        PrintAmountsInLCY := ShowAmountInLCY;
    end;

    local procedure ClearAmounts()
    begin
        Clear(CustAmountLCY);
        Clear(CustDebitAmountLCY);
        Clear(CustCreditAmountLCY);
    end;
}

