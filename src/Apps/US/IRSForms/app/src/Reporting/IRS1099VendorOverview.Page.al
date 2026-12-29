// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Finance.VAT.Reporting;

using Microsoft.Foundation.Company;
using Microsoft.Purchases.Vendor;

page 10072 "IRS 1099 Vendor Overview"
{
    PageType = List;
    SourceTable = "IRS 1099 Vend. Form Box Buffer";
    SourceTableTemporary = true;
    ApplicationArea = BasicCA, BasicUS;
    UsageCategory = ReportsAndAnalysis;
    InsertAllowed = false;
    DeleteAllowed = false;
    SaveValues = true;

    layout
    {
        area(content)
        {
            group(ReportingPeriod)
            {
                ShowCaption = false;
                field(IRSReportingPeriodNoField; IRSReportingPeriodNo)
                {
                    Caption = 'Reporting Period No.';
                    ToolTip = 'Specifies the reporting period to filter the data.';
                    ApplicationArea = BasicCA, BasicUS;
                    TableRelation = "IRS Reporting Period";
                    ShowMandatory = true;

                    trigger OnValidate()
                    begin
                        FormNoFilter := '';
                        RefreshData();
                    end;
                }
                field(VendorNoFilterField; VendorNoFilter)
                {
                    Caption = 'Vendor No. Filter';
                    ToolTip = 'Specifies the vendor to calculate amounts for. Leave blank to include all vendors.';
                    TableRelation = Vendor;

                    trigger OnValidate()
                    begin
                        RefreshData();
                    end;
                }
                field(FormNoFilterField; FormNoFilter)
                {
                    Caption = 'Form No. Filter';
                    ToolTip = 'Specifies the form to calculate amounts for. Leave blank to include all forms in the reporting period.';
                    TableRelation = "IRS 1099 Form"."No.";

                    trigger OnLookup(var Text: Text): Boolean
                    var
                        IRS1099Form: Record "IRS 1099 Form";
                        IRS1099Forms: Page "IRS 1099 Forms";
                    begin
                        CheckReportingPeriod();
                        IRS1099Form.SetRange("Period No.", IRSReportingPeriodNo);
                        IRS1099Forms.SetTableView(IRS1099Form);
                        IRS1099Forms.LookupMode(true);
                        if IRS1099Forms.RunModal() <> Action::LookupOK then
                            exit(false);
                        IRS1099Forms.GetRecord(IRS1099Form);
                        Text := IRS1099Form."No.";
                        exit(true);
                    end;

                    trigger OnValidate()
                    var
                        IRS1099Form: Record "IRS 1099 Form";
                    begin
                        CheckReportingPeriod();
                        if FormNoFilter <> '' then
                            IRS1099Form.Get(IRSReportingPeriodNo, FormNoFilter);
                        RefreshData();
                    end;
                }
            }
            repeater(Group)
            {
                Editable = false;
                field("Vendor No."; Rec."Vendor No.")
                {
                    Tooltip = 'Specifies the vendor number.';
                }
                field("Form No."; Rec."Form No.")
                {
                    Tooltip = 'Specifies the number of the 1099 form.';
                }
                field("Form Box No."; Rec."Form Box No.")
                {
                    Tooltip = 'Specifies the number of the 1099 form box.';
                }
                field(Amount; Rec.Amount)
                {
                    Caption = 'Calculated Amount';
                    Tooltip = 'Specifies the amount calculated from applied payments and refunds posted in the selected reporting period. Invoice posting dates can belong to earlier periods. Adjustments and manual changes on form documents aren''t included.';

                    trigger OnDrillDown()
                    begin
                        ShowRelatedVendorLedgerEntries();
                    end;
                }
                field("Reporting Amount"; Rec."Reporting Amount")
                {
                    ToolTip = 'Specifies the calculated amount plus vendor form-box adjustments for the selected reporting period. Manual changes on generated form documents aren''t included.';
                    Visible = false;
                }
                field("Period No."; Rec."Period No.")
                {
                    Caption = 'Reporting Period No.';
                    ToolTip = 'Specifies the reporting period used to calculate the amounts on this row.';
                    Visible = false;
                }
                field(VendorName; Vendor.Name)
                {
                    Caption = 'Vendor Name';
                    ToolTip = 'Specifies the vendor name.';
                    Visible = false;
                }
                field(VendorName2; Vendor."Name 2")
                {
                    Caption = 'Vendor Name 2';
                    ToolTip = 'Specifies additional vendor name information.';
                    Visible = false;
                }
                field(VendorAddress; Vendor.Address)
                {
                    Caption = 'Vendor Address';
                    ToolTip = 'Specifies the vendor address.';
                    Visible = false;
                }
                field(VendorAddress2; Vendor."Address 2")
                {
                    Caption = 'Vendor Address 2';
                    ToolTip = 'Specifies additional vendor address information.';
                    Visible = false;
                }
                field(VendorCity; Vendor.City)
                {
                    Caption = 'Vendor City';
                    ToolTip = 'Specifies the vendor city.';
                    Visible = false;
                }
                field(VendorState; Vendor.County)
                {
                    Caption = 'Vendor State';
                    ToolTip = 'Specifies the vendor state or province.';
                    Visible = false;
                }
                field(VendorPostCode; Vendor."Post Code")
                {
                    Caption = 'Vendor ZIP Code';
                    ToolTip = 'Specifies the vendor ZIP or postal code.';
                    Visible = false;
                }
                field(VendorCountryRegionCode; Vendor."Country/Region Code")
                {
                    Caption = 'Vendor Country/Region Code';
                    ToolTip = 'Specifies the vendor country or region.';
                    Visible = false;
                }
                field(VendorFederalIDNo; Vendor."Federal ID No.")
                {
                    Caption = 'Vendor Federal ID No.';
                    ToolTip = 'Specifies the vendor federal tax identification number.';
                    Visible = false;
                }
                field(CompanyName; CompanyInformation.Name)
                {
                    Caption = 'Company Name';
                    ToolTip = 'Specifies the company name.';
                    Visible = false;
                }
                field(CompanyName2; CompanyInformation."Name 2")
                {
                    Caption = 'Company Name 2';
                    ToolTip = 'Specifies additional company name information.';
                    Visible = false;
                }
                field(CompanyAddress; CompanyInformation.Address)
                {
                    Caption = 'Company Address';
                    ToolTip = 'Specifies the company address.';
                    Visible = false;
                }
                field(CompanyAddress2; CompanyInformation."Address 2")
                {
                    Caption = 'Company Address 2';
                    ToolTip = 'Specifies additional company address information.';
                    Visible = false;
                }
                field(CompanyCity; CompanyInformation.City)
                {
                    Caption = 'Company City';
                    ToolTip = 'Specifies the company city.';
                    Visible = false;
                }
                field(CompanyState; CompanyInformation.County)
                {
                    Caption = 'Company State';
                    ToolTip = 'Specifies the company state or province.';
                    Visible = false;
                }
                field(CompanyPostCode; CompanyInformation."Post Code")
                {
                    Caption = 'Company ZIP Code';
                    ToolTip = 'Specifies the company ZIP or postal code.';
                    Visible = false;
                }
                field(CompanyCountryRegionCode; CompanyInformation."Country/Region Code")
                {
                    Caption = 'Company Country/Region Code';
                    ToolTip = 'Specifies the company country or region.';
                    Visible = false;
                }
                field(CompanyFederalIDNo; CompanyInformation."Federal ID No.")
                {
                    Caption = 'Company Federal ID No.';
                    ToolTip = 'Specifies the company federal tax identification number.';
                    Visible = false;
                }
            }
        }
    }

    var
        TempVendFormBoxBuffer: Record "IRS 1099 Vend. Form Box Buffer" temporary;
        Vendor: Record Vendor;
        CompanyInformation: Record "Company Information";
        IRSReportingPeriodNo: Code[20];
        VendorNoFilter: Code[20];
        FormNoFilter: Code[20];
        PeriodNotSpecifiedErr: Label 'Select a reporting period before selecting a form.';

    trigger OnOpenPage()
    var
        IRSReportingPeriodRecord: Record "IRS Reporting Period";
        IRS1099Form: Record "IRS 1099 Form";
        IRSReportingPeriod: Codeunit "IRS Reporting Period";
    begin
        if not IRSReportingPeriodRecord.Get(IRSReportingPeriodNo) then begin
            IRSReportingPeriodNo := IRSReportingPeriod.GetReportingPeriod(WorkDate());
            FormNoFilter := '';
        end;
        if (VendorNoFilter <> '') and not Vendor.Get(VendorNoFilter) then
            VendorNoFilter := '';
        if (FormNoFilter <> '') and not IRS1099Form.Get(IRSReportingPeriodNo, FormNoFilter) then
            FormNoFilter := '';
        CompanyInformation.Get();
        RefreshData();
    end;

    trigger OnAfterGetRecord()
    begin
        Vendor.SetLoadFields(Name, "Name 2", Address, "Address 2", "City", County, "Post Code", "Country/Region Code", "Federal ID No.");
        if not Vendor.Get(Rec."Vendor No.") then
            Clear(Vendor);
    end;

    local procedure RefreshData()
    var
        TempIRS1099CalcParameters: Record "IRS 1099 Calc. Params";
        IRSFormsFacade: Codeunit "IRS Forms Facade";
        NoDataForSelectedPeriodMsg: Label 'No data found for the selected reporting period and filters.';
    begin
        ClearData();
        if IRSReportingPeriodNo = '' then
            exit;
        CheckReportingPeriod();
        TempIRS1099CalcParameters."Period No." := IRSReportingPeriodNo;
        TempIRS1099CalcParameters."Vendor No." := VendorNoFilter;
        TempIRS1099CalcParameters."Form No." := FormNoFilter;
        TempIRS1099CalcParameters."Collect Details" := true;
        IRSFormsFacade.GetVendorFormBoxAmount(TempVendFormBoxBuffer, TempIRS1099CalcParameters);
        TempVendFormBoxBuffer.SetRange("Buffer Type", TempVendFormBoxBuffer."Buffer Type"::Amount);
        if not TempVendFormBoxBuffer.FindSet() then begin
            Message(NoDataForSelectedPeriodMsg);
            exit;
        end;
        repeat
            Rec := TempVendFormBoxBuffer;
            Rec.Insert();
        until TempVendFormBoxBuffer.Next() = 0;
        Rec.Reset();
        if Rec.FindFirst() then;
        CurrPage.Update(false);
    end;

    local procedure ClearData()
    begin
        Rec.Reset();
        Rec.DeleteAll();
        TempVendFormBoxBuffer.Reset();
        TempVendFormBoxBuffer.DeleteAll();
        Clear(Vendor);
        CurrPage.Update(false);
    end;

    local procedure CheckReportingPeriod()
    var
        IRSReportingPeriod: Record "IRS Reporting Period";
    begin
        if IRSReportingPeriodNo = '' then
            Error(PeriodNotSpecifiedErr);
        IRSReportingPeriod.Get(IRSReportingPeriodNo);
    end;

    local procedure ShowRelatedVendorLedgerEntries()
    var
        TempIRS1099FormDocLineDetail: Record "IRS 1099 Form Doc. Line Detail" temporary;
    begin
        TempVendFormBoxBuffer.Reset();
        TempVendFormBoxBuffer.SetRange("Parent Entry No.", Rec."Entry No.");
        TempVendFormBoxBuffer.SetRange("Buffer Type", TempVendFormBoxBuffer."Buffer Type"::"Ledger Entry");
        if not TempVendFormBoxBuffer.FindSet() then
            exit;
        repeat
            TempIRS1099FormDocLineDetail.Init();
            TempIRS1099FormDocLineDetail."Vendor Ledger Entry No." := TempVendFormBoxBuffer."Vendor Ledger Entry No.";
            TempIRS1099FormDocLineDetail."Calculated Amount" := TempVendFormBoxBuffer."Calculated Amount";
            TempIRS1099FormDocLineDetail.Insert();
        until TempVendFormBoxBuffer.Next() = 0;
        Page.RunModal(Page::"IRS 1099 Form Doc Line Details", TempIRS1099FormDocLineDetail);
    end;
}