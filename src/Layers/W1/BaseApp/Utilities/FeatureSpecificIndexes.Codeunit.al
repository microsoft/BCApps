// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Utilities;

using Microsoft.Finance.GeneralLedger.Ledger;
using Microsoft.Finance.SalesTax;
using Microsoft.Finance.VAT.Ledger;
using Microsoft.Finance.VAT.Setup;
using Microsoft.Intercompany.Partner;
using Microsoft.Inventory.Ledger;
using Microsoft.Projects.Project.Job;
using Microsoft.Projects.Resources.Ledger;
using Microsoft.Purchases.Document;
using Microsoft.Purchases.Vendor;
using Microsoft.Sales.Customer;
using Microsoft.Sales.Document;
using Microsoft.Sales.History;
using System.Database;
using System.Diagnostics;
using System.Environment;
using System.Reflection;

/// <summary>
/// Turns off indexes that only a specific feature reads, in companies that don't use the feature,
/// and queues them to be turned on again when the company starts using the feature.
/// </summary>
/// <remarks>
/// The upgrade code turns the indexes off. Inserting the first record of a feature's setup table turns them on again,
/// and the platform creates them in the next maintenance window. The AL keys stay enabled, so administrators can also
/// turn the indexes on or off on the Table Information page. Indexes are only changed on SaaS infrastructure.
/// </remarks>
codeunit 446 "Feature-Specific Indexes"
{
    Access = Internal;
    Permissions = tabledata "Database Index" = r;

    /// <summary>
    /// Turns off the indexes that only the specified feature reads, if the company doesn't use the feature.
    /// </summary>
    /// <param name="Feature">The feature whose indexes to turn off.</param>
    internal procedure DisableIndexesIfFeatureNotUsed(Feature: Enum "Feature With Specific Indexes")
    begin
        if not CanChangeIndexes() then
            exit;

        if IsFeatureUsed(Feature) then
            exit;

        SetFeatureIndexes(Feature, CompanyName(), false);
    end;

    local procedure CanChangeIndexes(): Boolean
    var
        EnvironmentInformation: Codeunit "Environment Information";
    begin
        // Reading the index state through the Database Index table requires the VIEW SERVER STATE permission on SQL Server,
        // which the Business Central server's SQL login often doesn't have outside SaaS, so only change indexes on SaaS infrastructure.
        exit(EnvironmentInformation.IsSaaSInfrastructure());
    end;

    local procedure IsFeatureUsed(Feature: Enum "Feature With Specific Indexes"): Boolean
    var
        ICPartner: Record "IC Partner";
        Job: Record Job;
        TaxJurisdiction: Record "Tax Jurisdiction";
        VATPostingSetup: Record "VAT Posting Setup";
    begin
        // In each case, the indexed fields relate to the setup table, and all code that reads through these indexes starts from a setup record.
        case Feature of
            Feature::Intercompany:
                exit(not ICPartner.IsEmpty());
            Feature::Projects, Feature::"Project Entries and Lines":
                exit(not Job.IsEmpty());
            Feature::"Sales Tax":
                begin
                    if not TaxJurisdiction.IsEmpty() then
                        exit(true);
                    // Tax jurisdictions can be deleted after Sales Tax was posted, but a VAT posting setup that was posted with can't be.
                    VATPostingSetup.SetRange("VAT Calculation Type", VATPostingSetup."VAT Calculation Type"::"Sales Tax");
                    exit(not VATPostingSetup.IsEmpty());
                end;
        end;
    end;

    local procedure SetFeatureIndexes(Feature: Enum "Feature With Specific Indexes"; IndexCompanyName: Text; Enable: Boolean)
    begin
        case Feature of
            Feature::Intercompany:
                SetICPartnerCodeIndexes(IndexCompanyName, Enable);
            Feature::Projects:
                SetProjectIndexes(IndexCompanyName, Enable);
            Feature::"Sales Tax":
                SetSalesTaxIndexes(IndexCompanyName, Enable);
            Feature::"Project Entries and Lines":
                SetProjectEntryAndLineIndexes(IndexCompanyName, Enable);
        end;
    end;

    // Table events instead of OnInsert triggers, so that inserts that skip table triggers (for example, configuration package imports) are also covered.
    // The check and the index changes use the company of the inserted record, which can differ from the session's company.
    // Only the first record can find the indexes turned off. Later records skip the more expensive index check.

    [EventSubscriber(ObjectType::Table, Database::"IC Partner", 'OnAfterInsertEvent', '', false, false)]
    local procedure EnableICPartnerCodeIndexesOnAfterInsertICPartner(RunTrigger: Boolean; var Rec: Record "IC Partner")
    var
        OtherICPartner: Record "IC Partner";
    begin
        if Rec.IsTemporary() then
            exit;

        if not CanChangeIndexes() then
            exit;

        OtherICPartner.ChangeCompany(Rec.CurrentCompany());
        OtherICPartner.SetFilter(Code, '<>%1', Rec.Code);
        if OtherICPartner.IsEmpty() then
            SetFeatureIndexes(Enum::"Feature With Specific Indexes"::Intercompany, Rec.CurrentCompany(), true);
    end;

    [EventSubscriber(ObjectType::Table, Database::Job, 'OnAfterInsertEvent', '', false, false)]
    local procedure EnableProjectIndexesOnAfterInsertJob(RunTrigger: Boolean; var Rec: Record Job)
    var
        OtherJob: Record Job;
    begin
        if Rec.IsTemporary() then
            exit;

        if not CanChangeIndexes() then
            exit;

        OtherJob.ChangeCompany(Rec.CurrentCompany());
        OtherJob.SetFilter("No.", '<>%1', Rec."No.");
        if OtherJob.IsEmpty() then begin
            SetFeatureIndexes(Enum::"Feature With Specific Indexes"::Projects, Rec.CurrentCompany(), true);
            SetFeatureIndexes(Enum::"Feature With Specific Indexes"::"Project Entries and Lines", Rec.CurrentCompany(), true);
        end;
    end;

    [EventSubscriber(ObjectType::Table, Database::"Tax Jurisdiction", 'OnAfterInsertEvent', '', false, false)]
    local procedure EnableSalesTaxIndexesOnAfterInsertTaxJurisdiction(RunTrigger: Boolean; var Rec: Record "Tax Jurisdiction")
    var
        OtherTaxJurisdiction: Record "Tax Jurisdiction";
    begin
        if Rec.IsTemporary() then
            exit;

        if not CanChangeIndexes() then
            exit;

        OtherTaxJurisdiction.ChangeCompany(Rec.CurrentCompany());
        OtherTaxJurisdiction.SetFilter(Code, '<>%1', Rec.Code);
        if OtherTaxJurisdiction.IsEmpty() then
            SetFeatureIndexes(Enum::"Feature With Specific Indexes"::"Sales Tax", Rec.CurrentCompany(), true);
    end;

    local procedure SetICPartnerCodeIndexes(IndexCompanyName: Text; Enable: Boolean)
    var
        GLEntry: Record "G/L Entry";
        Customer: Record Customer;
        Vendor: Record Vendor;
        GLEntryKeyFieldNos: List of [BigInteger];
        CustomerKeyFieldNos: List of [BigInteger];
        VendorKeyFieldNos: List of [BigInteger];
    begin
        GLEntryKeyFieldNos.Add(GLEntry.FieldNo("IC Partner Code"));
        SetIndexes(Database::"G/L Entry", GLEntryKeyFieldNos, IndexCompanyName, Enable);

        CustomerKeyFieldNos.Add(Customer.FieldNo("IC Partner Code"));
        SetIndexes(Database::Customer, CustomerKeyFieldNos, IndexCompanyName, Enable);

        VendorKeyFieldNos.Add(Vendor.FieldNo("IC Partner Code"));
        SetIndexes(Database::Vendor, VendorKeyFieldNos, IndexCompanyName, Enable);
    end;

    local procedure SetProjectIndexes(IndexCompanyName: Text; Enable: Boolean)
    var
        GLEntry: Record "G/L Entry";
        KeyFieldNos: List of [BigInteger];
    begin
        KeyFieldNos.AddRange(GLEntry.FieldNo("G/L Account No."), GLEntry.FieldNo("Job No."), GLEntry.FieldNo("Posting Date"));
        SetIndexes(Database::"G/L Entry", KeyFieldNos, IndexCompanyName, Enable);
    end;

    local procedure SetProjectEntryAndLineIndexes(IndexCompanyName: Text; Enable: Boolean)
    var
        ValueEntry: Record "Value Entry";
        SalesInvoiceLine: Record "Sales Invoice Line";
        SalesCrMemoLine: Record "Sales Cr.Memo Line";
        ResLedgerEntry: Record "Res. Ledger Entry";
        PurchaseLine: Record "Purchase Line";
        SalesLine: Record "Sales Line";
        ValueEntryKeyFieldNos: List of [Integer];
        SalesInvoiceLineJobKeyFieldNos: List of [Integer];
        SalesInvoiceLineContractKeyFieldNos: List of [Integer];
        SalesCrMemoLineContractKeyFieldNos: List of [Integer];
        ResLedgerEntryKeyFieldNos: List of [Integer];
        PurchaseLineKeyFieldNos: List of [Integer];
        SalesLineContractKeyFieldNos: List of [Integer];
    begin
        ValueEntryKeyFieldNos.AddRange(ValueEntry.FieldNo("Job No."), ValueEntry.FieldNo("Job Task No."), ValueEntry.FieldNo("Document No."));
        SetIndexes(Database::"Value Entry", ValueEntryKeyFieldNos, IndexCompanyName, Enable);

        SalesInvoiceLineJobKeyFieldNos.AddRange(SalesInvoiceLine.FieldNo("Job No."), SalesInvoiceLine.FieldNo("Job Task No."));
        SetIndexes(Database::"Sales Invoice Line", SalesInvoiceLineJobKeyFieldNos, IndexCompanyName, Enable);

        SalesInvoiceLineContractKeyFieldNos.Add(SalesInvoiceLine.FieldNo("Job Contract Entry No."));
        SetIndexes(Database::"Sales Invoice Line", SalesInvoiceLineContractKeyFieldNos, IndexCompanyName, Enable);

        SalesCrMemoLineContractKeyFieldNos.Add(SalesCrMemoLine.FieldNo("Job Contract Entry No."));
        SetIndexes(Database::"Sales Cr.Memo Line", SalesCrMemoLineContractKeyFieldNos, IndexCompanyName, Enable);

        ResLedgerEntryKeyFieldNos.Add(ResLedgerEntry.FieldNo("Job No."));
        SetIndexes(Database::"Res. Ledger Entry", ResLedgerEntryKeyFieldNos, IndexCompanyName, Enable);

        PurchaseLineKeyFieldNos.AddRange(PurchaseLine.FieldNo("Document Type"), PurchaseLine.FieldNo("Job No."), PurchaseLine.FieldNo("Job Task No."), PurchaseLine.FieldNo("Document No."));
        SetIndexes(Database::"Purchase Line", PurchaseLineKeyFieldNos, IndexCompanyName, Enable);

        SalesLineContractKeyFieldNos.Add(SalesLine.FieldNo("Job Contract Entry No."));
        SetIndexes(Database::"Sales Line", SalesLineContractKeyFieldNos, IndexCompanyName, Enable);
    end;

    local procedure SetSalesTaxIndexes(IndexCompanyName: Text; Enable: Boolean)
    var
        VATEntry: Record "VAT Entry";
        TypeKeyFieldNos: List of [Integer];
        TaxJurisdictionKeyFieldNos: List of [Integer];
    begin
        TypeKeyFieldNos.AddRange(
            VATEntry.FieldNo(Type), VATEntry.FieldNo(Closed), VATEntry.FieldNo("Tax Jurisdiction Code"), VATEntry.FieldNo("Use Tax"), VATEntry.FieldNo("Posting Date"));
        SetIndexes(Database::"VAT Entry", TypeKeyFieldNos, IndexCompanyName, Enable);

        TaxJurisdictionKeyFieldNos.AddRange(
            VATEntry.FieldNo("Tax Jurisdiction Code"), VATEntry.FieldNo("Tax Group Used"), VATEntry.FieldNo("Tax Type"), VATEntry.FieldNo("Use Tax"), VATEntry.FieldNo("Posting Date"));
        SetIndexes(Database::"VAT Entry", TaxJurisdictionKeyFieldNos, IndexCompanyName, Enable);
    end;

    local procedure SetIndexes(TableId: Integer; KeyFieldNos: List of [Integer]; IndexCompanyName: Text; Enable: Boolean)
    var
        TableKey: Record "Key";
        KeyCompanyName: Text[30];
    begin
        if not FindKey(TableId, KeyFieldNos, TableKey) then
            exit;

        KeyCompanyName := CopyStr(IndexCompanyName, 1, MaxStrLen(KeyCompanyName));

        if TableKey.MaintainSQLIndex then
            SetIndex(TableKey, KeyCompanyName, false, Enable);

        if TableKey.MaintainSIFTIndex then
            SetIndex(TableKey, KeyCompanyName, true, Enable);
    end;

    local procedure SetIndex(TableKey: Record "Key"; KeyCompanyName: Text[30]; IsSift: Boolean; Enable: Boolean)
    var
        IndexManagement: Codeunit "Index Management";
    begin
        // EnableKey and EnableSiftKey aren't no-ops for an index that already exists: the maintenance job drops and recreates it.
        if IsIndexEnabled(TableKey, KeyCompanyName, IsSift) = Enable then
            exit;

        if Enable then begin
            // Enabling is queued by the platform and the index is created in the next maintenance window.
            if IsSift then
                IndexManagement.EnableSiftKey(TableKey, KeyCompanyName)
            else
                IndexManagement.EnableKey(TableKey, KeyCompanyName);
        end else
            if IsSift then
                IndexManagement.DisableSiftKey(TableKey, KeyCompanyName)
            else
                IndexManagement.DisableKey(TableKey, KeyCompanyName);
    end;

    local procedure FindKey(TableId: Integer; KeyFieldNos: List of [Integer]; var TableKey: Record "Key"): Boolean
    var
        RecRef: RecordRef;
        CurrentModuleInfo: ModuleInfo;
        KeyRef: KeyRef;
        KeyNo: Integer;
    begin
        // Key names and numbers differ between localizations, so the key is identified by its fields.
        NavApp.GetCurrentModuleInfo(CurrentModuleInfo);
        RecRef.Open(TableId);
        for KeyNo := 1 to RecRef.KeyCount() do begin
            KeyRef := RecRef.KeyIndex(KeyNo);
            if HasKeyFields(KeyRef, KeyFieldNos) then
                if TableKey.Get(TableId, KeyNo) then
                    if (TableKey."Source App ID" = CurrentModuleInfo.Id()) and not TableKey.Unique and not TableKey.Clustered then
                        exit(true);
        end;

        exit(false);
    end;

    local procedure HasKeyFields(KeyRef: KeyRef; KeyFieldNos: List of [Integer]): Boolean
    var
        FieldIndex: Integer;
    begin
        if KeyRef.FieldCount() <> KeyFieldNos.Count() then
            exit(false);

        for FieldIndex := 1 to KeyRef.FieldCount() do
            if KeyRef.FieldIndex(FieldIndex).Number() <> KeyFieldNos.Get(FieldIndex) then
                exit(false);

        exit(true);
    end;

    local procedure IsIndexEnabled(TableKey: Record "Key"; KeyCompanyName: Text[30]; IsSift: Boolean): Boolean
    var
        DatabaseIndex: Record "Database Index";
        IndexManagement: Codeunit "Index Management";
        IndexName: Text[128];
        Found: Boolean;
    begin
        IndexName := IndexManagement.GetKeyIndexName(TableKey, IsSift);
        // For a SIFT, the platform only returns a row if the SIFT is maintained and isn't turned off, without querying SQL Server.
        if IsSift then
            Found := DatabaseIndex.Get(TableKey.TableNo, IndexName, KeyCompanyName, TableKey."Source App ID", DatabaseIndex."Index Type"::SIFT)
        else
            Found := DatabaseIndex.Get(TableKey.TableNo, IndexName, KeyCompanyName, TableKey."Source App ID", DatabaseIndex."Index Type"::Index);

        exit(Found and DatabaseIndex.Enabled);
    end;
}
