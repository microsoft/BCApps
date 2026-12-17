// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
codeunit 134937 "External Tax Engine Mock" implements "External Tax Engine"
{
    Access = Internal;
    EventSubscriberInstance = Manual;

    var
        Assert: Codeunit Assert;
        ExternalEngineInitializations: Integer;
        ExternalDocumentCalls: Integer;
        ExternalJournalCalls: Integer;
        ExternalDocumentFinalizations: Integer;
        ExternalJournalFinalizations: Integer;
        LastExternalDocumentTable: Integer;
        LastExternalDocumentType: Option Quote,"Order",Invoice,"Credit Memo","Blanket Order","Return Order";
        LastExternalDocumentNo: Code[20];
        LastExternalCalculationType: Option Normal,Reverse,Expense;
        ExternalTransactionID: Text[20];

    procedure SetTransactionID(TransactionID: Text[20])
    begin
        ExternalTransactionID := TransactionID;
    end;

    procedure GetInitializationCount(): Integer
    begin
        exit(ExternalEngineInitializations);
    end;

    procedure VerifyDocumentCall(DocTable: Integer; DocType: Option Quote,"Order",Invoice,"Credit Memo","Blanket Order","Return Order"; DocNo: Code[20])
    begin
        VerifyDocument(DocTable, DocNo);
        Assert.AreEqual(DocType, LastExternalDocumentType, 'The document type must reach the provider.');
    end;

    procedure VerifyDocument(DocTable: Integer; DocNo: Code[20])
    begin
        Assert.AreEqual(DocTable, LastExternalDocumentTable, 'The document table must reach the provider.');
        Assert.AreEqual(DocNo, LastExternalDocumentNo, 'The document number must reach the provider.');
    end;

    procedure VerifyCalculationType(CalculationType: Option Normal,Reverse,Expense)
    begin
        Assert.AreEqual(CalculationType, LastExternalCalculationType, 'The calculation type must reach the provider.');
    end;

    procedure VerifyCalls(DocumentCalls: Integer; JournalCalls: Integer; DocumentFinalizations: Integer; JournalFinalizations: Integer)
    begin
        Assert.AreEqual(DocumentCalls, ExternalDocumentCalls, 'Unexpected number of document calculations.');
        Assert.AreEqual(JournalCalls, ExternalJournalCalls, 'Unexpected number of journal calculations.');
        Assert.AreEqual(DocumentFinalizations, ExternalDocumentFinalizations, 'Unexpected number of document finalizations.');
        Assert.AreEqual(JournalFinalizations, ExternalJournalFinalizations, 'Unexpected number of journal finalizations.');
    end;

    procedure CallExternalTaxEngineForDoc(DocTable: Integer; DocType: Option Quote,"Order",Invoice,"Credit Memo","Blanket Order","Return Order"; DocNo: Code[20]) STETransactionID: Text[20]
    begin
        ExternalDocumentCalls += 1;
        LastExternalDocumentTable := DocTable;
        LastExternalDocumentType := DocType;
        LastExternalDocumentNo := DocNo;
        exit(ExternalTransactionID);
    end;

    procedure CallExternalTaxEngineForJnl(var GenJnlLine: Record "Gen. Journal Line"; CalculationType: Option Normal,Reverse,Expense): Decimal
    begin
        ExternalJournalCalls += 1;
        LastExternalCalculationType := CalculationType;
        GenJnlLine.Description := 'EXTERNAL TAX';
        exit(12.34);
    end;

    procedure FinalizeExternalTaxCalcForDoc(DocTable: Integer; DocNo: Code[20])
    begin
        ExternalDocumentFinalizations += 1;
        LastExternalDocumentTable := DocTable;
        LastExternalDocumentNo := DocNo;
    end;

    procedure FinalizeExternalTaxCalcForJnl(var GLEntry: Record "G/L Entry")
    begin
        ExternalJournalFinalizations += 1;
        GLEntry.Description := 'FINALIZED';
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Sales Tax Calculate", 'OnAfterInitializeExternalTaxEngine', '', false, false)]
    local procedure OnAfterInitializeExternalTaxEngine(var ExternalTaxEngineImplementation: Interface "External Tax Engine")
    begin
        ExternalEngineInitializations += 1;
        ExternalTaxEngineImplementation := this;
    end;
}
