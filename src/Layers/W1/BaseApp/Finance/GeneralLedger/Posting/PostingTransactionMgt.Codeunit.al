// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Finance.GeneralLedger.Posting;

using Microsoft.Finance.GeneralLedger.Ledger;
using Microsoft.Finance.GeneralLedger.Setup;

codeunit 68 "Posting Transaction Mgt."
{
    Access = Internal;
    InherentPermissions = X;
    Permissions = tabledata "Posting Transaction State" = rimd,
                  tabledata "Posting Transaction Record" = rimd,
                  tabledata "G/L Entry" = r,
                  tabledata "G/L Register" = r,
                  tabledata "G/L Transaction" = r,
                  tabledata "General Ledger Setup" = r;

    var
        ConsistencyErr: Label 'Posting consistency check %1 failed for table %2. Operation ID: %3. No changes in this transaction can be committed.', Comment = '%1 = invariant name, %2 = table ID, %3 = operation correlation ID';
        PhaseTelemetryMsg: Label 'Posting transaction phase.', Locked = true;
        ValidatedTelemetryMsg: Label 'Posting transaction validated; not yet committed.', Locked = true;
        InvariantTelemetryMsg: Label 'Posting transaction consistency check failed.', Locked = true;

    procedure BeginScope(): Guid
    begin
        exit(BeginScope(0));
    end;

    procedure BeginScope(OwnerObjectID: Integer): Guid
    var
        PostingTransactionState: Record "Posting Transaction State";
        ParentState: Record "Posting Transaction State";
        GLSetup: Record "General Ledger Setup";
    begin
        GLSetup.Get();
        PostingTransactionState."Server Instance ID" := ServiceInstanceId();
        PostingTransactionState."Session ID" := SessionId();
        PostingTransactionState."Scope ID" := CreateGuid();
        PostingTransactionState."Operation ID" := PostingTransactionState."Scope ID";
        PostingTransactionState.Depth := 1;
        PostingTransactionState."Owner Object ID" := OwnerObjectID;
        PostingTransactionState."Concurrent G/L Posting" := GLSetup.UseConcurrentPosting();
        PostingTransactionState.Phase := 'Preparing';
        if GetActiveScope(ParentState) then begin
            PostingTransactionState."Operation ID" := ParentState."Operation ID";
            PostingTransactionState."Parent Scope ID" := ParentState."Scope ID";
            PostingTransactionState.Depth := ParentState.Depth + 1;
        end;
        PostingTransactionState.Insert();
        PostingTransactionState.Consistent(false);
        LogScope('PTX0001', PhaseTelemetryMsg, PostingTransactionState, '', 0, Verbosity::Normal);
        exit(PostingTransactionState."Scope ID");
    end;

    procedure IsActive(): Boolean
    var
        PostingTransactionState: Record "Posting Transaction State";
    begin
        exit(GetActiveScope(PostingTransactionState));
    end;

    procedure SetPhase(ScopeID: Guid; Phase: Text[30])
    var
        PostingTransactionState: Record "Posting Transaction State";
    begin
        PostingTransactionState.Get(ServiceInstanceId(), SessionId(), ScopeID);
        PostingTransactionState.Phase := Phase;
        PostingTransactionState.Modify();
        LogScope('PTX0001', PhaseTelemetryMsg, PostingTransactionState, '', 0, Verbosity::Normal);
    end;

    procedure SetCurrentPhase(OwnerObjectID: Integer; Phase: Text[30])
    var
        PostingTransactionState: Record "Posting Transaction State";
    begin
        if GetActiveScope(PostingTransactionState) then
            if PostingTransactionState."Owner Object ID" = OwnerObjectID then
                SetPhase(PostingTransactionState."Scope ID", Phase);
    end;

    procedure TrackRecord(RecordVariant: Variant; MustExist: Boolean)
    var
        PostingTransactionState: Record "Posting Transaction State";
        RecRef: RecordRef;
    begin
        RecRef.GetTable(RecordVariant);
        if RecRef.IsTemporary() then
            exit;
        if GetActiveScope(PostingTransactionState) then
            TrackRecordRef(PostingTransactionState."Scope ID", RecRef, MustExist, 0, 0);
    end;

    procedure TrackDeletedRecords(RecordVariant: Variant)
    var
        PostingTransactionState: Record "Posting Transaction State";
        RecRef: RecordRef;
    begin
        RecRef.GetTable(RecordVariant);
        if RecRef.IsTemporary() then
            exit;
        if not GetActiveScope(PostingTransactionState) then
            exit;
        if RecRef.FindSet() then
            repeat
                TrackRecordRef(PostingTransactionState."Scope ID", RecRef, false, 0, 0);
            until RecRef.Next() = 0;
    end;

    procedure CompleteScope(ScopeID: Guid)
    var
        PostingTransactionState: Record "Posting Transaction State";
        ActiveState: Record "Posting Transaction State";
        PostingTransactionRecord: Record "Posting Transaction Record";
        ParentRecord: Record "Posting Transaction Record";
    begin
        PostingTransactionState.Get(ServiceInstanceId(), SessionId(), ScopeID);
        GetActiveScope(ActiveState);
        if ActiveState."Scope ID" <> ScopeID then
            FailInvariant(PostingTransactionState, 'IncompleteChildScope', Database::"Posting Transaction State");

        SetPhase(ScopeID, 'Validating');
        PostingTransactionState.Get(ServiceInstanceId(), SessionId(), ScopeID);
        ValidateRecords(PostingTransactionState);

        PostingTransactionRecord.SetRange("Scope ID", ScopeID);
        // The parent must recheck a completed child's records after its remaining subscribers have run.
        if not IsNullGuid(PostingTransactionState."Parent Scope ID") then
            if PostingTransactionRecord.FindSet() then
                repeat
                    if ParentRecord.Get(
                         PostingTransactionState."Parent Scope ID", PostingTransactionRecord."Company Name", PostingTransactionRecord."Record ID")
                    then begin
                        ParentRecord."Must Exist" := PostingTransactionRecord."Must Exist";
                        ParentRecord.Modify();
                    end else begin
                        ParentRecord := PostingTransactionRecord;
                        ParentRecord."Scope ID" := PostingTransactionState."Parent Scope ID";
                        ParentRecord.Insert();
                    end;
                until PostingTransactionRecord.Next() = 0;
        PostingTransactionRecord.DeleteAll();
        LogScope('PTX0002', ValidatedTelemetryMsg, PostingTransactionState, '', 0, Verbosity::Normal);
        PostingTransactionState.Delete();
        PostingTransactionState.SetRange("Server Instance ID", ServiceInstanceId());
        PostingTransactionState.SetRange("Session ID", SessionId());
        // An inner posting operation must not release its caller's consistency fence.
        PostingTransactionState.Consistent(PostingTransactionState.IsEmpty());
    end;

    local procedure GetActiveScope(var PostingTransactionState: Record "Posting Transaction State"): Boolean
    begin
        PostingTransactionState.SetCurrentKey("Server Instance ID", "Session ID", Depth);
        PostingTransactionState.SetRange("Server Instance ID", ServiceInstanceId());
        PostingTransactionState.SetRange("Session ID", SessionId());
        exit(PostingTransactionState.FindLast());
    end;

    local procedure TrackRecordRef(ScopeID: Guid; RecRef: RecordRef; MustExist: Boolean; GLRegisterNo: BigInteger; TransactionNo: BigInteger)
    var
        PostingTransactionRecord: Record "Posting Transaction Record";
    begin
        if not PostingTransactionRecord.Get(ScopeID, RecRef.CurrentCompany(), RecRef.RecordId()) then begin
            PostingTransactionRecord."Scope ID" := ScopeID;
            PostingTransactionRecord."Company Name" := RecRef.CurrentCompany();
            PostingTransactionRecord."Record ID" := RecRef.RecordId();
            PostingTransactionRecord."Must Exist" := MustExist;
            PostingTransactionRecord."G/L Register No." := GLRegisterNo;
            PostingTransactionRecord."Transaction No." := TransactionNo;
            PostingTransactionRecord.Insert();
        end else
            if PostingTransactionRecord."Must Exist" <> MustExist then begin
                PostingTransactionRecord."Must Exist" := MustExist;
                PostingTransactionRecord.Modify();
            end;
    end;

    local procedure ValidateRecords(PostingTransactionState: Record "Posting Transaction State")
    var
        PostingTransactionRecord: Record "Posting Transaction Record";
        GLSetup: Record "General Ledger Setup";
        GLEntry: Record "G/L Entry";
        GLRegister: Record "G/L Register";
        GLTransaction: Record "G/L Transaction";
        RecRef: RecordRef;
        LCYBalances: Dictionary of [Text, Decimal];
        ACYBalances: Dictionary of [Text, Decimal];
        SourceBalances: Dictionary of [Text, Decimal];
        CurrentCompanyName: Text[30];
        BalanceKey: Text;
        CompanyLoaded: Boolean;
    begin
        PostingTransactionRecord.SetRange("Scope ID", PostingTransactionState."Scope ID");
        if PostingTransactionRecord.FindSet() then
            repeat
                if not CompanyLoaded or (CurrentCompanyName <> PostingTransactionRecord."Company Name") then begin
                    CheckBalances(PostingTransactionState, LCYBalances, ACYBalances, SourceBalances);
                    Clear(LCYBalances);
                    Clear(ACYBalances);
                    Clear(SourceBalances);
                    CurrentCompanyName := PostingTransactionRecord."Company Name";
                    CompanyLoaded := true;
                    GLSetup.ChangeCompany(CurrentCompanyName);
                    GLEntry.ChangeCompany(CurrentCompanyName);
                    GLRegister.ChangeCompany(CurrentCompanyName);
                    GLTransaction.ChangeCompany(CurrentCompanyName);
                    GLSetup.Get();
                end;
                RecRef.Open(PostingTransactionRecord."Record ID".TableNo(), false, CurrentCompanyName);
                if RecRef.Get(PostingTransactionRecord."Record ID") <> PostingTransactionRecord."Must Exist" then
                    FailInvariant(PostingTransactionState, 'RecordExistence', RecRef.Number());

                if PostingTransactionRecord."Must Exist" and (RecRef.Number() = Database::"G/L Entry") then begin
                    RecRef.SetTable(GLEntry);
                    if (GLEntry."G/L Register No." = 0) or (GLEntry."Transaction No." = 0) or
                       (GLEntry."G/L Register No." <> PostingTransactionRecord."G/L Register No.") or
                       (GLEntry."Transaction No." <> PostingTransactionRecord."Transaction No.")
                    then
                        FailInvariant(PostingTransactionState, 'EntryMembership', Database::"G/L Entry");
                    if not GLRegister.Get(GLEntry."G/L Register No.") then
                        FailInvariant(PostingTransactionState, 'MissingRegister', Database::"G/L Register");
                    if not GLTransaction.Get(GLEntry."Transaction No.") then
                        FailInvariant(PostingTransactionState, 'MissingTransaction', Database::"G/L Transaction");
                    if GLTransaction."G/L Register No." <> GLEntry."G/L Register No." then
                        FailInvariant(PostingTransactionState, 'TransactionRegister', Database::"G/L Transaction");

                    BalanceKey := Format(GLEntry."Transaction No.", 0, 9) + ':' + Format(GLEntry."Posting Date", 0, 9) +
                        ':' + Format(GLEntry."Posting Date" <> NormalDate(GLEntry."Posting Date"), 0, 9);
                    AddBalance(LCYBalances, BalanceKey, GLEntry.Amount);
                    if GLSetup."Additional Reporting Currency" <> '' then
                        AddBalance(ACYBalances, BalanceKey, GLEntry."Additional-Currency Amount");
                    if GLSetup."Check Source Curr. Consistency" then
                        AddBalance(SourceBalances, BalanceKey + ':' + GLEntry."Source Currency Code", GLEntry."Source Currency Amount");
                end;
                RecRef.Close();
            until PostingTransactionRecord.Next() = 0;
        CheckBalances(PostingTransactionState, LCYBalances, ACYBalances, SourceBalances);
    end;

    local procedure AddBalance(var Balances: Dictionary of [Text, Decimal]; BalanceKey: Text; Amount: Decimal)
    var
        Balance: Decimal;
    begin
        if Balances.Get(BalanceKey, Balance) then
            Balances.Set(BalanceKey, Balance + Amount)
        else
            Balances.Add(BalanceKey, Amount);
    end;

    local procedure CheckBalances(PostingTransactionState: Record "Posting Transaction State"; LCYBalances: Dictionary of [Text, Decimal]; ACYBalances: Dictionary of [Text, Decimal]; SourceBalances: Dictionary of [Text, Decimal])
    begin
        CheckBalance(PostingTransactionState, LCYBalances, 'LCYBalance');
        CheckBalance(PostingTransactionState, ACYBalances, 'ACYBalance');
        CheckBalance(PostingTransactionState, SourceBalances, 'SourceCurrencyBalance');
    end;

    local procedure CheckBalance(PostingTransactionState: Record "Posting Transaction State"; Balances: Dictionary of [Text, Decimal]; Invariant: Text)
    var
        Balance: Decimal;
    begin
        foreach Balance in Balances.Values() do
            if Balance <> 0 then
                FailInvariant(PostingTransactionState, Invariant, Database::"G/L Entry");
    end;

    local procedure FailInvariant(PostingTransactionState: Record "Posting Transaction State"; Invariant: Text; TableID: Integer)
    begin
        LogScope('PTX0003', InvariantTelemetryMsg, PostingTransactionState, Invariant, TableID, Verbosity::Error);
        Error(ConsistencyErr, Invariant, TableID, PostingTransactionState."Operation ID");
    end;

    local procedure LogScope(EventID: Text; Message: Text; PostingTransactionState: Record "Posting Transaction State"; Invariant: Text; TableID: Integer; Level: Verbosity)
    var
        Dimensions: Dictionary of [Text, Text];
    begin
        Dimensions.Add('Category', 'PostingTransaction');
        Dimensions.Add('postingOperationId', Format(PostingTransactionState."Operation ID"));
        Dimensions.Add('postingScopeId', Format(PostingTransactionState."Scope ID"));
        Dimensions.Add('postingParentScopeId', Format(PostingTransactionState."Parent Scope ID"));
        Dimensions.Add('postingOwnerObjectId', Format(PostingTransactionState."Owner Object ID", 0, 9));
        Dimensions.Add('postingDepth', Format(PostingTransactionState.Depth, 0, 9));
        Dimensions.Add('postingConcurrentGL', Format(PostingTransactionState."Concurrent G/L Posting", 0, 9));
        Dimensions.Add('postingPhase', PostingTransactionState.Phase);
        Dimensions.Add('postingInvariant', Invariant);
        Dimensions.Add('postingTableId', Format(TableID, 0, 9));
        Session.LogMessage(EventID, Message, Level, DataClassification::SystemMetadata, TelemetryScope::All, Dimensions);
    end;

    [EventSubscriber(ObjectType::Table, Database::"G/L Entry", 'OnAfterInsertEvent', '', false, false)]
    local procedure TrackGLEntry(var Rec: Record "G/L Entry"; RunTrigger: Boolean)
    var
        PostingTransactionState: Record "Posting Transaction State";
        RecRef: RecordRef;
    begin
        if Rec.IsTemporary() then
            exit;
        if GetActiveScope(PostingTransactionState) then begin
            RecRef.GetTable(Rec);
            TrackRecordRef(PostingTransactionState."Scope ID", RecRef, true, Rec."G/L Register No.", Rec."Transaction No.");
        end;
    end;
}
