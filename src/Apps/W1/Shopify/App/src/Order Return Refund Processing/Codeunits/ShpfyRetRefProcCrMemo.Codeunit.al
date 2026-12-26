// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Integration.Shopify;

using Microsoft.Sales.Document;

codeunit 30243 "Shpfy RetRefProc Cr.Memo" implements "Shpfy IReturnRefund Process"
{
    procedure IsImportNeededFor(SourceDocumentType: Enum "Shpfy Source Document Type"): Boolean
    begin
        exit(true);
    end;

    procedure CanCreateSalesDocumentFor(SourceDocumentType: Enum "Shpfy Source Document Type"; SourceDocumentId: BigInteger; var ErrorInfo: ErrorInfo): Boolean
    var
        OrderHeader: Record "Shpfy Order Header";
        RefundHeader: Record "Shpfy Refund Header";
        AlreadyProcessedMsg: Label 'The refund %1 is already processed.', Comment = '%1 = Refund Id';
        RefundOnHoldMsg: Label 'The refund %1 is on hold. Clear the On Hold checkbox before creating a sales document.', Comment = '%1 = Refund Id';
        OrderNotFoundErr: Label 'The shopify order id %1 is not found', Comment = '%1 = Order Id';
        OrderNotProcessedErr: Label 'You must process Shopify order %1 first', Comment = '%1 = OrderNumber';
        RefundErr: Label 'Can not create a credit memo for the refund %1. \%2', Comment = '%1 = Refund Id, %2 = detailed error message';
    begin
        RefundHeader.LoadFields("Refund Id", "Order Id", "On Hold");
        RefundHeader.SetAutoCalcFields("Is Processed");
        if SourceDocumentType = "Shpfy Source Document Type"::Refund then
            if RefundHeader.Get(SourceDocumentId) then begin
                if RefundHeader."On Hold" then begin
                    ErrorInfo.ErrorType := ErrorType::Client;
                    ErrorInfo.DetailedMessage := StrSubstNo(RefundOnHoldMsg, RefundHeader."Refund Id");
                    ErrorInfo.Message := StrSubstNo(RefundErr, RefundHeader."Refund Id", ErrorInfo.DetailedMessage);
                    ErrorInfo.RecordId := RefundHeader.RecordId;
                    ErrorInfo.SystemId := RefundHeader.SystemId;
                    ErrorInfo.TableId := Database::"Shpfy Refund Header";
                    ErrorInfo.Verbosity := Verbosity::Warning;
                    exit(false);
                end;
                if not RefundHeader."Is Processed" then
                    if OrderHeader.Get(RefundHeader."Order Id") then
                        if (OrderHeader.IsProcessed() or OrderHeader.Processed) then
                            exit(true)
                        else begin
                            ErrorInfo.ErrorType := ErrorType::Client;
                            ErrorInfo.DetailedMessage := StrSubstNo(OrderNotProcessedErr, RefundHeader."Shopify Order No.");
                            ErrorInfo.Message := StrSubstNo(RefundErr, RefundHeader."Refund Id", ErrorInfo.DetailedMessage);
                            ErrorInfo.RecordId := RefundHeader.RecordId;
                            ErrorInfo.SystemId := RefundHeader.SystemId;
                            ErrorInfo.TableId := Database::"Shpfy Refund Header";
                            ErrorInfo.Verbosity := Verbosity::Error;
                        end
                    else begin
                        ErrorInfo.ErrorType := ErrorType::Client;
                        ErrorInfo.DetailedMessage := StrSubstNo(OrderNotFoundErr, RefundHeader."Order Id");
                        ErrorInfo.Message := StrSubstNo(RefundErr, RefundHeader."Refund Id", ErrorInfo.DetailedMessage);
                        ErrorInfo.RecordId := RefundHeader.RecordId;
                        ErrorInfo.SystemId := RefundHeader.SystemId;
                        ErrorInfo.TableId := Database::"Shpfy Refund Header";
                        ErrorInfo.Verbosity := Verbosity::Error;
                    end
                else begin
                    ErrorInfo.ErrorType := ErrorType::Client;
                    ErrorInfo.DetailedMessage := StrSubstNo(AlreadyProcessedMsg, RefundHeader."Refund Id");
                    ErrorInfo.Message := StrSubstNo(RefundErr, RefundHeader."Refund Id", ErrorInfo.DetailedMessage);
                    ErrorInfo.RecordId := RefundHeader.RecordId;
                    ErrorInfo.SystemId := RefundHeader.SystemId;
                    ErrorInfo.TableId := Database::"Shpfy Refund Header";
                    ErrorInfo.Verbosity := Verbosity::Warning;
                end;
            end;
    end;

    procedure CreateSalesDocument(SourceDocumentType: Enum "Shpfy Source Document Type"; SourceDocumentId: BigInteger) SalesHeader: Record "Sales Header"
    var
        RefundHeader: Record "Shpfy Refund Header";
        RefundLine: Record "Shpfy Refund Line";
        CreateSalesDocRefund: Codeunit "Shpfy Create Sales Doc. Refund";
        RefundsAPI: Codeunit "Shpfy Refunds API";
        IDocumentSource: Interface "Shpfy IDocument Source";
        ErrorInfo: ErrorInfo;
        TextBuilder: TextBuilder;
        LastErrorDescription: Text;
        LastErrorCallStack: Text;
    begin
        IDocumentSource := SourceDocumentType;
        Clear(SalesHeader);
        if not CanCreateSalesDocumentFor(SourceDocumentType, SourceDocumentId, ErrorInfo) then begin
            if ErrorInfo.Verbosity = Verbosity::Error then begin
                TextBuilder.AppendLine(ErrorInfo.Message);
                TextBuilder.AppendLine(ErrorInfo.DetailedMessage);
                IDocumentSource.SetErrorInfo(SourceDocumentId, TextBuilder.ToText());
            end;
            exit;
        end;
        RefundLine.SetRange("Refund Id", SourceDocumentId);
        RefundLine.SetRange("Can Create Credit Memo", false);
        if not RefundLine.IsEmpty() then
            exit;

        if (SourceDocumentType = "Shpfy Source Document Type"::Refund) and RefundsAPI.HasPendingRefundTransactions(SourceDocumentId) then
            exit;

        CreateSalesDocRefund.SetSource(SourceDocumentId);
        Commit();
        if CreateSalesDocRefund.Run() then begin
            SalesHeader := CreateSalesDocRefund.GetSalesHeader();
            if SalesHeader."No." <> '' then begin
                if RefundHeader.Get(SourceDocumentId) then
                    if RefundHeader."Failed Attempts" <> 0 then begin
                        RefundHeader."Failed Attempts" := 0;
                        RefundHeader.Modify();
                    end;
                IDocumentSource.SetErrorInfo(SourceDocumentId, '');
            end;
        end else begin
            LastErrorDescription := GetLastErrorText(false);
            LastErrorCallStack := GetLastErrorCallStack();
            RefundHeader.LockTable();
            if RefundHeader.Get(SourceDocumentId) then begin
                RefundHeader."Failed Attempts" += 1;
                if RefundHeader."Failed Attempts" >= 5 then
                    RefundHeader."On Hold" := true;
                RefundHeader.Modify();
            end;
            IDocumentSource.SetErrorInfo(SourceDocumentId, LastErrorDescription);
            if IDocumentSource is "Shpfy Extended IDocument Source" then
                (IDocumentSource as "Shpfy Extended IDocument Source").SetErrorCallStack(SourceDocumentId, LastErrorCallStack);
        end;
        Commit();
    end;
}