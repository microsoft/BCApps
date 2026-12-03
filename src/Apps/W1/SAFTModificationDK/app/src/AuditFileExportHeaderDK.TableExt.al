// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Finance.AuditFileExport;

using Microsoft.Finance.GeneralLedger.Setup;
using Microsoft.Foundation.Company;
using Microsoft.Foundation.Period;
using System.Utilities;

tableextension 13688 "Audit File Export Header DK" extends "Audit File Export Header"
{
    fields
    {
        field(13687; "SAF-T Version DK"; Enum "SAF-T Version DK")
        {
            Caption = 'SAF-T Version';
            DataClassification = CustomerContent;

            trigger OnValidate()
            begin
                if "SAF-T Version DK" = xRec."SAF-T Version DK" then
                    exit;
                CheckSAFTVersionCanBeChangedDK(xRec."SAF-T Version DK", "SAF-T Version DK");
                if "SAF-T Version DK" = "SAF-T Version DK"::"SAF-T 1.0" then
                    if IsSAFTVersion21RequiredDK() then
                        Error(SAFTVersion21RequiredErr, GetFiscalYearStartingDateDK("Starting Date"), GetSAFTVersion21StartingDateDK());
            end;
        }
        modify("Starting Date")
        {
            trigger OnAfterValidate()
            begin
                ApplyRequiredSAFTVersionDK(xRec."Starting Date");
            end;
        }
    }

    trigger OnInsert()
    begin
        if "SAF-T Version DK" = "SAF-T Version DK"::"SAF-T 1.0" then
            "SAF-T Version DK" := GetDefaultSAFTVersionDK();
        ApplyRequiredSAFTVersionDK(0D);
    end;

    var
        SAFTVersion21RequiredErr: Label 'SAF-T 2.1 must be used because the fiscal year of the export period starts on %1. SAF-T 1.0 can only be used for fiscal years that start before %2.', Comment = '%1 - starting date of the fiscal year, %2 - date from which SAF-T 2.1 is mandatory';
        SAFTVersionCannotBeChangedErr: Label 'You cannot change the SAF-T version while the export is in progress.';
        ChangeSAFTVersionQst: Label 'The audit files of this export were generated in %1. To get audit files in %2, you must restart the export after you change the version.\\Do you want to change the SAF-T version?', Comment = '%1, %2 - SAF-T version, e.g. SAF-T 1.0';
        DenmarkISOCodeTxt: Label 'DK', Locked = true;
        DanishCurrencyCodeTxt: Label 'DKK', Locked = true;

    /// <summary>
    /// Returns true if the audit file must be exported in the SAF-T 2.1 format because the fiscal year of the export period starts on or after 1 January 2027.
    /// </summary>
    procedure IsSAFTVersion21RequiredDK(): Boolean
    begin
        exit(IsSAFTVersion21RequiredForDateDK("Starting Date"));
    end;

    /// <summary>
    /// Returns the date from which the SAF-T 2.1 format is mandatory. The format is mandatory for fiscal years starting on or after this date.
    /// </summary>
    procedure GetSAFTVersion21StartingDateDK(): Date
    begin
        exit(DMY2Date(1, 1, 2027));
    end;

    /// <summary>
    /// Returns the starting date of the fiscal year that contains the specified date.
    /// If the accounting periods do not cover the specified date, the calendar year is used as the fiscal year.
    /// </summary>
    procedure GetFiscalYearStartingDateDK(ReferenceDate: Date): Date
    var
        AccountingPeriod: Record "Accounting Period";
    begin
        // The fiscal year is only known when the accounting periods continue after the reference date.
        // The calendar year never starts before the actual fiscal year of a date in 2027 or later, so SAF-T 1.0 is never allowed by mistake.
        AccountingPeriod.SetFilter("Starting Date", '>%1', ReferenceDate);
        if AccountingPeriod.IsEmpty() then
            exit(CalcDate('<-CY>', ReferenceDate));
        AccountingPeriod.SetRange("New Fiscal Year", true);
        AccountingPeriod.SetRange("Starting Date", 0D, ReferenceDate);
        if AccountingPeriod.FindLast() then
            exit(AccountingPeriod."Starting Date");
        exit(CalcDate('<-CY>', ReferenceDate));
    end;

    /// <summary>
    /// Returns the SAF-T version that is used by default for new audit file export documents.
    /// </summary>
    procedure GetDefaultSAFTVersionDK(): Enum "SAF-T Version DK"
    var
        AuditFileExportSetup: Record "Audit File Export Setup";
    begin
        AuditFileExportSetup.SetLoadFields("SAF-T Version DK");
        if AuditFileExportSetup.Get() then
            exit(AuditFileExportSetup."SAF-T Version DK");
        exit("SAF-T Version DK"::"SAF-T 1.0");
    end;

    local procedure IsSAFTVersion21RequiredForDateDK(StartingDate: Date): Boolean
    begin
        if StartingDate = 0D then
            exit(false);
        if not IsDanishSAFTExportDK() then
            exit(false);
        exit(GetFiscalYearStartingDateDK(StartingDate) >= GetSAFTVersion21StartingDateDK());
    end;

    local procedure ApplyRequiredSAFTVersionDK(PreviousStartingDate: Date)
    var
        NewSAFTVersion: Enum "SAF-T Version DK";
    begin
        NewSAFTVersion := "SAF-T Version DK";
        if IsSAFTVersion21RequiredDK() then
            NewSAFTVersion := "SAF-T Version DK"::"SAF-T 2.1"
        else
            // SAF-T 2.1 was only used because the previous period required it
            if ("SAF-T Version DK" = "SAF-T Version DK"::"SAF-T 2.1") and IsSAFTVersion21RequiredForDateDK(PreviousStartingDate) then
                NewSAFTVersion := GetDefaultSAFTVersionDK();
        if NewSAFTVersion = "SAF-T Version DK" then
            exit;

        CheckSAFTVersionCanBeChangedDK("SAF-T Version DK", NewSAFTVersion);
        "SAF-T Version DK" := NewSAFTVersion;
    end;

    local procedure CheckSAFTVersionCanBeChangedDK(OldSAFTVersion: Enum "SAF-T Version DK"; NewSAFTVersion: Enum "SAF-T Version DK")
    var
        ConfirmManagement: Codeunit "Confirm Management";
    begin
        case Status of
            Status::"In Progress":
                Error(SAFTVersionCannotBeChangedErr);
            Status::Completed, Status::Failed:
                if not ConfirmManagement.GetResponseOrDefault(StrSubstNo(ChangeSAFTVersionQst, OldSAFTVersion, NewSAFTVersion), true) then
                    Error('');
        end;
    end;

    local procedure IsDanishSAFTExportDK(): Boolean
    var
        AuditFileExportSetup: Record "Audit File Export Setup";
        CompanyInformation: Record "Company Information";
        GeneralLedgerSetup: Record "General Ledger Setup";
        SAFTDataMgt: Codeunit "SAF-T Data Mgt.";
        AuditFileExportFormat: Enum "Audit File Export Format";
    begin
        AuditFileExportSetup.SetLoadFields("Audit File Export Format", "SAF-T Modification");
        if not AuditFileExportSetup.Get() then
            exit(false);
        // A new document gets the export format from the setup when it is inserted
        AuditFileExportFormat := "Audit File Export Format";
        if AuditFileExportFormat = AuditFileExportFormat::None then
            AuditFileExportFormat := AuditFileExportSetup."Audit File Export Format";
        if AuditFileExportFormat <> AuditFileExportFormat::SAFT then
            exit(false);
        if AuditFileExportSetup."SAF-T Modification" <> "SAF-T Modification"::DK then
            exit(false);

        CompanyInformation.SetLoadFields("Country/Region Code");
        if not CompanyInformation.Get() then
            exit(false);
        if CompanyInformation."Country/Region Code" <> '' then
            exit(SAFTDataMgt.GetISOCountryCode(CompanyInformation."Country/Region Code") = DenmarkISOCodeTxt);

        GeneralLedgerSetup.SetLoadFields("LCY Code");
        if not GeneralLedgerSetup.Get() then
            exit(false);
        exit(GeneralLedgerSetup."LCY Code" = DanishCurrencyCodeTxt);
    end;
}
