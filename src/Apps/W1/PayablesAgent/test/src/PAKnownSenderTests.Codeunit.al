// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace System.Test.Agents.PayablesAgent;

using Microsoft.Agent.PayablesAgent;
using System.Email;

codeunit 133703 "PA Known Sender Tests"
{
    Subtype = Test;
    TestType = Uncategorized;
    TestPermissions = Disabled;
    Access = Internal;

    var
        Assert: Codeunit Assert;
        PATestFixtures: Codeunit "PA Test Fixtures";
        KnownSenders: Codeunit "PA Known Senders";

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure TrustOnlyConfirmedNonInbox()
    var
        Source: Record "PA Source Setup";
        Location: Record "PA Outlook Setup";
        Sender: Record "PA Known Sender";
        WorkItem: Codeunit "PA Work Item";
        Setup: Codeunit "PA Setup";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 659512] REV-01, REV-02 Use the stored folder identity, never its display name.
        Setup.LoadOrCreateSetup();

        // [GIVEN] A saved item from a sender with Ask and a custom folder named Inbox.
        CreateSenderItem(WorkItem, 'Authentication-Results', 'compauth=fail');
        Source.Id := WorkItem.GetSourceId();
        Source.Insert(true);
        Sender."Source Id" := Source.Id;
        Sender.Email := WorkItem.GetSenderAddress();
        Sender."Sender Policy" := "PA Sender Policy"::Ask;
        Sender.Insert();
        Location.Init();
        Location."Source Id" := Source.Id;
        Location."Email Account Id" := CreateGuid();
        Location."Folder Name" := 'Inbox';
        Location."Folder Id" := 'custom-id';
        Location.Insert(true);
        Assert.IsTrue(KnownSenders.ShouldRequestReview(WorkItem, "PA Email Review Policy"::OnlyIfUntrusted), 'Unknown folder');

        // [WHEN] The saved Inbox identity confirms that the folder is different.
        Location."Inbox Folder Id" := 'default-id';
        Location.Modify(true);

        // [THEN] Only the trusted folder overrides Ask. The explicit default folder still requires review.
        Assert.IsFalse(KnownSenders.ShouldRequestReview(WorkItem, "PA Email Review Policy"::OnlyIfUntrusted), 'Trusted folder');
        Location."Folder Id" := 'default-id';
        Location."Folder Name" := 'Posteingang';
        Location.Modify(true);
        Assert.IsTrue(KnownSenders.ShouldRequestReview(WorkItem, "PA Email Review Policy"::OnlyIfUntrusted), 'Localized Inbox');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure VerifiedSenderIsScopedToSource()
    var
        Sender: Record "PA Known Sender";
        Inbox: Record "Email Inbox";
        First: Codeunit "PA Work Item";
        Second: Codeunit "PA Work Item";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 659512] REV-04, REV-05, REV-06, REV-07, SND-02, RET-16 An approval applies to one source only.
        CreateSenderItem(First, 'Authentication-Results', 'compauth=pass');
        CreateSenderItem(Second, 'Authentication-Results', 'compauth=pass');

        // [GIVEN] A verified external supplier on two sources.
        Assert.IsTrue(KnownSenders.ShouldRequestReview(First, "PA Email Review Policy"::OnlyIfUntrusted), 'Unknown external');
        Sender."Source Id" := First.GetSourceId();
        Sender.Email := First.GetSenderAddress();
        Sender."Sender Policy" := "PA Sender Policy"::Ask;
        Sender.Insert();
        Assert.IsTrue(KnownSenders.ShouldRequestReview(First, "PA Email Review Policy"::OnlyIfUntrusted), 'Explicit Ask');

        // [WHEN] The first source approves this supplier.
        Sender."Sender Policy" := "PA Sender Policy"::Approve;
        Sender.Modify();

        // [THEN] The second source and explicit review choices remain independent.
        Assert.IsFalse(KnownSenders.ShouldRequestReview(First, "PA Email Review Policy"::OnlyIfUntrusted), 'Approved and verified');
        Assert.IsTrue(KnownSenders.ShouldRequestReview(Second, "PA Email Review Policy"::OnlyIfUntrusted), 'Other source');
        Assert.IsTrue(KnownSenders.ShouldRequestReview(First, "PA Email Review Policy"::Always), 'Always');
        Assert.IsFalse(KnownSenders.ShouldRequestReview(First, "PA Email Review Policy"::Never), 'Never');
        Inbox.Get(First.GetLinkedRecord());
        Inbox.Delete(true);
        Assert.IsTrue(KnownSenders.ShouldRequestReview(First, "PA Email Review Policy"::OnlyIfUntrusted), 'Missing headers cannot prove approval');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure InternalAndUnverifiedSenders()
    var
        Sender: Record "PA Known Sender";
        WorkItem: Codeunit "PA Work Item";
        Failed: Codeunit "PA Work Item";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 659512] REV-01, REV-05, REV-06, REV-07 Treat failed authentication as unverified.
        CreateSenderItem(WorkItem, 'X-MS-Exchange-Organization-AuthAs', 'Internal');
        CreateSenderItem(Failed, 'Authentication-Results', 'compauth=fail');

        // [GIVEN] An internal sender and a sender with failed authentication.
        Assert.IsFalse(KnownSenders.ShouldRequestReview(WorkItem, "PA Email Review Policy"::OnlyIfUntrusted), 'Unknown internal');
        Assert.IsTrue(KnownSenders.ShouldRequestReview(Failed, "PA Email Review Policy"::OnlyIfUntrusted), 'Unknown unverified');

        // [WHEN] The supervisor sets Ask and then Approve.
        Sender."Source Id" := WorkItem.GetSourceId();
        Sender.Email := WorkItem.GetSenderAddress();
        Sender."Sender Policy" := "PA Sender Policy"::Ask;
        Sender.Insert();
        Assert.IsTrue(KnownSenders.ShouldRequestReview(WorkItem, "PA Email Review Policy"::OnlyIfUntrusted), 'Internal Ask');
        Sender."Sender Policy" := "PA Sender Policy"::Approve;
        Sender.Modify();
        Sender.Id := 0;
        Sender."Source Id" := Failed.GetSourceId();
        Sender.Insert();

        // [THEN] Only the authenticated sender can skip review.
        Assert.IsFalse(KnownSenders.ShouldRequestReview(WorkItem, "PA Email Review Policy"::OnlyIfUntrusted), 'Internal Approve');
        Assert.IsTrue(KnownSenders.ShouldRequestReview(Failed, "PA Email Review Policy"::OnlyIfUntrusted), 'Failed authentication');
    end;

    [Test]
    procedure RecordIfNewInsertsNewSender()
    var
        PAKnownSender: Record "PA Known Sender";
        WorkItem: Codeunit "PA Work Item";
        // Synthetic sender address is the input to this email-source fixture.
