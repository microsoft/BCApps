// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace System.Test.Agents.PayablesAgent;

using Microsoft.Agent.PayablesAgent;
using System.DataAdministration;
using System.Email;
using System.Environment;
using System.Utilities;

codeunit 134435 "PA Retention Tests"
{
    Subtype = Test;
    TestType = IntegrationTest;
    TestPermissions = Disabled;
    RequiredTestIsolation = Function;
    EventSubscriberInstance = Manual;
    TestHttpRequestPolicy = BlockOutboundRequests;
    Access = Internal;

    var
        Assert: Codeunit Assert;
        Fake: Codeunit "PA Fake Source";
        Receipts: Codeunit "PA Source Receipts";
        Source: Record "PA Source Setup";
        Waiting: Record "PA Waiting Item";
        Stored: Record "Payables Agent Work Item";
        Inbox: Record "Email Inbox";
        InterruptEntryNo: BigInteger;

#if not CLEAN30
    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure IndependentRetentionRulesStartDisabled()
    var
        Policy: Record "Retention Policy Setup";
        Rule: Record "Retention Policy Setup Line";
        Period: Record "Retention Period";
        Allowed: Codeunit "Reten. Pol. Allowed Tables";
        Retention: Codeunit "PA Retention";
        Setup: Codeunit "Retention Policy Setup";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 659512] RET-13, RET-14 Register one policy with two opt-in rules and protected blank dates.
        Initialize();

        // [GIVEN] Only PA-owned references are registered.
        Retention.RegisterTable();
        Assert.IsTrue(Allowed.IsAllowedTable(Database::"PA Retention Entry"), 'PA references allowed');
        Assert.AreEqual("Reten. Pol. Filtering"::"PA Retention", Allowed.GetRetenPolFiltering(Database::"PA Retention Entry"), 'PA selection');
        Assert.AreEqual("Reten. Pol. Deleting"::"PA Retention", Allowed.GetRetenPolDeleting(Database::"PA Retention Entry"), 'PA deletion');

        // [WHEN] A user creates a standard policy.
        Policy.Validate("Table ID", Database::"PA Retention Entry");
        Policy.Insert(true);

        // [THEN] No automatic deletion is selected.
        Assert.IsFalse(Policy."Apply to all records", 'Use separate rules');
        Assert.IsFalse(Policy.Enabled, 'Not enabled');
        Rule.SetRange("Table ID", Policy."Table ID");
        Assert.AreEqual(3, Rule.Count(), 'Two independent rules and one mandatory protection');
        Rule.FindFirst();
        Assert.IsTrue(Rule.IsLocked(), 'Blank dates are protected');
        Period.Get(Rule."Retention Period");
        Assert.AreEqual("Retention Period Enum"::"Never Delete", Period."Retention Period", 'Protected indefinitely');
        Rule.SetRange(Enabled, false);
        Assert.AreEqual(2, Rule.Count(), 'Two independent opt-in rules');
        Assert.AreEqual('Not cleaned up automatically', Retention.PolicyDescription("PA Retention Type"::"Stored Email"), 'No automatic email rule');

        // [WHEN] Only the email line is automatic.
        Rule.FindFirst();
        Rule.Validate("Retention Period", Setup.FindOrCreateRetentionPeriod("Retention Period Enum"::"1 Month"));
        Rule.Validate(Enabled, true);
        Rule.Modify(true);
        Policy.Enabled := true;
        Policy.Manual := false;
        Policy.Modify();

        // [THEN] The document line remains off and switching to manual removes the automatic promise.
        Assert.AreEqual('PA cleanup: 1 month after the last task finishes', Retention.PolicyDescription("PA Retention Type"::"Stored Email"), 'Email rule');
        Assert.AreEqual('Not cleaned up automatically', Retention.PolicyDescription("PA Retention Type"::"Work Item Document"), 'Independent document rule');
        Policy.Manual := true;
        Policy.Modify();
        Assert.AreEqual('Not cleaned up automatically', Retention.PolicyDescription("PA Retention Type"::"Stored Email"), 'Manual rule');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure RejectedPdfExpiryRechecksCurrentRule()
    var
        Entry: Record "PA Retention Entry";
        Policy: Record "Retention Policy Setup";
        Rule: Record "Retention Policy Setup Line";
        TempFilter: Record "Reten. Pol. Filtering Param" temporary;
        TempDelete: Record "Reten. Pol. Deleting Param" temporary;
        Retention: Codeunit "PA Retention";
        Setup: Codeunit "Retention Policy Setup";
        EnvironmentInformation: Codeunit "Environment Information";
        Intake: Codeunit "PA Work Item Intake";
        WorkItem: Codeunit "PA Work Item";
        Pdf: Codeunit "Temp Blob";
        Selected: RecordRef;
        Content: InStream;
        ExpiredAt: DateTime;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 659512] RET-09, RET-18, RET-21 Re-read the rule and date before deleting a taskless rejected PDF.
        Assert.IsFalse(EnvironmentInformation.CanStartSession(), 'Requires isolation for the cleanup retry');
        Initialize();

        // [GIVEN] A taskless rejection whose document has aged beyond the chosen period.
        Fake.CreatePdf(Pdf, 1);
        Pdf.CreateInStream(Content);
        Intake.SaveUpload('rejected.pdf', Content, WorkItem);
        WorkItem.MarkRejected('Rejected by policy');
        Stored.GetBySystemId(WorkItem.GetId());
        Stored.SetExtractedText('Retained test text');
        Stored.Modify();
        Entry.SetRange("Linked Record", Stored.RecordId());
        Entry.FindFirst();
        ExpiredAt := CreateDateTime(CalcDate('<-40D>', Today()), 120000T);
        Entry."Retention Starts At" := ExpiredAt;
        Entry.Modify();
        Retention.RegisterTable();
        Policy.Validate("Table ID", Database::"PA Retention Entry");
        Policy.Insert(true);
        Rule.SetRange("Table ID", Policy."Table ID");
        Rule.FindLast();
        Rule.Validate("Retention Period", Setup.FindOrCreateRetentionPeriod("Retention Period Enum"::"1 Month"));
        Rule.Validate(Enabled, true);
        Rule.Modify(true);
        Policy.Manual := true;
        Policy.Validate(Enabled, true);
        Policy.Modify(true);
        Assert.AreEqual('Not cleaned up automatically', Retention.PolicyDescription("PA Retention Type"::"Work Item Document"), 'Manual only');
        Assert.IsTrue(Retention.ApplyRetentionPolicySubSetFilters(Policy, Selected, TempFilter), 'At least one candidate');
        Selected.Field(Entry.FieldNo("Entry No.")).SetRange(Entry."Entry No.");
        Assert.AreEqual(1, Selected.Count(), 'Selected the test document');

        // [WHEN] The date or rule changes after selection.
        Entry."Retention Starts At" := 0DT;
        Entry.Modify();
        Assert.IsFalse(Retention.DeleteIfEligible(Entry."Entry No."), 'Blank date');
        Entry."Retention Starts At" := ExpiredAt;
        Entry.Modify();
        Rule.Validate(Enabled, false);
        Rule.Modify(true);
        Assert.IsFalse(Retention.DeleteIfEligible(Entry."Entry No."), 'Rule disabled');
        Rule.Validate(Enabled, true);
        Rule.Modify(true);

        // [WHEN] The PDF has been cleared but deletion of its retention entry fails.
        InterruptEntryNo := Entry."Entry No.";
        Commit();
        BindSubscription(this);
        asserterror Retention.DeleteIfEligible(InterruptEntryNo);
        UnbindSubscription(this);

        // [THEN] Both the reference and all document content survive for retry.
        Assert.ExpectedError('Interrupted retention deletion');
        Assert.ExpectedErrorCode('Dialog');
        Assert.IsTrue(Entry.Get(InterruptEntryNo), 'Retention reference restored');
        Stored.GetBySystemId(WorkItem.GetId());
        Assert.IsTrue(Stored."File Content".HasValue(), 'PDF restored');
        Assert.IsTrue(Stored.HasExtractedText(), 'Extracted text restored');

        // [THEN] Manual cleanup deletes only the selected content and its entry, once.
        TempDelete."User Invoked Run" := true;
        TempDelete."Max. Number of Rec. to Delete" := 1;
        Retention.DeleteRecords(Selected, TempDelete);
        Assert.IsFalse(Entry.Get(Entry."Entry No."), 'Reference removed');
        Assert.IsFalse(Retention.DeleteIfEligible(Entry."Entry No."), 'No repeat deletion');
        Stored.GetBySystemId(WorkItem.GetId());
        Assert.IsFalse(Stored."File Content".HasValue(), 'PDF removed');
        Assert.IsFalse(Stored.HasExtractedText(), 'Extracted text removed');
        Assert.AreEqual("PA Content Type"::None, Stored."Content Type", 'Content type cleared');
        Assert.AreEqual('Rejected by policy', Stored."Rejection Reason", 'Rejection retained');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure RejectedDocumentHasOneIndependentClock()
    var
        Entry: Record "PA Retention Entry";
        Intake: Codeunit "PA Work Item Intake";
        Retention: Codeunit "PA Retention";
        WorkItem: Codeunit "PA Work Item";
        Pdf: Codeunit "Temp Blob";
        Content: InStream;
        StartedAt: DateTime;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 659512] RET-10, RET-18 Keep the first taskless rejection time, with no email entry for Manual.
        Initialize();

        // [GIVEN] A rejection without content and a retained Manual PDF.
        Retention.TrackDocument(Stored.SystemId);
        Entry.SetRange("Linked Record", Stored.RecordId());
        Assert.IsTrue(Entry.IsEmpty(), 'No clock for a content-free rejection');
        Fake.CreatePdf(Pdf, 1);
        Pdf.CreateInStream(Content);
        Intake.SaveUpload('invoice.pdf', Content, WorkItem);
        Stored.GetBySystemId(WorkItem.GetId());
        Entry.SetRange("Linked Record", Stored.RecordId());
        Assert.AreEqual(1, Entry.Count(), 'One document reference');
        Entry.FindFirst();
        Assert.AreEqual("PA Retention Type"::"Work Item Document", Entry."Retention Type", 'Document');
        Assert.AreEqual(0DT, Entry."Retention Starts At", 'Pending work has no start date');

        // [WHEN] A permanent rejection is followed by a date refresh.
        WorkItem.MarkRejected('Rejected by policy');
        Entry.Get(Entry."Entry No.");
        StartedAt := Entry."Retention Starts At";
        Retention.RefreshDates(WorkItem.GetId());

        // [THEN] No task completion was invented and the saved PDF is intact.
        Entry.Get(Entry."Entry No.");
        Assert.AreNotEqual(0DT, StartedAt, 'First rejection started retention');
        Assert.AreEqual(StartedAt, Entry."Retention Starts At", 'Unchanged start time');
        Stored.GetBySystemId(WorkItem.GetId());
        Assert.AreEqual(0DT, Stored."Finished At", 'No fabricated completion');
        Assert.IsTrue(Stored."File Content".HasValue(), 'No policy, no deletion');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    [HandlerFunctions('ConfirmResolution')]
    procedure ReceiptResolutionIsAudited()
    var
        Resolution: Record "PA Receipt Resolution";
        BeforeResolution: DateTime;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 659512] ACK-09, RET-02, RET-17 A pending receipt protects a rejected original.
        Initialize();

        // [GIVEN] Rejection occurs first.
        Receipts.CheckRejectedCleanup(Waiting."Linked Record");
        Assert.IsTrue(Inbox.Get(Waiting."Linked Record"), 'Keep email while pending');

        // [WHEN] An administrator confirms manual resolution.
        BeforeResolution := CurrentDateTime();
        Receipts.ResolveReceipt(Waiting."Entry No.", 'Mailbox retired');
        Waiting.Get(Waiting."Entry No.");

        // [THEN] Keep the rejection and the audit, not the local email.
        Assert.AreEqual("PA Receipt State"::ManuallyResolved, Waiting."Receipt State", 'Not confirmed');
        Assert.IsFalse(Inbox.Get(Waiting."Linked Record"), 'Settled rejection releases local email');
        Assert.IsTrue(Stored.Get(Stored."Entry No."), 'History');
        Source.Delete(true);
        Resolution.SetRange("Source Id", Source.Id);
        Assert.AreEqual(1, Resolution.Count(), 'Permanent audit');
        Resolution.FindFirst();
        Assert.AreEqual(Waiting."Item Id", Resolution."Item Id", 'Full ID');
        Assert.AreEqual(UserSecurityId(), Resolution."Resolved By", 'Actor');
        Assert.IsTrue(Resolution."Resolved At" >= BeforeResolution, 'Resolution time');
        Assert.AreEqual('Mailbox retired', Resolution.Reason, 'Reason');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    [HandlerFunctions('ConfirmResolution')]
    procedure RejectionAndReceiptCommute()
    var
        Sibling: Record "Payables Agent Work Item";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 659512] RET-06, RET-17 A received sibling protects the shared email after resolution.
        Initialize();

        // [GIVEN] One rejected invoice and one outstanding sibling.
        Sibling."Source Id" := Source.Id;
        Sibling."Linked Record" := Waiting."Linked Record";
        Sibling."Source Item Id" := Waiting."Item Id";
        Sibling.Insert(true);
        Receipts.ResolveReceipt(Waiting."Entry No.", 'Mailbox retired');
        Assert.IsTrue(Inbox.Get(Waiting."Linked Record"), 'Keep the original for the other invoice');

        // [WHEN] The last sibling is rejected.
        Sibling."Admission Status" := "PA Work Item Admission Status"::Rejected;
        Sibling.Modify();
        Receipts.CheckRejectedCleanup(Waiting."Linked Record");
        Receipts.CheckRejectedCleanup(Waiting."Linked Record");

        // [THEN] Repeated cleanup keeps both work items.
        Assert.IsFalse(Inbox.Get(Waiting."Linked Record"), 'Email removed');
        Stored.SetRange("Source Id", Source.Id);
        Assert.AreEqual(2, Stored.Count(), 'Keep both rejections');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    [HandlerFunctions('CancelResolution')]
    procedure CancelLeavesReceiptPending()
    var
        Resolution: Record "PA Receipt Resolution";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 659512] ACK-09 Cancellation has no effect.
        Initialize();

        // [WHEN] The administrator cancels.
        Receipts.ResolveReceipt(Waiting."Entry No.", 'Mailbox retired');

        // [THEN] Keep pending state without an audit event.
        Waiting.Get(Waiting."Entry No.");
        Assert.AreEqual("PA Receipt State"::Pending, Waiting."Receipt State", 'Pending');
        Resolution.SetRange("Source Id", Source.Id);
        Assert.IsTrue(Resolution.IsEmpty(), 'No audit on cancellation');
        Assert.IsTrue(Inbox.Get(Waiting."Linked Record"), 'Keep original');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure RequireResolutionReason()
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 659512] ACK-09 Do not resolve a pending receipt without a reason.
        Initialize();

        // [WHEN] The reason is blank.
        asserterror Receipts.ResolveReceipt(Waiting."Entry No.", '   ');

        // [THEN] Refuse the action before confirmation.
        Assert.ExpectedError('reason');
        Assert.ExpectedErrorCode('Dialog');
    end;

    local procedure Initialize()
    begin
        Fake.PrepareCompany();
        Fake.CreateSource(Source);
        Clear(Waiting);
        Waiting."Source Id" := Source.Id;
        Waiting."Item Id" := PadStr('opaque', 2048, 'x');
        Waiting."Linked Record" := Fake.CreateOriginal();
        Waiting."Receipt State" := "PA Receipt State"::Pending;
        Waiting."Preparation State" := "PA Preparation State"::Done;
        Waiting.Insert(true);
        Clear(Stored);
        Stored."Source Id" := Source.Id;
        Stored."Source Item Id" := Waiting."Item Id";
        Stored."Linked Record" := Waiting."Linked Record";
        Stored."Admission Status" := "PA Work Item Admission Status"::Rejected;
        Stored.Insert(true);
    end;

    [EventSubscriber(ObjectType::Table, Database::"PA Retention Entry", 'OnBeforeDeleteEvent', '', false, false)]
    local procedure InterruptRetentionDeletion(var Rec: Record "PA Retention Entry"; RunTrigger: Boolean)
    begin
        if Rec."Entry No." = InterruptEntryNo then
            Error('Interrupted retention deletion');
    end;

    [ConfirmHandler]
    procedure ConfirmResolution(Question: Text[1024]; var Reply: Boolean)
    begin
        Reply := true;
    end;

    [ConfirmHandler]
    procedure CancelResolution(Question: Text[1024]; var Reply: Boolean)
    begin
        Reply := false;
    end;
#endif
}
