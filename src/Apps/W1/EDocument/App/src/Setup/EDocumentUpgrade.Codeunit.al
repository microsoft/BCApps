// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.eServices.EDocument;

using Microsoft.eServices.EDocument.IO;
using Microsoft.EServices.EDocument.Processing;
#if not CLEAN29
using Microsoft.eServices.EDocument.Processing.Import;
#endif
using Microsoft.Purchases.Document;
using Microsoft.eServices.EDocument.Processing.Message;
using Microsoft.Purchases.Setup;
using System.Upgrade;

codeunit 6168 "E-Document Upgrade"
{
    Access = Internal;
    Subtype = Upgrade;
    InherentPermissions = X;
    InherentEntitlements = X;

    trigger OnUpgradePerCompany()
    begin
        UpgradeLogURLMaxLength();
#if not CLEAN29
        UpgradeProcessDraftEnum();
#endif
        UpgradeDataExchV2Defs();
        UpgradeEnableVATOptionsForPurchEDoc();
        UpgradeCreatedFromDraftEDocFlag();
        UpgradePaymentOccurrenceDispatcher();
        UpgradeSupportedTypeDirection();
        UpgradePaymentOccurrenceRetryStatus();
    end;

    local procedure UpgradeLogURLMaxLength()
    var
        EDocumentIntegrationLog: Record "E-Document Integration Log";
        UpgradeTag: Codeunit "Upgrade Tag";
        EDocumentIntegrationLogDataTransfer: DataTransfer;
    begin
        if UpgradeTag.HasUpgradeTag(GetUpgradeLogURLMaxLengthUpgradeTag()) then
            exit;

        EDocumentIntegrationLogDataTransfer.SetTables(Database::"E-Document Integration Log", Database::"E-Document Integration Log");
        EDocumentIntegrationLogDataTransfer.AddFieldValue(EDocumentIntegrationLog.FieldNo(URL), EDocumentIntegrationLog.FieldNo("Request URL"));
        EDocumentIntegrationLogDataTransfer.UpdateAuditFields(false);
        EDocumentIntegrationLogDataTransfer.CopyFields();

        UpgradeTag.SetUpgradeTag(GetUpgradeLogURLMaxLengthUpgradeTag());
    end;

    local procedure UpgradeDataExchV2Defs()
    var
        EDocumentInstall: Codeunit "E-Document Install";
        UpgradeTag: Codeunit "Upgrade Tag";
    begin
        if UpgradeTag.HasUpgradeTag(GetUpgradeDataExchV2DefsTag()) then
            exit;

        EDocumentInstall.ImportInvoiceV2XML();
        EDocumentInstall.ImportCreditMemoV2XML();

        UpgradeTag.SetUpgradeTag(GetUpgradeDataExchV2DefsTag());
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Upgrade Tag", 'OnGetPerCompanyUpgradeTags', '', false, false)]
    local procedure RegisterPerCompanyTags(var PerCompanyUpgradeTags: List of [Code[250]])
    begin
        PerCompanyUpgradeTags.Add(GetUpgradeLogURLMaxLengthUpgradeTag());
        PerCompanyUpgradeTags.Add(GetUpgradeProcessDraftEnumTag());
        PerCompanyUpgradeTags.Add(GetUpgradeDataExchV2DefsTag());
        PerCompanyUpgradeTags.Add(GetEnableVATOptionsForPurchEDocTag());
        PerCompanyUpgradeTags.Add(GetCreatedFromDraftEDocFlagTag());
        PerCompanyUpgradeTags.Add(GetUpgradeSupportedTypeDirectionTag());
        PerCompanyUpgradeTags.Add(GetPaymentOccurrenceDispatcherUpgradeTag());
        PerCompanyUpgradeTags.Add(GetPaymentOccurrenceRetryStatusUpgradeTag());
    end;

    internal procedure GetUpgradeLogURLMaxLengthUpgradeTag(): Code[250]
    begin
        exit('MS-540448-LogURLMaxLength-20240813');
    end;

#if not CLEAN29
    local procedure UpgradeProcessDraftEnum()
    var
        EDocument: Record "E-Document";
        UpgradeTag: Codeunit "Upgrade Tag";
    begin
        if UpgradeTag.HasUpgradeTag(GetUpgradeProcessDraftEnumTag()) then
            exit;

        EDocument.SetRange("Process Draft Impl.", "E-Doc. Process Draft"::"Purchase Document");
        if not EDocument.IsEmpty() then
            EDocument.ModifyAll("Process Draft Impl.", "E-Doc. Process Draft"::"Purchase Invoice");

        UpgradeTag.SetUpgradeTag(GetUpgradeProcessDraftEnumTag());
    end;
#endif

    internal procedure GetUpgradeProcessDraftEnumTag(): Code[250]
    begin
        exit('MS-EDoc-ProcessDraftEnum-20260407');
    end;

    local procedure UpgradeEnableVATOptionsForPurchEDoc()
    var
        PurchasesPayablesSetup: Record "Purchases & Payables Setup";
        UpgradeTag: Codeunit "Upgrade Tag";
    begin
        if UpgradeTag.HasUpgradeTag(GetEnableVATOptionsForPurchEDocTag()) then
            exit;
        if PurchasesPayablesSetup.Get() then begin
            PurchasesPayablesSetup."Apply VAT Diff. For Purch EDoc" := true;
            PurchasesPayablesSetup."Resolve VAT Group Purch EDoc" := true;
            PurchasesPayablesSetup.Modify();
        end;

        UpgradeTag.SetUpgradeTag(GetEnableVATOptionsForPurchEDocTag());
    end;

    internal procedure GetUpgradeDataExchV2DefsTag(): Code[250]
    begin
        exit('MS-EDoc-DataExchV2Defs-20260521');
    end;

    internal procedure GetEnableVATOptionsForPurchEDocTag(): Code[250]
    begin
        exit('MS-EDoc-EnableVATOptionsForPurchEDoc-20260520');
    end;

    local procedure UpgradeCreatedFromDraftEDocFlag()
    var
        EDocRecordLink: Record "E-Doc. Record Link";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        UpgradeTag: Codeunit "Upgrade Tag";
    begin
        if UpgradeTag.HasUpgradeTag(GetCreatedFromDraftEDocFlagTag()) then
            exit;

        // The record links are created only when a purchase document is created from a draft e-document,
        // so they identify exactly the documents that the new flag marks.
        EDocRecordLink.SetRange("Target Table No.", Database::"Purchase Header");
        if EDocRecordLink.FindSet() then
            repeat
                if PurchaseHeader.GetBySystemId(EDocRecordLink."Target SystemId") then
                    if IsActiveEDocumentLink(EDocRecordLink, PurchaseHeader) then
                        if not PurchaseHeader."Created From Draft E-Doc" then begin
                            PurchaseHeader."Created From Draft E-Doc" := true;
                            PurchaseHeader.Modify();
                        end;
            until EDocRecordLink.Next() = 0;

        EDocRecordLink.SetRange("Target Table No.", Database::"Purchase Line");
        if EDocRecordLink.FindSet() then
            repeat
                if PurchaseLine.GetBySystemId(EDocRecordLink."Target SystemId") then
                    if PurchaseHeader.Get(PurchaseLine."Document Type", PurchaseLine."Document No.") then
                        if IsActiveEDocumentLink(EDocRecordLink, PurchaseHeader) then
                            if not PurchaseLine."Created From Draft E-Doc" then begin
                                PurchaseLine."Created From Draft E-Doc" := true;
                                PurchaseLine.Modify();
                            end;
            until EDocRecordLink.Next() = 0;

        UpgradeTag.SetUpgradeTag(GetCreatedFromDraftEDocFlagTag());
    end;

    local procedure IsActiveEDocumentLink(EDocRecordLink: Record "E-Doc. Record Link"; PurchaseHeader: Record "Purchase Header"): Boolean
    var
        EDocument: Record "E-Document";
    begin
        if not EDocument.Get(EDocRecordLink."E-Document Entry No.") then
            exit(false);

        exit(PurchaseHeader."E-Document Link" = EDocument.SystemId);
    end;

    internal procedure GetCreatedFromDraftEDocFlagTag(): Code[250]
    begin
        exit('MS-EDoc-CreatedFromDraftEDocFlag-20260803');
    end;

    internal procedure UpgradeSupportedTypeDirection()
    var
        EDocServiceSupportedType: Record "E-Doc. Service Supported Type";
        EDocumentService: Record "E-Document Service";
        UpgradeTag: Codeunit "Upgrade Tag";
        EDocumentType: Enum "E-Document Type";
    begin
        if UpgradeTag.HasUpgradeTag(GetUpgradeSupportedTypeDirectionTag()) then
            exit;
        if not EDocServiceSupportedType.IsEmpty() then
            EDocServiceSupportedType.ModifyAll(Direction, EDocServiceSupportedType.Direction::Both);

        EDocumentService.SetLoadFields(Code);
        if EDocumentService.FindSet() then
            repeat
                foreach EDocumentType in EDocumentType.Ordinals() do
                    if (EDocumentType <> EDocumentType::None) and not IsFallbackSecondaryType(EDocumentType) then
                        if not EDocServiceSupportedType.Get(EDocumentService.Code, EDocumentType) then begin
                            EDocServiceSupportedType.Init();
                            EDocServiceSupportedType."E-Document Service Code" := EDocumentService.Code;
                            EDocServiceSupportedType."Source Document Type" := EDocumentType;
                            EDocServiceSupportedType.Direction := EDocServiceSupportedType.Direction::Incoming;
                            EDocServiceSupportedType.Insert(false);
                        end;
            until EDocumentService.Next() = 0;

        UpgradeTag.SetUpgradeTag(GetUpgradeSupportedTypeDirectionTag());
    end;

    internal procedure GetUpgradeSupportedTypeDirectionTag(): Code[250]
    begin
        exit('MS-EDoc-SupportedTypeDirection-20260824');
    end;

    internal procedure UpgradePaymentOccurrenceDispatcher()
    var
        EDocumentBackgroundJobs: Codeunit "E-Document Background Jobs";
        UpgradeTag: Codeunit "Upgrade Tag";
    begin
        if UpgradeTag.HasUpgradeTag(GetPaymentOccurrenceDispatcherUpgradeTag()) then
            exit;

        EDocumentBackgroundJobs.EnsurePaymentOccurrenceDispatcher();

        UpgradeTag.SetUpgradeTag(GetPaymentOccurrenceDispatcherUpgradeTag());
    end;

    internal procedure GetPaymentOccurrenceDispatcherUpgradeTag(): Code[250]
    begin
        exit('MS-EDoc-PaymentOccurrenceDispatcher-20261008');
    end;

    local procedure UpgradePaymentOccurrenceRetryStatus()
    var
        EDocPaymentOccurrence: Record "E-Doc. Payment Occurrence";
        UpgradeTag: Codeunit "Upgrade Tag";
    begin
        if UpgradeTag.HasUpgradeTag(GetPaymentOccurrenceRetryStatusUpgradeTag()) then
            exit;

        EDocPaymentOccurrence.SetRange(Status, EDocPaymentOccurrence.Status::Error);
        EDocPaymentOccurrence.SetFilter("Retry Count", '<%1', 5);
        if not EDocPaymentOccurrence.IsEmpty() then
            EDocPaymentOccurrence.ModifyAll(Status, EDocPaymentOccurrence.Status::"Retry Pending");

        UpgradeTag.SetUpgradeTag(GetPaymentOccurrenceRetryStatusUpgradeTag());
    end;

    internal procedure GetPaymentOccurrenceRetryStatusUpgradeTag(): Code[250]
    begin
        exit('MS-EDoc-PaymentOccurrenceRetryStatus-20261007');
    end;

    local procedure IsFallbackSecondaryType(EDocumentType: Enum "E-Document Type"): Boolean
    begin
        exit(EDocumentType in [
            EDocumentType::"Sales Order",
            EDocumentType::"Sales Return Order",
            EDocumentType::"Service Order",
            EDocumentType::"Finance Charge Memo",
            EDocumentType::Reminder,
            EDocumentType::"Purchase Order",
            EDocumentType::"Purchase Return Order"]);
    end;
}