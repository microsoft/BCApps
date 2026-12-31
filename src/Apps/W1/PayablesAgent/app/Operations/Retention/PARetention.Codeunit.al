// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Agent.PayablesAgent;

using System.DataAdministration;
using System.Email;

codeunit 3337 "PA Retention" implements "Reten. Pol. Filtering", "Reten. Pol. Deleting"
{
    Access = Internal;
    InherentEntitlements = X;
    InherentPermissions = X;
    Permissions = tabledata "PA Retention Entry" = RIMD, tabledata "Payables Agent Work Item" = RM;

    var
        OffLbl: Label 'Not cleaned up automatically';
        EmailPeriodLbl: Label 'PA cleanup: %1 after the last task finishes', Comment = '%1 = retention period';
        DocumentPeriodLbl: Label 'PA cleanup: %1 after completion or rejection', Comment = '%1 = retention period';
        CreatePolicyQst: Label 'Set up the Payables Agent retention policy? You choose which rules to enable and for how long to keep each type of content.';
        MissingPermissionErr: Label 'You need permission to edit retention policies.';

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Reten. Pol. Allowed Tables", 'OnRefreshAllowedTables', '', false, false)]
    local procedure OnRefreshAllowedTables()
    begin
        RegisterTable();
    end;

    internal procedure RegisterTable()
    var
        Entry: Record "PA Retention Entry";
        Allowed: Codeunit "Reten. Pol. Allowed Tables";
        Filters: JsonArray;
        View: RecordRef;
        DateField: Integer;
    begin
        DateField := Entry.FieldNo("Retention Starts At");
        Entry.SetRange("Retention Starts At", 0DT);
        View.GetTable(Entry);
        Allowed.AddTableFilterToJsonArray(Filters, "Retention Period Enum"::"Never Delete", DateField, true, true, View);
        Entry.Reset();
        Entry.SetRange("Retention Type", "PA Retention Type"::"Stored Email");
        View.GetTable(Entry);
        Allowed.AddTableFilterToJsonArray(Filters, "Retention Period Enum"::"Never Delete", DateField, false, false, View);
        Entry.SetRange("Retention Type", "PA Retention Type"::"Work Item Document");
        View.GetTable(Entry);
        Allowed.AddTableFilterToJsonArray(Filters, "Retention Period Enum"::"Never Delete", DateField, false, false, View);
        Allowed.AddAllowedTable(Database::"PA Retention Entry", DateField, 0, "Reten. Pol. Filtering"::"PA Retention", "Reten. Pol. Deleting"::"PA Retention", Filters);
    end;

    internal procedure OpenPolicy()
    var
        Policy: Record "Retention Policy Setup";
    begin
        if not Policy.ReadPermission() or not Policy.WritePermission() then
            Error(MissingPermissionErr);
        if not Policy.Get(Database::"PA Retention Entry") then begin
            if not Confirm(CreatePolicyQst, false) then
                exit;
            RegisterTable();
            Policy.Validate("Table ID", Database::"PA Retention Entry");
            Policy.Insert(true);
            Commit();
        end;
        Policy.SetRecFilter();
        Page.RunModal(Page::"Retention Policy Setup Card", Policy);
    end;

    internal procedure PolicyDescription(RetentionType: Enum "PA Retention Type"): Text
    var
        Policy: Record "Retention Policy Setup";
        Rule: Record "Retention Policy Setup Line";
        Period: Record "Retention Period";
        Entry: Record "PA Retention Entry";
        PeriodText: Text;
    begin
        if not Policy.ReadPermission() or not Rule.ReadPermission() or not Period.ReadPermission() then
            exit(OffLbl);
        if not Policy.Get(Database::"PA Retention Entry") or not Policy.Enabled or Policy.Manual or Policy."Apply to all records" then
            exit(OffLbl);
        Entry.SetRange("Retention Type", RetentionType);
        Rule.SetRange("Table ID", Policy."Table ID");
        Rule.SetRange(Enabled, true);
        if Rule.FindSet() then
            repeat
                if (Rule.GetTableFilterView() = Entry.GetView(false)) and Period.Get(Rule."Retention Period") then
                    if Period."Retention Period" <> "Retention Period Enum"::"Never Delete" then begin
                        PeriodText := Format(Period."Retention Period").ToLower();
                        if Period."Retention Period" = "Retention Period Enum"::Custom then
                            PeriodText := Period.Description;
                        if RetentionType = "PA Retention Type"::"Stored Email" then
                            exit(StrSubstNo(EmailPeriodLbl, PeriodText));
                        exit(StrSubstNo(DocumentPeriodLbl, PeriodText));
                    end;
            until Rule.Next() = 0;
        exit(OffLbl);
    end;

    procedure HasReadPermission(TableId: Integer): Boolean
    var
        Entry: Record "PA Retention Entry";
    begin
        exit((TableId = Database::"PA Retention Entry") and Entry.ReadPermission());
    end;

    procedure Count(RecordRef: RecordRef): Integer
    begin
        if RecordRef.Number() <> Database::"PA Retention Entry" then
            exit(0);
        exit(RecordRef.Count());
    end;

    procedure ApplyRetentionPolicyAllRecordFilters(RetentionPolicySetup: Record "Retention Policy Setup"; var FilterRecordRef: RecordRef; var RetenPolFilteringParam: Record "Reten. Pol. Filtering Param" temporary): Boolean
    begin
        exit(false);
    end;

    procedure ApplyRetentionPolicySubSetFilters(RetentionPolicySetup: Record "Retention Policy Setup"; var FilterRecordRef: RecordRef; var RetenPolFilteringParam: Record "Reten. Pol. Filtering Param" temporary): Boolean
    var
        Entry: Record "PA Retention Entry";
        Standard: Interface "Reten. Pol. Filtering";
    begin
        RetentionPolicySetup.TestField("Table ID", Database::"PA Retention Entry");
        Standard := "Reten. Pol. Filtering"::Default;
        if not Standard.ApplyRetentionPolicySubSetFilters(RetentionPolicySetup, FilterRecordRef, RetenPolFilteringParam) then
            exit(false);
        FilterRecordRef.Field(Entry.FieldNo("Retention Starts At")).SetFilter('>%1', 0DT);
        exit(not FilterRecordRef.IsEmpty());
    end;

    procedure DeleteRecords(var RecordRef: RecordRef; var RetenPolDeletingParam: Record "Reten. Pol. Deleting Param" temporary)
    var
        Entry: Record "PA Retention Entry";
        Selected: List of [BigInteger];
        EntryNo: BigInteger;
    begin
        RetenPolDeletingParam."Skip Event Indirect Perm. Req." := true;
        if (RecordRef.Number() <> Database::"PA Retention Entry") or RecordRef.IsTemporary() or not RecordRef.MarkedOnly() then
            exit;
        if RecordRef.FindSet() then
            repeat
                if Selected.Count() >= RetenPolDeletingParam."Max. Number of Rec. to Delete" then
                    break;
                RecordRef.SetTable(Entry);
                Selected.Add(Entry."Entry No.");
            until RecordRef.Next() = 0;
        foreach EntryNo in Selected do
            DeleteIfEligible(EntryNo, RetenPolDeletingParam."User Invoked Run");
    end;

    internal procedure DeleteIfEligible(EntryNo: BigInteger): Boolean
    begin
        exit(DeleteIfEligible(EntryNo, true));
    end;

    local procedure DeleteIfEligible(EntryNo: BigInteger; UserInvoked: Boolean): Boolean
    var
        Policy: Record "Retention Policy Setup";
        Entry: Record "PA Retention Entry";
        Stored: Record "Payables Agent Work Item";
        Version: Codeunit "PA V1V2 Flag";
    begin
        if not Version.IsV2Active() then
            exit(false);
        Policy.ReadIsolation := IsolationLevel::RepeatableRead;
        if not Policy.Get(Database::"PA Retention Entry") or not Policy.Enabled or Policy."Apply to all records" or (Policy.Manual and not UserInvoked) then
            exit(false);
        Entry.ReadIsolation := IsolationLevel::UpdLock;
        if not Entry.Get(EntryNo) or (Entry."Retention Starts At" = 0DT) then
            exit(false);
        // Until platform completion is proven, only permanent taskless rejections can expire.
        if (Entry."Retention Type" <> "PA Retention Type"::"Work Item Document") or
           (Entry."Linked Record".TableNo() <> Database::"Payables Agent Work Item")
        then
            exit(false);
        Stored.ReadIsolation := IsolationLevel::UpdLock;
        if not Stored.Get(Entry."Linked Record") or (Stored."Admission Status" <> "PA Work Item Admission Status"::Rejected) or
           (Stored."Agent Task ID" <> 0) or not IsExpired(Entry)
        then
            exit(false);
        Clear(Stored."File Content");
        Clear(Stored."Extracted Text");
        Stored."Content Type" := "PA Content Type"::None;
        Stored.Modify();
        Entry.Delete(true);
        exit(true);
    end;

    local procedure IsExpired(Entry: Record "PA Retention Entry"): Boolean
    var
        Rule: Record "Retention Policy Setup Line";
        Period: Record "Retention Period";
        Candidate: Record "PA Retention Entry";
        Calculation: Interface "Retention Period";
        Expiration: Date;
        Matched: Boolean;
    begin
        Rule.ReadIsolation := IsolationLevel::RepeatableRead;
        Rule.SetRange("Table ID", Database::"PA Retention Entry");
        Rule.SetRange(Enabled, true);
        Period.ReadIsolation := IsolationLevel::RepeatableRead;
        if Rule.FindSet() then
            repeat
                Candidate.Reset();
                Candidate.SetView(Rule.GetTableFilterView());
                Candidate.FilterGroup(10);
                Candidate.SetRange("Entry No.", Entry."Entry No.");
                Candidate.FilterGroup(0);
                if not Candidate.IsEmpty() then begin
                    if (Rule."Date Field No." <> Entry.FieldNo("Retention Starts At")) or not Period.Get(Rule."Retention Period") then
                        exit(false);
                    if Period."Retention Period" = "Retention Period Enum"::"Never Delete" then
                        exit(false);
                    Calculation := Period."Retention Period";
                    Expiration := Calculation.CalculateExpirationDate(Period, Today());
                    if (Expiration >= Today() - 1) or (DT2Date(Entry."Retention Starts At") >= Expiration) then
                        exit(false);
                    Matched := true;
                end;
            until Rule.Next() = 0;
        exit(Matched);
    end;

    internal procedure TrackDocument(WorkItemId: Guid)
    var
        Stored: Record "Payables Agent Work Item";
        Entry: Record "PA Retention Entry";
    begin
        Stored.GetBySystemId(WorkItemId);
        if Stored."File Content".HasValue() or Stored.HasExtractedText() then
            GetOrCreateEntry(Entry, "PA Retention Type"::"Work Item Document", Stored.RecordId());
    end;

    internal procedure RefreshDates(WorkItemId: Guid)
    var
        Stored: Record "Payables Agent Work Item";
        Entry: Record "PA Retention Entry";
    begin
        Stored.GetBySystemId(WorkItemId);
        // Accepted items stay undated until the platform provides a verified completion signal.
        if Stored."Admission Status" = "PA Work Item Admission Status"::Accepted then begin
            if (Stored."Source Type" = "PA Source Type"::Email) and (Stored."Linked Record".TableNo() = Database::"Email Inbox") then
                GetOrCreateEntry(Entry, "PA Retention Type"::"Stored Email", Stored."Linked Record");
            exit;
        end;
        if (Stored."Admission Status" <> "PA Work Item Admission Status"::Rejected) or (Stored."Agent Task ID" <> 0) then
            exit;
        Entry.ReadIsolation := IsolationLevel::UpdLock;
        Entry.SetRange("Retention Type", "PA Retention Type"::"Work Item Document");
        Entry.SetRange("Linked Record", Stored.RecordId());
        if Entry.FindFirst() then
            if Entry."Retention Starts At" = 0DT then begin
                Entry."Retention Starts At" := CurrentDateTime();
                Entry.Modify();
            end;
    end;

    local procedure GetOrCreateEntry(var Entry: Record "PA Retention Entry"; RetentionType: Enum "PA Retention Type"; Link: RecordId)
    begin
        Entry.ReadIsolation := IsolationLevel::UpdLock;
        Entry.SetRange("Retention Type", RetentionType);
        Entry.SetRange("Linked Record", Link);
        if Entry.FindFirst() then
            exit;
        Entry."Retention Type" := RetentionType;
        Entry."Linked Record" := Link;
        Entry.Insert(true);
    end;
}
