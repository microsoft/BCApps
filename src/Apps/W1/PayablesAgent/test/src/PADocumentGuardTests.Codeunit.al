// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace System.Test.Agents.PayablesAgent;

using Microsoft.Agent.PayablesAgent;
using Microsoft.Purchases.Document;
using System.Agents;
using System.Automation;

codeunit 133739 "PA Document Guard Tests"
{
    Subtype = Test;
    TestType = UnitTest;
    TestPermissions = Disabled;
    Access = Internal;

    var
        Assert: Codeunit Assert;
        Fixtures: Codeunit "PA Test Fixtures";
        Guard: Codeunit "PA Document Guard";

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure CurrentRequest()
    var
        TempStep: Record "Agent Task Timeline Step" temporary;
        WorkItem: Codeunit "PA Work Item";
    begin
        TempStep.Category := TempStep.Category::Present;
        TempStep.Type := TempStep.Type::UserInterventionRequest;
        TempStep."User Intervention Request Type" := TempStep."User Intervention Request Type"::ReviewRecord;
        Assert.AreEqual("PA Request Kind"::Review, WorkItem.ClassifyRequest(true, TempStep), 'Review of a record.');
        TempStep."User Intervention Request Type" := TempStep."User Intervention Request Type"::Assistance;
        Assert.AreEqual("PA Request Kind"::Help, WorkItem.ClassifyRequest(true, TempStep), 'Assistance on any page.');
        TempStep."User Intervention Request Type" := TempStep."User Intervention Request Type"::Permission;
        Assert.AreEqual("PA Request Kind"::Permission, WorkItem.ClassifyRequest(true, TempStep), 'Permission on any page.');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure ClosedRequest()
    var
        TempStep: Record "Agent Task Timeline Step" temporary;
        WorkItem: Codeunit "PA Work Item";
    begin
        TempStep.Category := TempStep.Category::Present;
        TempStep.Type := TempStep.Type::UserInterventionRequest;
        TempStep."User Intervention Request Type" := TempStep."User Intervention Request Type"::ReviewRecord;
        Assert.AreEqual("PA Request Kind"::None, WorkItem.ClassifyRequest(false, TempStep), 'A stale review cannot block posting.');
        TempStep.Category := TempStep.Category::Past;
        Assert.AreEqual("PA Request Kind"::Help, WorkItem.ClassifyRequest(true, TempStep), 'Past review is not current.');
        TempStep.Category := TempStep.Category::Future;
        Assert.AreEqual("PA Request Kind"::Help, WorkItem.ClassifyRequest(true, TempStep), 'Planned review is not current.');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure MissingOrUnknownDetailRequiresHelp()
    var
        TempStep: Record "Agent Task Timeline Step" temporary;
        WorkItem: Codeunit "PA Work Item";
    begin
        Assert.AreEqual("PA Request Kind"::Help, WorkItem.ClassifyRequest(true, TempStep), 'Missing request detail must not unblock an active request.');
        TempStep.Category := TempStep.Category::Present;
        TempStep.Type := TempStep.Type::UserInterventionRequest;
        TempStep."User Intervention Request Type" := TempStep."User Intervention Request Type"::Retry;
        Assert.AreEqual("PA Request Kind"::Help, WorkItem.ClassifyRequest(true, TempStep), 'Unknown types are help.');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure NoRequestWithoutOwnedTask()
    var
        Header: Record "Purchase Header";
        WorkItem: Codeunit "PA Work Item";
    begin
        Header."Document Type" := Header."Document Type"::Invoice;
        Header."No." := CopyStr(Format(CreateGuid(), 0, 4), 1, MaxStrLen(Header."No."));
        Header.Insert();
        Guard.CheckDocument(Header);
        Assert.IsTrue(Fixtures.ReceiveUpload('invoice.pdf', WorkItem), 'Expected a receipt.');
        Fixtures.SetWorkItemOutcomeForTest(WorkItem.GetId(), Header.RecordId());
        Assert.IsTrue(WorkItem.LoadByOutcome(Header.RecordId()), 'The document must be associated with a receipt.');
        Assert.AreEqual("PA Request Kind"::None, WorkItem.GetOpenRequest(), 'No live task exists.');
        Guard.CheckDocument(Header);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure ReusedNumberDoesNotInheritOutcome()
    var
        Header: Record "Purchase Header";
        LibraryPurchase: Codeunit "Library - Purchase";
        WorkItem: Codeunit "PA Work Item";
        OriginalId: RecordId;
    begin
        LibraryPurchase.CreatePurchHeader(Header, Header."Document Type"::Invoice, LibraryPurchase.CreateVendorNo());
        OriginalId := Header.RecordId();
        Assert.IsTrue(Fixtures.ReceiveUpload('invoice.pdf', WorkItem), 'Expected a receipt.');
        Fixtures.SetWorkItemOutcomeForTest(WorkItem.GetId(), OriginalId);
        Header.Delete(true);
        Header.Init();
        Header.Insert();
        Assert.AreEqual(OriginalId, Header.RecordId(), 'Reuse the original document number.');
        Assert.IsFalse(WorkItem.LoadByOutcome(OriginalId), 'Document number reuse must not link the new invoice to a deleted outcome.');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure NativeWorkflowErrorPreserved()
    var
        Header: Record "Purchase Header";
        ApprovalsMgmt: Codeunit "Approvals Mgmt.";
        LibraryWorkflow: Codeunit "Library - Workflow";
    begin
        LibraryWorkflow.DisableAllWorkflows();
        Header."Document Type" := Header."Document Type"::"Credit Memo";
        Header."No." := CopyStr(Format(CreateGuid(), 0, 4), 1, MaxStrLen(Header."No."));
        Header.Insert();
        asserterror ApprovalsMgmt.CheckPurchaseApprovalPossible(Header);
        Assert.ExpectedError('No approval workflow for this record type is enabled.');
    end;
}
