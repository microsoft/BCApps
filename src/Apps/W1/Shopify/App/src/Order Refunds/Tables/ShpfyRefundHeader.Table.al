// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Integration.Shopify;

using System.Reflection;

table 30142 "Shpfy Refund Header"
{
    Caption = 'Refund Header';
    DataClassification = SystemMetadata;
    LookupPageId = "Shpfy Refund";
    DrillDownPageId = "Shpfy Refunds";

    fields
    {
        field(1; "Refund Id"; BigInteger)
        {
            Caption = 'Refund Id';
            DataClassification = SystemMetadata;
            Editable = false;
        }
        field(2; "Order Id"; BigInteger)
        {
            Caption = 'Order Id';
            DataClassification = SystemMetadata;
            Editable = false;
        }
        field(3; "Created At"; DateTime)
        {
            Caption = 'Created At (Shopify)';
            DataClassification = SystemMetadata;
            Editable = false;
        }
        field(4; "Updated At"; DateTime)
        {
            Caption = 'Updated At (Shopify)';
            DataClassification = SystemMetadata;
            Editable = false;
        }
        field(5; "Return Id"; BigInteger)
        {
            Caption = 'Return Id';
            DataClassification = SystemMetadata;
            Editable = false;
        }
        field(6; "Total Refunded Amount"; Decimal)
        {
            Caption = 'Total Refunded Amount';
            DataClassification = SystemMetadata;
            Editable = false;
            AutoFormatType = 1;
            AutoFormatExpression = OrderCurrencyCode();
        }
        field(7; "Pres. Tot. Refunded Amount"; Decimal)
        {
            Caption = 'Presentment Total Refunded Amount';
            DataClassification = SystemMetadata;
            Editable = false;
            AutoFormatType = 1;
            AutoFormatExpression = "Presentment Currency Code";
            ToolTip = 'Specifies the total amount in presentment currency across all transactions for the refund.';
        }
        field(8; Note; Blob)
        {
            Caption = 'Note';
            DataClassification = SystemMetadata;
        }
        field(9; "Shop Code"; code[20])
        {
            Caption = 'Shop code';
            DataClassification = SystemMetadata;
            Editable = false;
        }
        field(50; "Has Processing Error"; Boolean)
        {
            Caption = 'Has Processing Error';
            DataClassification = SystemMetadata;
            Editable = false;
        }
        field(51; "Last Error Description"; Blob)
        {
            Caption = 'Last Error Description';
            DataClassification = SystemMetadata;
        }
        field(52; "Last Error Call Stack"; Blob)
        {
            Caption = 'Last Error Call Stack';
            DataClassification = SystemMetadata;
        }
        field(53; "On Hold"; Boolean)
        {
            Caption = 'On Hold';
            DataClassification = SystemMetadata;
            ToolTip = 'Specifies whether to pause processing this refund. Business Central puts it on hold automatically after five failed attempts. Consider reimporting the entire Shopify order before clearing the checkbox.';

            trigger OnValidate()
            begin
                if not "On Hold" then
                    "Failed Attempts" := 0;
            end;
        }
        field(54; "Failed Attempts"; Integer)
        {
            Caption = 'Failed Attempts';
            DataClassification = SystemMetadata;
            Editable = false;
            MinValue = 0;
            ToolTip = 'Specifies how many times Business Central failed to create the sales document since the count was last reset.';
        }
        field(101; "Sell-to Customer No."; Code[20])
        {
            Caption = 'Sell-to Customer No.';
            FieldClass = FlowField;
            CalcFormula = lookup("Shpfy Order Header"."Sell-to Customer No." where("Shopify Order Id" = field("Order Id")));
            Editable = false;
        }
        field(102; "Bill-to Customer No."; Code[20])
        {
            Caption = 'Bill-to Customer No.';
            FieldClass = FlowField;
            CalcFormula = lookup("Shpfy Order Header"."Bill-to Customer No." where("Shopify Order Id" = field("Order Id")));
            Editable = false;
        }
#if not CLEANSCHEMA33
#pragma warning disable AL0432
        field(103; "Sell-to Customer Name"; Text[50])
        {
            Caption = 'Sell-to Customer Name';
            FieldClass = FlowField;
            CalcFormula = lookup("Shpfy Order Header"."Sell-to Customer Name" where("Shopify Order Id" = field("Order Id")));
            Editable = false;
            ObsoleteReason = 'Use field "Sell-to Customer Full Name" instead.';
#if CLEAN30
            ObsoleteState = Removed;
            ObsoleteTag = '33.0';
#else
            ObsoleteState = Pending;
            ObsoleteTag = '30.0';
#endif
        }
        field(104; "Bill-to Customer Name"; Text[50])
        {
            Caption = 'Bill-to Customer Name';
            FieldClass = FlowField;
            CalcFormula = lookup("Shpfy Order Header"."Bill-to Name" where("Shopify Order Id" = field("Order Id")));
            Editable = false;
            ObsoleteReason = 'Use field "Bill-to Customer Full Name" instead.';
#if CLEAN30
            ObsoleteState = Removed;
            ObsoleteTag = '33.0';
#else
            ObsoleteState = Pending;
            ObsoleteTag = '30.0';
#endif
        }
#pragma warning restore AL0432
#endif
        field(105; "Shopify Order No."; Text[50])
        {
            Caption = 'Shopify Order No.';
            FieldClass = FlowField;
            CalcFormula = lookup("Shpfy Order Header"."Shopify Order No." where("Shopify Order Id" = field("Order Id")));
            Editable = false;
        }
        field(106; "Return No."; Text[30])
        {
            Caption = 'Return No.';
            FieldClass = FlowField;
            CalcFormula = lookup("Shpfy Return Header"."Return No." where("Return Id" = field("Return Id")));
            Editable = false;
        }
        field(107; "Is Processed"; Boolean)
        {
            Caption = 'Is Processed';
            FieldClass = FlowField;
            CalcFormula = exist("Shpfy Doc. Link To Doc." where("Shopify Document Type" = const("Shopify Shop Refund"), "Shopify Document Id" = field("Refund Id")));
            Editable = false;
        }
        field(108; "Currency Code"; Code[10])
        {
            Caption = 'Currency Code';
            Editable = false;
        }
        field(109; "Presentment Currency Code"; Code[10])
        {
            Caption = 'Presentment Currency Code';
            Editable = false;
            ToolTip = 'Specifies the presentment currency code for the refund.';
        }
        field(110; "Tax Area Code"; Code[20])
        {
            Caption = 'Tax Area Code';
            FieldClass = FlowField;
            CalcFormula = lookup("Shpfy Order Header"."Tax Area Code" where("Shopify Order Id" = field("Order Id")));
            Editable = false;
        }
        field(111; "Tax Liable"; Boolean)
        {
            Caption = 'Tax Liable';
            FieldClass = FlowField;
            CalcFormula = lookup("Shpfy Order Header"."Tax Liable" where("Shopify Order Id" = field("Order Id")));
            Editable = false;
        }
        field(112; "Tax Exempt"; Boolean)
        {
            Caption = 'Tax Exempt';
            FieldClass = FlowField;
            CalcFormula = lookup("Shpfy Order Header"."Tax Exempt" where("Shopify Order Id" = field("Order Id")));
            Editable = false;
        }
        field(113; "Sell-to Customer Full Name"; Text[100])
        {
            Caption = 'Sell-to Customer Name';
            FieldClass = FlowField;
            CalcFormula = lookup("Shpfy Order Header"."Sell-to Customer Full Name" where("Shopify Order Id" = field("Order Id")));
            Editable = false;
        }
        field(114; "Bill-to Customer Full Name"; Text[100])
        {
            Caption = 'Bill-to Customer Name';
            FieldClass = FlowField;
            CalcFormula = lookup("Shpfy Order Header"."Bill-to Full Name" where("Shopify Order Id" = field("Order Id")));
            Editable = false;
        }
    }
    keys
    {
        key(PK; "Refund Id")
        {
            Clustered = true;
        }
        key(Key1; "Created At")
        {
        }
        key(ReturnId; "Return Id")
        {
        }
        key(OnHold; "On Hold")
        {
        }
    }

    trigger OnDelete()
    var
        RefundLine: Record "Shpfy Refund Line";
        RefundShippingLine: Record "Shpfy Refund Shipping Line";
        DataCapture: Record "Shpfy Data Capture";
    begin
        RefundLine.SetRange("Refund Id", Rec."Refund Id");
        if not RefundLine.IsEmpty() then
            RefundLine.DeleteAll(true);

        RefundShippingLine.SetRange("Refund Id", Rec."Refund Id");
        if not RefundShippingLine.IsEmpty() then
            RefundShippingLine.DeleteAll(true);

        DataCapture.SetCurrentKey("Linked To Table", "Linked To Id");
        DataCapture.SetRange("Linked To Table", Database::"Shpfy Refund Header");
        DataCapture.SetRange("Linked To Id", Rec.SystemId);
        if not DataCapture.IsEmpty then
            DataCapture.DeleteAll(false);
    end;

    internal procedure GetNote(): Text
    var
        TypeHelper: Codeunit "Type Helper";
        InStream: InStream;
    begin
        CalcFields(Note);
        Note.CreateInStream(InStream, TextEncoding::UTF8);
        exit(TypeHelper.ReadAsTextWithSeparator(InStream, TypeHelper.LFSeparator()));
    end;

    internal procedure SetNote(NewNote: Text)
    var
        OutStream: OutStream;
    begin
        Clear(Note);
        Note.CreateOutStream(OutStream, TextEncoding::UTF8);
        OutStream.WriteText(NewNote);
        Modify();
    end;

    internal procedure GetLastErrorDescription(): Text
    var
        TypeHelper: Codeunit "Type Helper";
        InStream: InStream;
    begin
        CalcFields("Last Error Description");
        "Last Error Description".CreateInStream(InStream, TextEncoding::UTF8);
        exit(TypeHelper.ReadAsTextWithSeparator(InStream, TypeHelper.LFSeparator()));
    end;

    internal procedure GetLastErrorCallStack(): Text
    var
        TypeHelper: Codeunit "Type Helper";
        InStream: InStream;
    begin
        CalcFields("Last Error Call Stack");
        "Last Error Call Stack".CreateInStream(InStream, TextEncoding::UTF8);
        exit(TypeHelper.ReadAsTextWithSeparator(InStream, TypeHelper.LFSeparator()));
    end;

    internal procedure SetLastErrorDescription(NewLastErrorDescription: Text)
    var
        OutStream: OutStream;
    begin
        Clear("Last Error Description");
        "Last Error Description".CreateOutStream(OutStream, TextEncoding::UTF8);
        OutStream.WriteText(NewLastErrorDescription);
        "Has Processing Error" := NewLastErrorDescription <> '';
        Modify();
    end;

    internal procedure SetLastErrorCallStack(NewLastErrorCallStack: Text)
    var
        OutStream: OutStream;
    begin
        Clear("Last Error Call Stack");
        "Last Error Call Stack".CreateOutStream(OutStream, TextEncoding::UTF8);
        OutStream.WriteText(NewLastErrorCallStack);
        Modify();
    end;

    internal procedure CheckCanCreateDocument(): Boolean
    var
        DocLinkToBCDoc: Record "Shpfy Doc. Link To Doc.";
    begin
        if "On Hold" then
            exit(false);

        DocLinkToBCDoc.SetRange("Shopify Document Type", "Shpfy Shop Document Type"::"Shopify Shop Refund");
        DocLinkToBCDoc.SetRange("Shopify Document Id", Rec."Refund Id");
        DocLinkToBCDoc.SetCurrentKey("Shopify Document Type", "Shopify Document Id");
        exit(DocLinkToBCDoc.IsEmpty);
    end;

    local procedure OrderCurrencyCode(): Code[10]
    var
        OrderHeader: Record "Shpfy Order Header";
    begin
        if OrderHeader.Get("Order Id") then
            exit(OrderHeader."Currency Code");
    end;
}