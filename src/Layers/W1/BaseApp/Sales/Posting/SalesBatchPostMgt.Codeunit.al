// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Sales.Posting;

using Microsoft.Finance.Analysis;
using Microsoft.Foundation.BatchProcessing;
using Microsoft.Foundation.NoSeries;
using Microsoft.Intercompany.Outbox;
using Microsoft.Inventory.Analysis;
using Microsoft.Sales.Document;
using Microsoft.Sales.History;
using Microsoft.Sales.Setup;
using System.Automation;
using System.Threading;
using System.Utilities;

/// <summary>
/// Manages batch posting of multiple sales documents with support for parameter configuration and job queue processing.
/// </summary>
codeunit 1371 "Sales Batch Post Mgt."
{
    EventSubscriberInstance = Manual;
    Permissions = TableData "Batch Processing Parameter" = rimd,
                  TableData "Batch Processing Session Map" = rimd;
    TableNo = "Sales Header";

    trigger OnRun()
    var
        SalesHeader: Record "Sales Header";
        SalesBatchPostMgt: Codeunit "Sales Batch Post Mgt.";
        UpdateAnalysisView: Codeunit "Update Analysis View";
        UpdateItemAnalysisView: Codeunit "Update Item Analysis View";
    begin
        SalesHeader.Copy(Rec);

        BindSubscription(SalesBatchPostMgt);  // also disables automatic update of Analysis Views
        SalesBatchPostMgt.SetPostingCodeunitId(PostingCodeunitId);
        SalesBatchPostMgt.SetBatchProcessor(BatchProcessingMgt);
        SalesBatchPostMgt.Code(SalesHeader);
        Rec := SalesHeader;
        UnBindSubscription(SalesBatchPostMgt);  // reenable automatic update of Analysis Views

        UpdateAnalysisView.UpdateAll(0, true);
        UpdateItemAnalysisView.UpdateAll(0, true);
    end;

    var
        BatchProcessingMgt: Codeunit "Batch Processing Mgt.";
        PostingCodeunitId: Integer;
        PostingDateIsNotSetErr: Label 'Enter the posting date.';
        BatchPostingMsg: Label 'Batch posting of sales documents.';
        ApprovalPendingErr: Label 'Cannot post sales document no. %1 of type %2 because it is pending approval.', Comment = '%1 = Document No.; %2 = Document Type';
        ApprovalWorkflowErr: Label 'Cannot post sales document no. %1 of type %2 due to the approval workflow.', Comment = '%1 = Document No.; %2 = Document Type';
        InterCompanyZipFileNamePatternTok: Label 'Sales IC Batch - %1.zip', Comment = '%1 - today date, Sample: Sales IC Batch - 23-01-2024.zip';
        ProcessBarMsg: Label 'Processing: @1@@@@@@@', Comment = '1 - overall progress';

    /// <summary>
    /// Runs batch posting of sales documents with the specified posting parameters.
    /// </summary>
    /// <param name="SalesHeader">Specifies the sales header records to be batch posted.</param>
    /// <param name="ReplacePostingDate">Specifies whether to replace the posting date on the documents.</param>
    /// <param name="PostingDate">Specifies the posting date to use when ReplacePostingDate is true.</param>
    /// <param name="ReplaceDocumentDate">Specifies whether to replace the document date on the documents.</param>
    /// <param name="CalcInvoiceDiscount">Specifies whether to calculate invoice discount before posting.</param>
    /// <param name="Ship">Specifies whether to post shipment for orders.</param>
    /// <param name="Invoice">Specifies whether to post invoice.</param>
    procedure RunBatch(var SalesHeader: Record "Sales Header"; ReplacePostingDate: Boolean; PostingDate: Date; ReplaceDocumentDate: Boolean; CalcInvoiceDiscount: Boolean; Ship: Boolean; Invoice: Boolean)
    var
        TempErrorMessage: Record "Error Message" temporary;
        SalesBatchPostMgt: Codeunit "Sales Batch Post Mgt.";
        ErrorMessages: Page "Error Messages";
    begin
        OnBeforeRunBatch(SalesHeader, ReplacePostingDate, PostingDate, ReplaceDocumentDate, Ship, Invoice);

        if ReplacePostingDate and (PostingDate = 0D) then
            Error(PostingDateIsNotSetErr);

        BatchProcessingMgt.SetParameter(Enum::"Batch Posting Parameter Type"::Invoice, Invoice);
        BatchProcessingMgt.SetParameter(Enum::"Batch Posting Parameter Type"::Ship, Ship);
        BatchProcessingMgt.SetParameter(Enum::"Batch Posting Parameter Type"::"Calculate Invoice Discount", CalcInvoiceDiscount);
        BatchProcessingMgt.SetParameter(Enum::"Batch Posting Parameter Type"::"Posting Date", PostingDate);
        BatchProcessingMgt.SetParameter(Enum::"Batch Posting Parameter Type"::"Replace Posting Date", ReplacePostingDate);
        BatchProcessingMgt.SetParameter(Enum::"Batch Posting Parameter Type"::"Replace Document Date", ReplaceDocumentDate);
        OnRunBatchOnAfterAddParameters(BatchProcessingMgt, SalesBatchPostMgt, PostingCodeunitId);

        SalesBatchPostMgt.SetBatchProcessor(BatchProcessingMgt);
        Commit();
        if SalesBatchPostMgt.Run(SalesHeader) then;
        BatchProcessingMgt.ResetBatchID();
        if GuiAllowed then begin
            BatchProcessingMgt.GetErrorMessages(TempErrorMessage);

            if TempErrorMessage.FindFirst() then begin
                ErrorMessages.SetRecords(TempErrorMessage);
                ErrorMessages.Run();
            end;
        end;
    end;

    /// <summary>
    /// Runs batch posting with a confirmation dialog and error handling UI.
    /// </summary>
    /// <param name="SalesHeader">Specifies the sales header records to be batch posted.</param>
    /// <param name="TotalCount">Specifies the total number of documents selected for batch posting.</param>
    /// <param name="Question">Specifies the confirmation question to display to the user.</param>
    procedure RunWithUI(var SalesHeader: Record "Sales Header"; TotalCount: Integer; Question: Text)
    var
        ErrorContextElement: Codeunit "Error Context Element";
        ErrorMessageMgt: Codeunit "Error Message Management";
        ErrorMessageHandler: Codeunit "Error Message Handler";
        SalesBatchPostMgt: Codeunit "Sales Batch Post Mgt.";
        IsHandled: Boolean;
    begin
        IsHandled := false;
        OnBeforeRunWithUI(SalesHeader, TotalCount, Question, IsHandled);
        if IsHandled then
            exit;

        if not Confirm(StrSubstNo(Question, SalesHeader.Count, TotalCount), true) then
            exit;

        ErrorMessageMgt.Activate(ErrorMessageHandler);
        ErrorMessageMgt.PushContext(ErrorContextElement, DATABASE::"Sales Header", 0, BatchPostingMsg);
        SalesBatchPostMgt.SetBatchProcessor(BatchProcessingMgt);
        Commit();
        if SalesBatchPostMgt.Run(SalesHeader) then;
        BatchProcessingMgt.ResetBatchID();

        if ErrorMessageMgt.GetLastErrorID() > 0 then
            ErrorMessageHandler.ShowErrors();
    end;

    /// <summary>
    /// Gets the batch processing management codeunit instance used for batch posting.
    /// </summary>
    /// <param name="ResultBatchProcessingMgt">Returns the batch processing management codeunit instance.</param>
    procedure GetBatchProcessor(var ResultBatchProcessingMgt: Codeunit "Batch Processing Mgt.")
    begin
        ResultBatchProcessingMgt := BatchProcessingMgt;
    end;

    /// <summary>
    /// Sets the batch processing management codeunit instance to be used for batch posting.
    /// </summary>
    /// <param name="NewBatchProcessingMgt">Specifies the batch processing management codeunit instance to set.</param>
    procedure SetBatchProcessor(NewBatchProcessingMgt: Codeunit "Batch Processing Mgt.")
    begin
        BatchProcessingMgt := NewBatchProcessingMgt;
    end;

    /// <summary>
    /// Executes the batch posting of sales documents using the configured batch processor.
    /// </summary>
    /// <param name="SalesHeader">Specifies the sales header records to be batch posted.</param>
    procedure "Code"(var SalesHeader: Record "Sales Header")
    var
        RecRef: RecordRef;
    begin
        if PostingCodeunitId = 0 then
            PostingCodeunitId := CODEUNIT::"Sales-Post";

        RecRef.GetTable(SalesHeader);

        BatchProcessingMgt.SetProcessingCodeunit(PostingCodeunitId);
        BatchProcessingMgt.BatchProcess(RecRef);

        RecRef.SetTable(SalesHeader);
    end;

    internal procedure GetPostingOrder(var SalesHeader: Record "Sales Header"; UseBatchParameters: Boolean; var PostingOrder: List of [RecordId])
    var
        SalesHeaderToSort: Record "Sales Header";
        TempSalesInvoiceHeader: Record "Sales Invoice Header" temporary;
        SalesReceivablesSetup: Record "Sales & Receivables Setup";
        SortedRecordId: RecordId;
        DateOrderedPositions: List of [Integer];
        DateOrderedRecordIds: Dictionary of [Code[20], RecordId];
        ReplacePostingDate: Boolean;
        EffectivePostingDate: Date;
        PositionIndex: Integer;
        OrderChanged: Boolean;
    begin
        Clear(PostingOrder);
        SalesHeaderToSort.Copy(SalesHeader);
        if not SalesHeaderToSort.FindSet() then
            exit;

        SalesReceivablesSetup.Get();
        repeat
            PostingOrder.Add(SalesHeaderToSort.RecordId());
            if RequiresDateOrderedPosting(SalesHeaderToSort, SalesReceivablesSetup) then begin
                EffectivePostingDate := SalesHeaderToSort."Posting Date";
                if UseBatchParameters then begin
                    Clear(ReplacePostingDate);
                    BatchProcessingMgt.GetBooleanParameter(SalesHeaderToSort.RecordId(), Enum::"Batch Posting Parameter Type"::"Replace Posting Date", ReplacePostingDate);
                    if ReplacePostingDate then begin
                        Clear(EffectivePostingDate);
                        BatchProcessingMgt.GetDateParameter(SalesHeaderToSort.RecordId(), Enum::"Batch Posting Parameter Type"::"Posting Date", EffectivePostingDate);
                        // The deferral confirmation can leave subsequent documents on their original dates.
                        // Preserve the existing order when the effective dates cannot be known before posting.
                        if (EffectivePostingDate <> SalesHeaderToSort."Posting Date") and SalesHeaderToSort.DeferralHeadersExist() then begin
                            Clear(PostingOrder);
                            exit;
                        end;
                    end;
                end;

                // Use the posted invoice header's existing date key as an in-memory sort buffer.
                // The number stored here is the draft invoice number, not an allocated posting number.
                TempSalesInvoiceHeader.Init();
                TempSalesInvoiceHeader."No." := SalesHeaderToSort."No.";
                TempSalesInvoiceHeader."Posting Date" := EffectivePostingDate;
                TempSalesInvoiceHeader.Insert();
                DateOrderedRecordIds.Add(SalesHeaderToSort."No.", SalesHeaderToSort.RecordId());
                DateOrderedPositions.Add(PostingOrder.Count());
            end;
        until SalesHeaderToSort.Next() = 0;

        if DateOrderedPositions.Count() < 2 then begin
            Clear(PostingOrder);
            exit;
        end;

        // Only replace the positions occupied by date-ordered invoices, leaving other documents in place.
        // The primary key ("No.") is appended to the posting date key as the tie-breaker.
        TempSalesInvoiceHeader.SetCurrentKey("Posting Date");
        PositionIndex := 0;
        TempSalesInvoiceHeader.FindSet();
        repeat
            PositionIndex += 1;
            SortedRecordId := DateOrderedRecordIds.Get(TempSalesInvoiceHeader."No.");
            if PostingOrder.Get(DateOrderedPositions.Get(PositionIndex)) <> SortedRecordId then
                OrderChanged := true;
            PostingOrder.Set(DateOrderedPositions.Get(PositionIndex), SortedRecordId);
        until TempSalesInvoiceHeader.Next() = 0;

        if not OrderChanged then
            Clear(PostingOrder);
    end;

    local procedure RequiresDateOrderedPosting(SalesHeader: Record "Sales Header"; SalesReceivablesSetup: Record "Sales & Receivables Setup"): Boolean
    var
        ShipmentNoSeries: Code[20];
    begin
        if SalesHeader."Document Type" <> SalesHeader."Document Type"::Invoice then
            exit(false);

        if UsesDateOrderedPostingNo(SalesHeader, SalesReceivablesSetup."Posted Invoice Nos.") then
            exit(true);

        // Sales-Post sets Ship to true for invoices, independently of the batch Ship parameter.
        if not SalesReceivablesSetup."Shipment on Invoice" or (SalesHeader."Shipping No." <> '') then
            exit(false);

        ShipmentNoSeries := SalesHeader."Shipping No. Series";
        if ShipmentNoSeries = '' then
            ShipmentNoSeries := SalesReceivablesSetup."Posted Shipment Nos.";

        exit(IsDateOrderedSeries(ShipmentNoSeries));
    end;

    local procedure UsesDateOrderedPostingNo(SalesHeader: Record "Sales Header"; DefaultPostingNoSeries: Code[20]): Boolean
    var
        PostingNoSeries: Code[20];
    begin
        if SalesHeader."Posting No." <> '' then
            exit(false);

        PostingNoSeries := SalesHeader."Posting No. Series";
        if (PostingNoSeries = '') and (SalesHeader."No. Series" <> '') then
            PostingNoSeries := DefaultPostingNoSeries;

        if (PostingNoSeries = '') or (PostingNoSeries = SalesHeader."No. Series") then
            exit(false);

        exit(IsDateOrderedSeries(PostingNoSeries));
    end;

    local procedure IsDateOrderedSeries(NoSeriesCode: Code[20]): Boolean
    var
        NoSeries: Record "No. Series";
    begin
        // Missing or invalid series must still be handled by the normal posting validation.
        if NoSeriesCode = '' then
            exit(false);
        if not NoSeries.Get(NoSeriesCode) then
            exit(false);

        exit(NoSeries."Date Order");
    end;

    local procedure GetICBatchFileName() Result: Text
    begin
        Result := StrSubstNo(InterCompanyZipFileNamePatternTok, Format(WorkDate(), 10, '<Year4>-<Month,2>-<Day,2>'));

        OnGetICBatchFileName(Result);
    end;

    local procedure PrepareSalesHeader(var SalesHeader: Record "Sales Header"; var BatchConfirm: Option)
    var
        CalcInvoiceDiscount: Boolean;
        ReplacePostingDate, ReplaceVATDate, ReplaceDocumentDate : Boolean;
        ManualReopen: Boolean;
        PostingDate, VATDate : Date;
    begin
        BatchProcessingMgt.GetBooleanParameter(SalesHeader.RecordId, Enum::"Batch Posting Parameter Type"::"Calculate Invoice Discount", CalcInvoiceDiscount);
        BatchProcessingMgt.GetBooleanParameter(SalesHeader.RecordId, Enum::"Batch Posting Parameter Type"::"Replace Posting Date", ReplacePostingDate);
        BatchProcessingMgt.GetDateParameter(SalesHeader.RecordId, Enum::"Batch Posting Parameter Type"::"Posting Date", PostingDate);
        BatchProcessingMgt.GetBooleanParameter(SalesHeader.RecordId, Enum::"Batch Posting Parameter Type"::"Replace VAT Date", ReplaceVATDate);
        BatchProcessingMgt.GetDateParameter(SalesHeader.RecordId, Enum::"Batch Posting Parameter Type"::"VAT Date", VATDate);
        BatchProcessingMgt.GetBooleanParameter(SalesHeader.RecordId, Enum::"Batch Posting Parameter Type"::"Replace Document Date", ReplaceDocumentDate);

        if CalcInvoiceDiscount then
            CalculateInvoiceDiscount(SalesHeader);

        SalesHeader.BatchConfirmUpdateDeferralDate(BatchConfirm, ReplacePostingDate, PostingDate, ReplaceVATDate, VATDate);
        PerformManualReleaseOrReopenSalesHeader(SalesHeader, ManualReopen, ReplacePostingDate, PostingDate);
        SalesHeader.BatchConfirmUpdatePostingDate(ReplacePostingDate, PostingDate, ReplaceVATDate, VATDate, ReplaceDocumentDate);
        PerformManualReleaseOrReopenSalesHeader(SalesHeader, ManualReopen, ReplacePostingDate, PostingDate);
        OnPrepareSalesHeaderOnAfterBatchConfirmUpdateDeferralDate(SalesHeader, BatchProcessingMgt);

        BatchProcessingMgt.GetBooleanParameter(SalesHeader.RecordId, Enum::"Batch Posting Parameter Type"::Ship, SalesHeader.Ship);
        BatchProcessingMgt.GetBooleanParameter(SalesHeader.RecordId, Enum::"Batch Posting Parameter Type"::Invoice, SalesHeader.Invoice);
        BatchProcessingMgt.GetBooleanParameter(SalesHeader.RecordId, Enum::"Batch Posting Parameter Type"::Receive, SalesHeader.Receive);
        BatchProcessingMgt.GetBooleanParameter(SalesHeader.RecordId, Enum::"Batch Posting Parameter Type"::Print, SalesHeader."Print Posted Documents");

        OnAfterPrepareSalesHeader(SalesHeader, BatchProcessingMgt);
    end;

    /// <summary>
    /// Sets the codeunit ID to be used for posting each sales document in the batch.
    /// </summary>
    /// <param name="NewPostingCodeunitId">Specifies the codeunit ID to use for posting.</param>
    procedure SetPostingCodeunitId(NewPostingCodeunitId: Integer)
    begin
        PostingCodeunitId := NewPostingCodeunitId;
    end;

    local procedure CalculateInvoiceDiscount(var SalesHeader: Record "Sales Header")
    var
        SalesLine: Record "Sales Line";
    begin
        SalesLine.Reset();
        SalesLine.SetRange("Document Type", SalesHeader."Document Type");
        SalesLine.SetRange("Document No.", SalesHeader."No.");
        if SalesLine.FindFirst() then begin
            CODEUNIT.Run(CODEUNIT::"Sales-Calc. Discount", SalesLine);
            Commit();
            SalesHeader.Get(SalesHeader."Document Type", SalesHeader."No.");
        end;
    end;

    local procedure CanPostDocument(var SalesHeader: Record "Sales Header") Result: Boolean
    begin
        if not CheckApprovalWorkflow(SalesHeader) then
            exit(false);

        if not SalesHeader.IsApprovedForPostingBatch() then
            exit(false);

        Result := true;
        OnAfterCanPostDocument(SalesHeader, BatchProcessingMgt, Result);
    end;

    [TryFunction]
    local procedure CheckApprovalWorkflow(var SalesHeader: Record "Sales Header")
    var
        ApprovalsMgmt: Codeunit "Approvals Mgmt.";
    begin
        if ApprovalsMgmt.IsSalesApprovalsWorkflowEnabled(SalesHeader) then
            Error(ApprovalWorkflowErr, SalesHeader."No.", SalesHeader."Document Type");

        if SalesHeader.Status = SalesHeader.Status::"Pending Approval" then
            Error(ApprovalPendingErr, SalesHeader."No.", SalesHeader."Document Type");
    end;

    /// <summary>
    /// Sets a batch posting parameter value in the batch processor.
    /// </summary>
    /// <param name="ParameterId">Specifies the type of batch posting parameter to set.</param>
    /// <param name="ParameterValue">Specifies the value of the batch posting parameter.</param>
    procedure SetParameter(ParameterId: Enum "Batch Posting Parameter Type"; ParameterValue: Variant)
    var
        ResultBatchProcessingMgt: Codeunit "Batch Processing Mgt.";
    begin
        GetBatchProcessor(ResultBatchProcessingMgt);
        ResultBatchProcessingMgt.SetParameter(ParameterId, ParameterValue);
    end;

    local procedure ProcessBatchInBackground(var SalesHeader: Record "Sales Header"; var SkippedRecordExists: Boolean)
    var
        JobQueueEntry: Record "Job Queue Entry";
        SalesPostBatchviaJobQueue: Codeunit "Sales Post Batch via Job Queue";
    begin
        PrepareBatch(SalesHeader, JobQueueEntry, SkippedRecordExists);
        SalesPostBatchviaJobQueue.EnqueueSalesBatch(SalesHeader, JobQueueEntry);
    end;

    local procedure PrepareBatch(var SalesHeader: Record "Sales Header"; var JobQueueEntry: Record "Job Queue Entry"; var SkippedRecordExists: Boolean)
    var
        ErrorMessageManagement: Codeunit "Error Message Management";
        Window: Dialog;
        BatchConfirm: Option;
        DocCounter: array[2] of Integer;
    begin
        if SalesHeader.FindSet() then begin
            if GuiAllowed then begin
                DocCounter[1] := SalesHeader.Count;
                Window.Open(ProcessBarMsg);
            end;

            repeat
                if GuiAllowed then begin
                    DocCounter[2] += 1;
                    Window.Update(1, Round(DocCounter[2] / DocCounter[1] * 10000, 1));
                end;

                if CanProcessSalesHeader(SalesHeader) then begin
                    PrepareSalesHeader(SalesHeader, BatchConfirm);
                    PrepareJobQueueEntry(JobQueueEntry);
                    SalesHeader."Job Queue Entry ID" := JobQueueEntry.ID;
                    SalesHeader."Job Queue Status" := SalesHeader."Job Queue Status"::"Scheduled for Posting";
                    SalesHeader.Modify();
                    Commit();
                end else begin
                    SkippedRecordExists := true;
                    if GetLastErrorText <> '' then begin
                        ErrorMessageManagement.LogError(SalesHeader.RecordId, GetLastErrorText, '');
                        ClearLastError();
                    end;
                end;
            until SalesHeader.Next() = 0;

            if GuiAllowed then
                Window.Close();
        end;
    end;

    local procedure CanProcessSalesHeader(var SalesHeader: Record "Sales Header"): Boolean
    begin
        if not CheckSalesHeaderJobQueueStatus(SalesHeader) then
            exit(false);

        if not CanPostDocument(SalesHeader) then
            exit(false);

        if not ReleaseSalesHeader(SalesHeader) then
            exit(false);

        exit(true);
    end;

    [TryFunction]
    local procedure CheckSalesHeaderJobQueueStatus(var SalesHeader: Record "Sales Header")
    begin
        if not (SalesHeader."Job Queue Status" in [SalesHeader."Job Queue Status"::" ", SalesHeader."Job Queue Status"::Error]) then
            SalesHeader.FieldError("Job Queue Status");
    end;

    local procedure ReleaseSalesHeader(var SalesHeader: Record "Sales Header") Result: Boolean
    var
        IsHandled: Boolean;
    begin
        IsHandled := false;
        OnBeforeReleaseSalesHeader(SalesHeader, Result, IsHandled);
        if IsHandled then
            exit(Result);

        if SalesHeader.Status = SalesHeader.Status::Open then
            if not Codeunit.Run(Codeunit::"Release Sales Document", SalesHeader) then
                exit(false);
        exit(true);
    end;

    local procedure PrepareJobQueueEntry(var JobQueueEntry: Record "Job Queue Entry")
    begin
        if not IsNullGuid(JobQueueEntry.ID) then
            exit;

        Clear(JobQueueEntry);
        JobQueueEntry.ID := CreateGuid();
        JobQueueEntry.Insert(true);
    end;

    local procedure PerformManualReleaseOrReopenSalesHeader(var SalesHeader: Record "Sales Header"; var ManualReopen: Boolean; ReplacePostingDate: Boolean; PostingDate: Date)
    var
        ReleaseSalesDoc: Codeunit "Release Sales Document";
    begin
        if (not ReplacePostingDate) or (SalesHeader."Currency Code" = '') then
            exit;
        if (SalesHeader."Posting Date" = PostingDate) and (not ManualReopen) then
            exit;
        if not SalesHeader.Invoice and not (SalesHeader."Document Type" in [SalesHeader."Document Type"::Invoice, SalesHeader."Document Type"::Order]) then
            exit;

        if ManualReopen then
            ReleaseSalesHeader(SalesHeader)
        else
            if SalesHeader.Status = SalesHeader.Status::Released then begin
                ReleaseSalesDoc.PerformManualReopen(SalesHeader);
                ManualReopen := true;
            end;
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Batch Processing Mgt.", 'OnGetBatchProcessingOrder', '', false, false)]
    local procedure GetBatchProcessingOrder(RecRef: RecordRef; ProcessingCodeunitID: Integer; var ProcessingOrder: List of [RecordId])
    var
        SalesHeader: Record "Sales Header";
    begin
        if (RecRef.Number() <> Database::"Sales Header") or (ProcessingCodeunitID <> Codeunit::"Sales-Post") then
            exit;

        RecRef.SetTable(SalesHeader);
        GetPostingOrder(SalesHeader, true, ProcessingOrder);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Batch Processing Mgt.", 'OnBeforeBatchProcessing', '', false, false)]
    local procedure PrepareSalesHeaderOnBeforeBatchProcessing(var RecRef: RecordRef; var BatchConfirm: Option)
    var
        SalesHeader: Record "Sales Header";
    begin
        RecRef.SetTable(SalesHeader);
        PrepareSalesHeader(SalesHeader, BatchConfirm);
        RecRef.GetTable(SalesHeader);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Batch Processing Mgt.", 'OnVerifyRecord', '', false, false)]
    local procedure CheckSalesHeaderOnVerifyRecord(var RecRef: RecordRef; var Result: Boolean)
    var
        SalesHeader: Record "Sales Header";
    begin
        RecRef.SetTable(SalesHeader);
        Result := CanPostDocument(SalesHeader);
        RecRef.GetTable(SalesHeader);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Batch Processing Mgt.", 'OnCustomProcessing', '', false, false)]
    local procedure HandleOnCustomProcessing(var RecRef: RecordRef; var Handled: Boolean; var KeepParameters: Boolean)
    var
        SalesHeader: Record "Sales Header";
        SalesReceivablesSetup: Record "Sales & Receivables Setup";
        SalesPostViaJobQueue: Codeunit "Sales Post via Job Queue";
    begin
        RecRef.SetTable(SalesHeader);

        SalesReceivablesSetup.Get();
        if SalesReceivablesSetup."Post with Job Queue" then begin
            SalesHeader."Print Posted Documents" :=
              SalesHeader."Print Posted Documents" and SalesReceivablesSetup."Post & Print with Job Queue";
            SalesPostViaJobQueue.EnqueueSalesDocWithUI(SalesHeader, false);
            if not IsNullGuid(SalesHeader."Job Queue Entry ID") then begin
                Commit();
                KeepParameters := true;
            end;
            SalesHeader."Print Posted Documents" := false;
            RecRef.GetTable(SalesHeader);
            Handled := true;
        end;

        OnAfterHandleOnCustomProcessing(RecRef, SalesHeader, BatchProcessingMgt, Handled, KeepParameters);
    end;

    /// <summary>
    /// Raised after determining whether a sales document can be posted in the batch.
    /// </summary>
    /// <param name="SalesHeader">The sales header being checked.</param>
    /// <param name="BatchProcessingMgt">The batch processing management codeunit instance.</param>
    /// <param name="Result">The result indicating whether the document can be posted.</param>
    [IntegrationEvent(false, false)]
    local procedure OnAfterCanPostDocument(var SalesHeader: Record "Sales Header"; var BatchProcessingMgt: Codeunit "Batch Processing Mgt."; var Result: Boolean)
    begin
    end;

    /// <summary>
    /// Raised after custom processing is handled for a sales document in the batch.
    /// </summary>
    /// <param name="RecRef">The record reference to the sales header.</param>
    /// <param name="SalesHeader">The sales header being processed.</param>
    /// <param name="BatchProcessingMgt">The batch processing management codeunit instance.</param>
    /// <param name="Handled">Indicates whether custom processing was handled.</param>
    /// <param name="KeepParameters">Indicates whether to keep batch parameters for subsequent documents.</param>
    [IntegrationEvent(false, false)]
    local procedure OnAfterHandleOnCustomProcessing(var RecRef: RecordRef; var SalesHeader: Record "Sales Header"; var BatchProcessingMgt: Codeunit "Batch Processing Mgt."; var Handled: Boolean; var KeepParameters: Boolean)
    begin
    end;

    /// <summary>
    /// Raised after preparing the sales header for batch posting.
    /// </summary>
    /// <param name="SalesHeader">The sales header that was prepared.</param>
    /// <param name="BatchProcessingMgt">The batch processing management codeunit instance.</param>
    [IntegrationEvent(false, false)]
    local procedure OnAfterPrepareSalesHeader(var SalesHeader: Record "Sales Header"; var BatchProcessingMgt: Codeunit "Batch Processing Mgt.")
    begin
    end;

    /// <summary>
    /// Raised before running the batch posting process.
    /// </summary>
    /// <param name="SalesHeader">The sales header records to be batch posted.</param>
    /// <param name="ReplacePostingDate">Indicates whether to replace the posting date.</param>
    /// <param name="PostingDate">The posting date to use.</param>
    /// <param name="ReplaceDocumentDate">Indicates whether to replace the document date.</param>
    /// <param name="Ship">Indicates whether to post shipment.</param>
    /// <param name="Invoice">Indicates whether to post invoice.</param>
    [IntegrationEvent(true, false)]
    local procedure OnBeforeRunBatch(var SalesHeader: Record "Sales Header"; var ReplacePostingDate: Boolean; var PostingDate: Date; var ReplaceDocumentDate: Boolean; var Ship: Boolean; var Invoice: Boolean)
    begin
    end;

    /// <summary>
    /// Raised after updating the deferral date during sales header preparation.
    /// </summary>
    /// <param name="SalesHeader">The sales header being prepared.</param>
    /// <param name="BatchProcessingMgt">The batch processing management codeunit instance.</param>
    [IntegrationEvent(false, false)]
    local procedure OnPrepareSalesHeaderOnAfterBatchConfirmUpdateDeferralDate(var SalesHeader: Record "Sales Header"; var BatchProcessingMgt: Codeunit "Batch Processing Mgt.")
    begin
    end;

    /// <summary>
    /// Raised after adding batch posting parameters to the batch processor.
    /// </summary>
    /// <param name="BatchProcessingMgt">The batch processing management codeunit instance.</param>
    /// <param name="SalesBatchPostMgt">The sales batch post management codeunit instance.</param>
    /// <param name="PostingCodeunitId">The codeunit ID used for posting.</param>
    [IntegrationEvent(false, false)]
    local procedure OnRunBatchOnAfterAddParameters(var BatchProcessingMgt: Codeunit "Batch Processing Mgt."; var SalesBatchPostMgt: Codeunit "Sales Batch Post Mgt."; PostingCodeunitId: Integer)
    begin
    end;

    /// <summary>
    /// Raised to customize the intercompany batch file name.
    /// </summary>
    /// <param name="Result">The file name to use for the intercompany batch.</param>
    [IntegrationEvent(false, false)]
    local procedure OnGetICBatchFileName(var Result: Text)
    begin
    end;

    /// <summary>
    /// Raised before releasing the sales header during batch preparation.
    /// </summary>
    /// <param name="SalesHeader">The sales header to be released.</param>
    /// <param name="Result">Returns the result of the release operation.</param>
    /// <param name="IsHandled">Set to true to skip the default release logic.</param>
    [IntegrationEvent(false, false)]
    local procedure OnBeforeReleaseSalesHeader(var SalesHeader: Record "Sales Header"; var Result: Boolean; var IsHandled: Boolean)
    begin
    end;

    /// <summary>
    /// Raised before running the batch posting with user interface.
    /// </summary>
    /// <param name="SalesHeader">The sales header records to be batch posted.</param>
    /// <param name="TotalCount">The total number of documents selected for batch posting.</param>
    /// <param name="Question">The confirmation question to display.</param>
    /// <param name="IsHandled">Set to true to skip the default confirmation and posting logic.</param>
    [IntegrationEvent(true, false)]
    local procedure OnBeforeRunWithUI(var SalesHeader: Record "Sales Header"; TotalCount: Integer; Question: Text; var IsHandled: Boolean)
    begin
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Batch Processing Mgt.", 'OnIsPostWithJobQueueEnabled', '', false, false)]
    local procedure OnIsPostWithJobQueueEnabledHandler(var Result: Boolean)
    var
        SalesReceivablesSetup: Record "Sales & Receivables Setup";
    begin
        SalesReceivablesSetup.Get();
        Result := SalesReceivablesSetup."Post with Job Queue";
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Batch Processing Mgt.", 'OnProcessBatchInBackground', '', false, false)]
    local procedure OnProcessBatchInBackgroundHandler(var RecRef: RecordRef; var SkippedRecordExists: Boolean)
    var
        SalesHeader: Record "Sales Header";
    begin
        RecRef.SetTable(SalesHeader);
        ProcessBatchInBackground(SalesHeader, SkippedRecordExists);
        RecRef.GetTable(SalesHeader);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Batch Processing Mgt.", 'OnBatchProcessOnBeforeResetBatchID', '', false, false)]
    local procedure OnBatchProcessOnBeforeResetBatchID(var RecRef: RecordRef; ProcessingCodeunitID: Integer)
    var
        ICOutboxExport: Codeunit "IC Outbox Export";
    begin
        ICOutboxExport.DownloadBatchFiles(GetICBatchFileName());
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Update Analysis View", 'OnBeforeUpdateAll', '', false, false)]
    local procedure OnBeforeUpdateAnalysisView(Which: Option "Ledger Entries","Budget Entries",Both; DirectlyFromPosting: Boolean; var AnalysisView: Record "Analysis View"; var InBatchPosting: Boolean)
    begin
        InBatchPosting := true;
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Update Item Analysis View", 'OnBeforeUpdateAll', '', false, false)]
    local procedure OnBeforeUpdateItemAnalysisView(var IsHandled: Boolean)
    begin
        IsHandled := true;
    end;
}

