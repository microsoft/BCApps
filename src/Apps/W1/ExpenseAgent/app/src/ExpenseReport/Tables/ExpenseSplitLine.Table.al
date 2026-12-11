// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.ExpenseAgent;

using Microsoft.Projects.Project.Job;

table 7457 "Expense Split Line"
{
    Access = Internal;
    Caption = 'Expense Split Line';
    DataClassification = CustomerContent;
    ReplicateData = false;

    fields
    {
        field(1; "Expense Report No."; Code[20])
        {
            Caption = 'Expense Report No.';
            Editable = false;
        }
        field(2; "Expense Report Line No."; Integer)
        {
            Caption = 'Expense Report Line No.';
            Editable = false;
        }
        field(3; "Line No."; Integer)
        {
            Caption = 'Line No.';
        }
        field(4; "Expense Category"; Code[20])
        {
            Caption = 'Expense Category';
            TableRelation = "Expense Category".Code where(Inactive = const(false), "Expense Detail Required" = filter(<> Itemize & <> "Per Diem" & <> Mileage));
        }
        field(5; Percentage; Decimal)
        {
            AutoFormatType = 0;
            BlankZero = true;
            Caption = 'Percentage';
            DecimalPlaces = 0 : 5;
            MinValue = 0;
        }
        field(6; Amount; Decimal)
        {
            AutoFormatExpression = Rec."Expense Currency Code";
            AutoFormatType = 1;
            BlankZero = true;
            Caption = 'Amount';
            MinValue = 0;
        }
        field(7; "Job No."; Code[20])
        {
            Caption = 'Project No.';
            TableRelation = Job."No." where(Status = filter(<> Completed));

            trigger OnValidate()
            begin
                if Rec."Job No." <> xRec."Job No." then
                    Rec."Job Task No." := '';
            end;
        }
        field(8; "Job Task No."; Code[20])
        {
            Caption = 'Project Task No.';
            TableRelation = "Job Task"."Job Task No." where("Job No." = field("Job No."), "Job Task Type" = const(Posting));
        }
        field(9; "Original Amount"; Decimal)
        {
            AutoFormatExpression = Rec."Expense Currency Code";
            AutoFormatType = 1;
            Caption = 'Original Amount';
            Editable = false;
        }
        field(10; "Expense Currency Code"; Code[10])
        {
            Caption = 'Expense Currency Code';
            Editable = false;
        }
        field(11; "New Expense Report No."; Code[20])
        {
            Caption = 'New Expense Report No.';
            Editable = false;
        }
        field(12; "New Expense Report Line No."; Integer)
        {
            Caption = 'New Expense Report Line No.';
            Editable = false;
        }
    }

    keys
    {
        key(PK; "Expense Report No.", "Expense Report Line No.", "Line No.")
        {
            Clustered = true;
        }
        key(NewLine; "New Expense Report No.", "New Expense Report Line No.")
        {
        }
    }

    // The internal clean-up in the Expense Report Line table does not run these triggers.
    trigger OnModify()
    begin
        CheckNotLinkedToNewLine();
    end;

    trigger OnDelete()
    begin
        CheckNotLinkedToNewLine();
    end;

    trigger OnRename()
    begin
        CheckNotLinkedToNewLine();
    end;

    var
        LinkedToNewLineErr: Label 'You cannot change or delete this line because it created expense report %1, line %2.', Comment = '%1 = New Expense Report No., %2 = New Expense Report Line No.';

    local procedure CheckNotLinkedToNewLine()
    begin
        if (xRec."New Expense Report No." <> '') and (xRec."New Expense Report Line No." <> 0) then
            Error(LinkedToNewLineErr, xRec."New Expense Report No.", xRec."New Expense Report Line No.");
    end;
}