#pragma warning disable AA0240
        SenderEmailTok: Label 'first-sender@contoso.com', Locked = true;
#pragma warning restore AA0240
    begin
        // [SCENARIO] Recording a sender for the first time adds it as a known sender.
        // [GIVEN] A clean Known Sender table and an email work item received from a sender.
        PAKnownSender.DeleteAll();
        CreateLegacySenderItem(SenderEmailTok, WorkItem);

        // [WHEN] The agent-side recording path runs.
        PAKnownSender.RecordIfNew(WorkItem);

        // [THEN] One row exists for that sender.
        PAKnownSender.SetRange(Email, SenderEmailTok);
        Assert.RecordCount(PAKnownSender, 1);
    end;

    [Test]
    procedure RecordIfNewInsertsOnceAcrossRepeatedCalls()
    var
        PAKnownSender: Record "PA Known Sender";
        WorkItem: Codeunit "PA Work Item";
        // Synthetic sender address is the input to this email-source fixture.
#pragma warning disable AA0240
        SenderEmailTok: Label 'pipeline-sender@contoso.com', Locked = true;
#pragma warning restore AA0240
    begin
        // [SCENARIO] Recording the same sender repeatedly adds it only once.
        // [GIVEN] A clean Known Sender table and an email work item received from a sender.
        PAKnownSender.DeleteAll();
        CreateLegacySenderItem(SenderEmailTok, WorkItem);

        // [WHEN] The recording path fires multiple times for the same sender
        // [WHEN] (simulating repeated pipeline steps within an agent session).
        PAKnownSender.RecordIfNew(WorkItem);
        PAKnownSender.RecordIfNew(WorkItem);
        PAKnownSender.RecordIfNew(WorkItem);

        // [THEN] Exactly one row exists for that sender.
        PAKnownSender.SetRange(Email, SenderEmailTok);
        Assert.RecordCount(PAKnownSender, 1);
    end;

    [Test]
    procedure RecordIfNewIgnoresUploads()
    var
        PAKnownSender: Record "PA Known Sender";
        WorkItem: Codeunit "PA Work Item";
    begin
        // [SCENARIO] A manually uploaded PDF has no sender, so recording it adds no known sender.
        // [GIVEN] A clean Known Sender table and an uploaded work item.
        PAKnownSender.DeleteAll();
        Assert.IsTrue(PATestFixtures.ReceiveUpload('invoice.pdf', WorkItem), 'The upload should be received as a work item');

        // [WHEN] The agent-side recording path runs.
        PAKnownSender.RecordIfNew(WorkItem);

        // [THEN] No known sender is added.
        Assert.TableIsEmpty(Database::"PA Known Sender");
    end;

    local procedure CreateLegacySenderItem(SenderEmail: Text; var WorkItem: Codeunit "PA Work Item")
    var
        Stored: Record "Payables Agent Work Item";
    begin
        Assert.IsTrue(PATestFixtures.ReceiveEmail(SenderEmail, 'Invoice', WorkItem), 'The email should be received as a work item');
        Stored.GetBySystemId(WorkItem.GetId());
        Clear(Stored."Source Id");
        Stored.Modify();
        WorkItem.Refresh();
    end;

    local procedure CreateSenderItem(var WorkItem: Codeunit "PA Work Item"; HeaderName: Text; HeaderValue: Text)
    var
        Inbox: Record "Email Inbox";
        EmailMessage: Codeunit "Email Message";
    begin
        Assert.IsTrue(PATestFixtures.ReceiveEmail('supplier@example.com', 'Invoice', WorkItem), 'Received email');
        EmailMessage.Create('test@example.com', 'Invoice', '', false);
        EmailMessage.SetHeader(HeaderName, HeaderValue);
        EmailMessage.FlushHeaders();
        Inbox.Get(WorkItem.GetLinkedRecord());
        Inbox."Message Id" := EmailMessage.GetId();
        Inbox.Modify();
    end;
}
