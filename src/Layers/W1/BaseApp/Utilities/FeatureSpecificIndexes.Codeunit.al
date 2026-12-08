// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Utilities;

using Microsoft.Finance.GeneralLedger.Ledger;
using Microsoft.Finance.SalesTax;
using Microsoft.Finance.VAT.Ledger;
using Microsoft.Intercompany.Partner;
using Microsoft.Projects.Project.Job;
using Microsoft.Purchases.Vendor;
using Microsoft.Sales.Customer;
using System.Database;
using System.Diagnostics;
using System.Reflection;

/// <summary>
/// Turns off indexes that only a specific feature reads, in companies that don't use the feature,
/// and queues them to be turned on again when the company starts using the feature.
/// </summary>
/// <remarks>
/// The upgrade code turns the indexes off. Inserting the first record of a feature's setup table turns them on again,
/// and the platform creates them in the next maintenance window. The AL keys stay enabled, so administrators can also
/// turn the indexes on or off on the Table Information page.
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
        if IsFeatureUsed(Feature) then
            exit;

        SetFeatureIndexes(Feature, false);
    end;

    local procedure IsFeatureUsed(Feature: Enum "Feature With Specific Indexes"): Boolean
    var
        ICPartner: Record "IC Partner";
        Job: Record Job;
        TaxJurisdiction: Record "Tax Jurisdiction";
    begin
        // In each case, the indexed fields relate to the setup table, and all code that reads through these indexes starts from a setup record.
        case Feature of
            Feature::Intercompany:
                exit(not ICPartner.IsEmpty());
            Feature::Projects:
                exit(not Job.IsEmpty());
            Feature::"Sales Tax":
                exit(not TaxJurisdiction.IsEmpty());
        end;
    end;

    local procedure SetFeatureIndexes(Feature: Enum "Feature With Specific Indexes"; Enable: Boolean)
    begin
        case Feature of
            Feature::Intercompany:
                SetICPartnerCodeIndexes(Enable);
            Feature::Projects:
                SetProjectIndexes(Enable);
            Feature::"Sales Tax":
                SetSalesTaxIndexes(Enable);
        end;
    end;

    // Table events instead of OnInsert triggers, so that inserts that skip table triggers (for example, configuration package imports) are also covered.
    // Only the first record can find the indexes turned off. Later records skip the more expensive index check.

    [EventSubscriber(ObjectType::Table, Database::"IC Partner", 'OnAfterInsertEvent', '', false, false)]
    local procedure EnableICPartnerCodeIndexesOnAfterInsertICPartner(RunTrigger: Boolean; var Rec: Record "IC Partner")
    var
        OtherICPartner: Record "IC Partner";
    begin
        if Rec.IsTemporary() then
            exit;

        OtherICPartner.SetFilter(Code, '<>%1', Rec.Code);
        if OtherICPartner.IsEmpty() then
            SetFeatureIndexes(Enum::"Feature With Specific Indexes"::Intercompany, true);
    end;

    [EventSubscriber(ObjectType::Table, Database::Job, 'OnAfterInsertEvent', '', false, false)]
    local procedure EnableProjectIndexesOnAfterInsertJob(RunTrigger: Boolean; var Rec: Record Job)
    var
        OtherJob: Record Job;
    begin
        if Rec.IsTemporary() then
            exit;

        OtherJob.SetFilter("No.", '<>%1', Rec."No.");
        if OtherJob.IsEmpty() then
            SetFeatureIndexes(Enum::"Feature With Specific Indexes"::Projects, true);
    end;

    [EventSubscriber(ObjectType::Table, Database::"Tax Jurisdiction", 'OnAfterInsertEvent', '', false, false)]
    local procedure EnableSalesTaxIndexesOnAfterInsertTaxJurisdiction(RunTrigger: Boolean; var Rec: Record "Tax Jurisdiction")
    var
        OtherTaxJurisdiction: Record "Tax Jurisdiction";
    begin
        if Rec.IsTemporary() then
            exit;

        OtherTaxJurisdiction.SetFilter(Code, '<>%1', Rec.Code);
        if OtherTaxJurisdiction.IsEmpty() then
            SetFeatureIndexes(Enum::"Feature With Specific Indexes"::"Sales Tax", true);
    end;

    local procedure SetICPartnerCodeIndexes(Enable: Boolean)
    var
        GLEntry: Record "G/L Entry";
        Customer: Record Customer;
        Vendor: Record Vendor;
        GLEntryKeyFieldNos: List of [Integer];
        CustomerKeyFieldNos: List of [Integer];
        VendorKeyFieldNos: List of [Integer];
    begin
        GLEntryKeyFieldNos.Add(GLEntry.FieldNo("IC Partner Code"));
        SetIndexes(Database::"G/L Entry", GLEntryKeyFieldNos, Enable);

        CustomerKeyFieldNos.Add(Customer.FieldNo("IC Partner Code"));
        SetIndexes(Database::Customer, CustomerKeyFieldNos, Enable);

        VendorKeyFieldNos.Add(Vendor.FieldNo("IC Partner Code"));
        SetIndexes(Database::Vendor, VendorKeyFieldNos, Enable);
    end;

    local procedure SetProjectIndexes(Enable: Boolean)
    var
        GLEntry: Record "G/L Entry";
        KeyFieldNos: List of [Integer];
    begin
        KeyFieldNos.AddRange(GLEntry.FieldNo("G/L Account No."), GLEntry.FieldNo("Job No."), GLEntry.FieldNo("Posting Date"));
        SetIndexes(Database::"G/L Entry", KeyFieldNos, Enable);
    end;

    local procedure SetSalesTaxIndexes(Enable: Boolean)
    var
        VATEntry: Record "VAT Entry";
        TypeKeyFieldNos: List of [Integer];
        TaxJurisdictionKeyFieldNos: List of [Integer];
    begin
        TypeKeyFieldNos.AddRange(
            VATEntry.FieldNo(Type), VATEntry.FieldNo(Closed), VATEntry.FieldNo("Tax Jurisdiction Code"), VATEntry.FieldNo("Use Tax"), VATEntry.FieldNo("Posting Date"));
        SetIndexes(Database::"VAT Entry", TypeKeyFieldNos, Enable);

        TaxJurisdictionKeyFieldNos.AddRange(
            VATEntry.FieldNo("Tax Jurisdiction Code"), VATEntry.FieldNo("Tax Group Used"), VATEntry.FieldNo("Tax Type"), VATEntry.FieldNo("Use Tax"), VATEntry.FieldNo("Posting Date"));
        SetIndexes(Database::"VAT Entry", TaxJurisdictionKeyFieldNos, Enable);
    end;

    local procedure SetIndexes(TableId: Integer; KeyFieldNos: List of [Integer]; Enable: Boolean)
    var
        TableKey: Record "Key";
        CurrentCompanyName: Text[30];
    begin
        if not FindKey(TableId, KeyFieldNos, TableKey) then
            exit;

        CurrentCompanyName := CopyStr(CompanyName(), 1, MaxStrLen(CurrentCompanyName));

        if TableKey.MaintainSQLIndex then
            SetIndex(TableKey, CurrentCompanyName, false, Enable);

        if TableKey.MaintainSIFTIndex then
            SetIndex(TableKey, CurrentCompanyName, true, Enable);
    end;

    local procedure SetIndex(TableKey: Record "Key"; CurrentCompanyName: Text[30]; IsSift: Boolean; Enable: Boolean)
    var
        IndexManagement: Codeunit "Index Management";
    begin
        // EnableKey and EnableSiftKey aren't no-ops for an index that already exists: the maintenance job drops and recreates it.
        if IsIndexEnabled(TableKey, CurrentCompanyName, IsSift) = Enable then
            exit;

        if Enable then begin
            // Enabling is queued by the platform and the index is created in the next maintenance window.
            if IsSift then
                IndexManagement.EnableSiftKey(TableKey, CurrentCompanyName)
            else
                IndexManagement.EnableKey(TableKey, CurrentCompanyName);
        end else
            if IsSift then
                IndexManagement.DisableSiftKey(TableKey, CurrentCompanyName)
            else
                IndexManagement.DisableKey(TableKey, CurrentCompanyName);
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

    local procedure IsIndexEnabled(TableKey: Record "Key"; CurrentCompanyName: Text[30]; IsSift: Boolean): Boolean
    var
        DatabaseIndex: Record "Database Index";
        IndexManagement: Codeunit "Index Management";
        IndexName: Text[128];
        Found: Boolean;
    begin
        IndexName := IndexManagement.GetKeyIndexName(TableKey, IsSift);
        // For a SIFT, the platform only returns a row if the SIFT is maintained and isn't turned off, without querying SQL Server.
        if IsSift then
            Found := DatabaseIndex.Get(TableKey.TableNo, IndexName, CurrentCompanyName, TableKey."Source App ID", DatabaseIndex."Index Type"::SIFT)
        else
            Found := DatabaseIndex.Get(TableKey.TableNo, IndexName, CurrentCompanyName, TableKey."Source App ID", DatabaseIndex."Index Type"::Index);

        exit(Found and DatabaseIndex.Enabled);
    end;
}
