// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Agent.PayablesAgent;

table 3309 "PA Source Setup"
{
    Caption = 'Payables Agent Source';
    Access = Internal;
    DataClassification = CustomerContent;
    Extensible = false;
    InherentEntitlements = RIMDX;
    InherentPermissions = rimX;
    Permissions = tabledata "PA Source Setup" = ri,
                  tabledata "PA Waiting Item" = r,
                  tabledata "Payables Agent Work Item" = r;
    ReplicateData = false;

    fields
    {
        field(1; Id; Guid)
        {
            Caption = 'ID';
            DataClassification = SystemMetadata;
        }
        field(2; Name; Text[100])
        {
            Caption = 'Name';
            DataClassification = CustomerContent;
        }
        field(3; Type; Enum "PA Source Type")
        {
            Caption = 'Source';
            DataClassification = SystemMetadata;
        }
        field(4; Enabled; Boolean)
        {
            Caption = 'Enabled';
            DataClassification = SystemMetadata;
        }
        field(5; "Retrieval Interval"; Enum "PA Retrieval Interval")
        {
            Caption = 'Retrieve';
            InitValue = EveryMinute;
            DataClassification = SystemMetadata;
        }
        field(6; "Review Policy"; Enum "PA Email Review Policy")
        {
            Caption = 'Review';
            DataClassification = SystemMetadata;
        }
        field(7; "Start Date"; DateTime)
        {
            Caption = 'Start Date';
            DataClassification = SystemMetadata;
        }
        field(8; "Run ID"; Guid)
        {
            Caption = 'Run ID';
            DataClassification = SystemMetadata;
        }
        field(9; "Server Instance ID"; Integer)
        {
            Caption = 'Server Instance ID';
            DataClassification = SystemMetadata;
        }
        field(10; "Session ID"; Integer)
        {
            Caption = 'Session ID';
            DataClassification = SystemMetadata;
        }
        field(11; "Session Unique ID"; Guid)
        {
            Caption = 'Session Unique ID';
            DataClassification = SystemMetadata;
        }
        field(12; "Last Retrieval Error"; Text[250])
        {
            Caption = 'Last Retrieval Error';
            DataClassification = CustomerContent;
        }
        field(13; "Last Preparation Error"; Text[250])
        {
            Caption = 'Last Preparation Error';
            DataClassification = CustomerContent;
        }
        field(14; "Last Receipt Error"; Text[250])
        {
            Caption = 'Last Receipt Error';
            DataClassification = CustomerContent;
        }
        field(15; "Last Receipt Attempt"; DateTime)
        {
            Caption = 'Last Receipt Attempt';
            DataClassification = SystemMetadata;
        }
        field(16; "Failed Receipt Run"; Guid)
        {
            Caption = 'Failed Receipt Run';
            DataClassification = SystemMetadata;
        }
        field(17; "Receipt Warning"; Boolean)
        {
            Caption = 'Receipt Warning';
            DataClassification = SystemMetadata;
        }
        field(18; "First Enable After Handover"; Boolean)
        {
            Caption = 'First Enable After Handover';
            DataClassification = SystemMetadata;
            Editable = false;
        }
        field(19; "Last Scheduled Attempt"; DateTime)
        {
            Caption = 'Last Scheduled Attempt';
            DataClassification = SystemMetadata;
        }
        field(20; "Run Started At"; DateTime)
        {
            Caption = 'Run Started At';
            DataClassification = SystemMetadata;
        }
        field(21; "Run User Id"; Guid)
        {
            Caption = 'Run User ID';
            DataClassification = EndUserPseudonymousIdentifiers;
        }
    }

    keys
    {
        key(PK; Id)
        {
            Clustered = true;
        }
    }

    trigger OnInsert()
    begin
        if Rec.Type <> "PA Source Type"::Upload then
            CheckAdministrator();
        CheckManual();
    end;

    trigger OnModify()
    begin
        if (Rec.Name <> xRec.Name) or (Rec."Review Policy" <> xRec."Review Policy") or
           (Rec."Retrieval Interval" <> xRec."Retrieval Interval") or (Rec.Enabled <> xRec.Enabled) or (Rec.Type <> xRec.Type)
        then
            CheckAdministrator();
        CheckManual();
    end;

    trigger OnRename()
    begin
        if (xRec.Id = ManualId()) or (Rec.Id = ManualId()) then
            Error(ManualIdentityErr);
    end;

    trigger OnDelete()
    var
        OutlookSetup: Record "PA Outlook Setup";
    begin
        CheckCanDelete();
        CheckAdministrator();
        if OutlookSetup.Get(Rec.Id) then
            OutlookSetup.Delete(true);
    end;

    var
        ManualNameLbl: Label 'Manual';
        ManualIdentityErr: Label 'The Manual source is reserved for uploads and cannot be duplicated or replaced.';
        ManualSettingsErr: Label 'The Manual source must be enabled, use manual retrieval and have a review policy of Always or Never.';
        ManualDeleteErr: Label 'You cannot delete the Manual source.';
        RetrievalActiveErr: Label 'You cannot delete %1 while retrieval is running.', Comment = '%1 = source name';
        PreparationPendingErr: Label 'You cannot delete %1 while document preparation is unfinished.', Comment = '%1 = source name';
        ReceiptPendingErr: Label 'You cannot delete %1 while a receipt is pending.', Comment = '%1 = source name';
        WorkOutstandingErr: Label 'You cannot delete %1 while a work item is still open. Disable the source instead.', Comment = '%1 = source name';
        AdminRequiredErr: Label 'Only a Payables Agent administrator can change sources.';
        SourcesUnavailableErr: Label 'Sources are available only for Payables Agent version 2.';
        SourceChangedErr: Label 'The source changed. Refresh the page and try again.';
        BacklogQst: Label 'There are unprocessed emails in this folder. Include them when retrieval resumes? Choose No to start from now. Previously saved work is kept either way.';

    internal procedure SetEnabled(Enable: Boolean)
    var
        Source: Record "PA Source Setup";
        Outlook: Codeunit "PA Outlook Source";
        Provider: Interface "PA Source";
        Configuration: Interface "PA Source Configuration";
        NewStart: DateTime;
        EmptyRunId: Guid;
    begin
        CheckPageAccess();
        CheckAdministrator();
        Source.ReadIsolation := IsolationLevel::ReadCommitted;
        Source.Get(Rec.Id);
        if Source.Enabled = Enable then begin
            Rec := Source;
            exit;
        end;
        if Source.Type = "PA Source Type"::Upload then
            Error(ManualSettingsErr);
        Source.TestField("Run ID", EmptyRunId);
        NewStart := Source."Start Date";
        if Enable then begin
            Provider := Source.Type;
            Configuration := Provider as "PA Source Configuration";
            Configuration.CheckReadyToEnable(Source);
            if (NewStart <> 0DT) and not Source."First Enable After Handover" then
                if Outlook.HasBacklog(Source.Id) then begin
                    if not Confirm(BacklogQst, true) then
                        NewStart := CurrentDateTime();
                end else
                    NewStart := CurrentDateTime();
        end;
        Rec.ReadIsolation := IsolationLevel::UpdLock;
        Rec.Get(Source.Id);
        if Rec.SystemRowVersion <> Source.SystemRowVersion then
            Error(SourceChangedErr);
        Rec.Enabled := Enable;
        Rec."Start Date" := NewStart;
        if Enable then
            Rec."First Enable After Handover" := false;
        Rec.Modify(true);
    end;

    internal procedure CheckAdministrator()
    var
        OutlookSetup: Record "PA Outlook Setup";
        Access: Codeunit "PA Agent Access";
    begin
        if not OutlookSetup.WritePermission() or Access.IsAgentView() then
            Error(AdminRequiredErr);
    end;

    internal procedure CheckPageAccess()
    var
        Version: Codeunit "PA V1V2 Flag";
        AgentAccess: Codeunit "PA Agent Access";
    begin
        if not Version.IsV2Active() or AgentAccess.IsAgentView() then
            Error(SourcesUnavailableErr);
    end;

    internal procedure IsDue(AtTime: DateTime): Boolean
    begin
        if not Rec.Enabled or (Rec."Retrieval Interval" = "PA Retrieval Interval"::Manual) or not IsNullGuid(Rec."Run ID") then
            exit(false);
        exit(NextScheduledAttempt() <= AtTime);
    end;

    internal procedure NextScheduledAttempt(): DateTime
    var
        Minutes: Integer;
    begin
        if not Rec.Enabled or (Rec."Last Scheduled Attempt" = 0DT) then
            exit(0DT);
        case Rec."Retrieval Interval" of
            "PA Retrieval Interval"::EveryMinute:
                Minutes := 1;
            "PA Retrieval Interval"::Every15Minutes:
                Minutes := 15;
            "PA Retrieval Interval"::Hourly:
                Minutes := 60;
            "PA Retrieval Interval"::Daily:
                Minutes := 1440;
            else
                exit(0DT);
        end;
        exit(Rec."Last Scheduled Attempt" + Minutes * 60000);
    end;

    internal procedure PendingReceiptCount(): Integer
    var
        Waiting: Record "PA Waiting Item";
    begin
        Waiting.ReadIsolation := IsolationLevel::ReadCommitted;
        Waiting.SetRange("Source Id", Rec.Id);
        Waiting.SetRange("Receipt State", "PA Receipt State"::Pending);
        exit(Waiting.Count());
    end;

    internal procedure FilterNeedingAttention()
    begin
        Rec.Reset();
        Rec.ReadIsolation := IsolationLevel::ReadCommitted;
        if Rec.FindSet() then
            repeat
                if Rec."Receipt Warning" or (Rec."Last Retrieval Error" <> '') or (Rec."Last Preparation Error" <> '') then
                    Rec.Mark(true);
            until Rec.Next() = 0;
        Rec.MarkedOnly(true);
    end;

    internal procedure OpenNeedingAttention()
    begin
        CheckPageAccess();
        FilterNeedingAttention();
        Page.Run(Page::"PA Sources", Rec);
    end;

    internal procedure OpenConfiguration()
    var
        Provider: Interface "PA Source";
        Configuration: Interface "PA Source Configuration";
    begin
        CheckPageAccess();
        CheckAdministrator();
        Provider := Rec.Type;
        if Provider is "PA Source Configuration" then begin
            Configuration := Provider as "PA Source Configuration";
            Configuration.OpenConfiguration(Rec);
        end;
    end;

    internal procedure CheckCanDelete()
    var
        Source: Record "PA Source Setup";
        Waiting: Record "PA Waiting Item";
        Stored: Record "Payables Agent Work Item";
        WorkItem: Codeunit "PA Work Item";
    begin
        if Rec.Id = ManualId() then
            Error(ManualDeleteErr);
        Source.ReadIsolation := IsolationLevel::UpdLock;
        Source.Get(Rec.Id);
        if not IsNullGuid(Source."Run ID") then
            Error(RetrievalActiveErr, Source.Name);
        Waiting.ReadIsolation := IsolationLevel::ReadCommitted;
        Waiting.SetRange("Source Id", Source.Id);
        Waiting.SetFilter("Preparation State", '<>%1', "PA Preparation State"::Done);
        if not Waiting.IsEmpty() then
            Error(PreparationPendingErr, Source.Name);
        Waiting.SetRange("Preparation State");
        Waiting.SetRange("Receipt State", "PA Receipt State"::Pending);
        if not Waiting.IsEmpty() then
            Error(ReceiptPendingErr, Source.Name);
        Stored.ReadIsolation := IsolationLevel::ReadCommitted;
        Stored.SetRange("Source Id", Source.Id);
        Stored.SetFilter("Admission Status", '<>%1', "PA Work Item Admission Status"::Rejected);
        if Stored.FindSet() then
            repeat
                if not WorkItem.Load(Stored.SystemId) or (WorkItem.GetState() <> "PA Work Item State"::Processed) then
                    Error(WorkOutstandingErr, Source.Name);
            until Stored.Next() = 0;
    end;

    internal procedure EnsureManual(): Guid
    var
        Source: Record "PA Source Setup";
    begin
        Source.ReadIsolation := IsolationLevel::ReadCommitted;
        if Source.Get(ManualId()) then
            exit(Source.Id);

        Source.Id := ManualId();
        Source.Type := "PA Source Type"::Upload;
        Source.Name := ManualNameLbl;
        Source.Enabled := true;
        Source."Retrieval Interval" := "PA Retrieval Interval"::Manual;
        Source."Review Policy" := "PA Email Review Policy"::Never;
        if not Source.Insert(true) then
            Source.Get(ManualId());
        exit(Source.Id);
    end;

    local procedure ManualId(): Guid
    begin
        // A reserved primary key makes concurrent first uploads converge on one row per company.
        exit('4db91cb3-cc08-46d1-85c2-46fe034a3516');
    end;

    local procedure CheckManual()
    begin
        if (Rec.Id = ManualId()) <> (Rec.Type = "PA Source Type"::Upload) then
            Error(ManualIdentityErr);
        if Rec.Type <> "PA Source Type"::Upload then
            exit;
        if not Rec.Enabled or (Rec."Retrieval Interval" <> "PA Retrieval Interval"::Manual) or
           not (Rec."Review Policy" in ["PA Email Review Policy"::Always, "PA Email Review Policy"::Never])
        then
            Error(ManualSettingsErr);
    end;
}
