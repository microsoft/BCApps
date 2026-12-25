#pragma warning disable AA0247
table 8021 "Usage Data Billing Metadata"
{
    Access = Internal;
    Caption = 'Usage Data Billing Metadata';
    DataClassification = CustomerContent;
    DrillDownPageId = "Usage Data Billing Metadata";
    LookupPageId = "Usage Data Billing Metadata";

    fields
    {
        field(1; "Entry No."; Integer)
        {
            Caption = 'Entry No.';
            AutoIncrement = true;
        }
        field(2; "Usage Data Billing Entry No."; Integer)
        {
            Caption = 'Entry No.';
            TableRelation = "Usage Data Billing";
        }
        field(3; "Subscription No."; Code[20])
        {
            Caption = 'Subscription No.';
            TableRelation = "Subscription Header";
        }
        field(4; "Subscription Line Entry No."; Integer)
        {
            Caption = 'Subscription Line Entry No.';
            TableRelation = "Subscription Line";
        }
        field(5; "Supplier Charge Start Date"; Date)
        {
            Caption = 'Supplier Charge Start Date';
        }
        field(6; "Supplier Charge End Date"; Date)
        {
            Caption = 'Supplier Charge End Date';
        }
        field(7; "Original Invoiced to Date"; Date)
        {
            Caption = 'Original Invoiced to Date';
        }
        field(8; Invoiced; Boolean)
        {
            Caption = 'Invoiced';
        }
        field(9; Rebilling; Boolean)
        {
            Caption = 'Rebilling';
        }
        field(10; "Billing Document Type"; Enum "Usage Based Billing Doc. Type")
        {
            Caption = 'Billing Document Type';
            FieldClass = FlowField;
            CalcFormula = lookup("Usage Data Billing"."Document Type" where("Entry No." = field("Usage Data Billing Entry No.")));
            Editable = false;
        }
        field(11; "Billing Document No."; Code[20])
        {
            Caption = 'Billing Document No.';
            FieldClass = FlowField;
            CalcFormula = lookup("Usage Data Billing"."Document No." where("Entry No." = field("Usage Data Billing Entry No.")));
            Editable = false;
        }
        field(12; "Original Next Billing Date"; Date)
        {
            Caption = 'Original Next Billing Date';
            ToolTip = 'Specifies the Next Billing Date the Subscription Line had before rebilling usage data moved it back.';
        }
    }
    keys
    {
        key(PK; "Entry No.")
        {
            Clustered = true;
        }
    }

    internal procedure InsertFromUsageDataBilling(UsageDataBilling: Record "Usage Data Billing")
    var
        ServiceCommitment: Record "Subscription Line";
        NewOriginalInvoicedToDate: Date;
        NextBillingDate: Date;
    begin
        "Entry No." := 0;
        "Usage Data Billing Entry No." := UsageDataBilling."Entry No.";
        "Subscription No." := UsageDataBilling."Subscription Header No.";
        "Subscription Line Entry No." := UsageDataBilling."Subscription Line Entry No.";
        "Supplier Charge Start Date" := UsageDataBilling."Charge Start Date";
        "Supplier Charge End Date" := UsageDataBilling."Charge End Date";
        Rebilling := UsageDataBilling.Rebilling;

        if ("Subscription No." <> '') and ("Subscription Line Entry No." <> 0) then begin
            ServiceCommitment.Get("Subscription Line Entry No.");
            NewOriginalInvoicedToDate := ServiceCommitment.GetLastSupplierChargeEndDateIfMetadataExist();
            if NewOriginalInvoicedToDate = 0D then
                NewOriginalInvoicedToDate := ServiceCommitment."Subscription Line Start Date" - 1;
            "Original Invoiced to Date" := NewOriginalInvoicedToDate;
            "Original Next Billing Date" := ServiceCommitment.GetNextBillingDateBeforeRebilling();

            NextBillingDate := ServiceCommitment.GetSupplierChargeStartDateIfRebillingMetadataExist(0D);
            if NextBillingDate <> 0D then begin
                ServiceCommitment."Next Billing Date" := NextBillingDate;
                ServiceCommitment.Modify(false);
            end;
        end;
        Insert(true);
    end;

    /// <summary>
    /// Finds the first metadata within the filters whose usage data billing is not rejected.
    /// </summary>
    /// <remarks>
    /// Usage data billing in status Error is rejected and is not billed, so its metadata must not determine any billing date.
    /// Metadata whose usage data billing was deleted is found as well.
    /// </remarks>
    /// <returns>True if such metadata is found; the record is then positioned on it.</returns>
    internal procedure FindFirstOfAcceptedUsageData(): Boolean
    begin
        exit(FindFirstOfAcceptedUsageData(true));
    end;

    /// <summary>
    /// Finds the first metadata within the filters whose usage data billing is not rejected.
    /// </summary>
    /// <param name="IncludeMetadataWithoutUsageData">Specifies whether metadata whose usage data billing was deleted is found, for
    /// example the metadata left by a corrective credit memo that was deleted before it was posted.</param>
    /// <returns>True if such metadata is found; the record is then positioned on it.</returns>
    internal procedure FindFirstOfAcceptedUsageData(IncludeMetadataWithoutUsageData: Boolean): Boolean
    var
        UsageDataBilling: Record "Usage Data Billing";
    begin
        UsageDataBilling.SetLoadFields("Processing Status");
        if Rec.FindSet() then
            repeat
                if UsageDataBilling.Get(Rec."Usage Data Billing Entry No.") then begin
                    if UsageDataBilling."Processing Status" <> UsageDataBilling."Processing Status"::Error then
                        exit(true);
                end else
                    if IncludeMetadataWithoutUsageData then
                        exit(true);
            until Rec.Next() = 0;
        exit(false);
    end;

    internal procedure FilterOnServiceCommitment(ServiceCommitmentEntryNo: Integer)
    begin
        Rec.SetRange("Subscription Line Entry No.", ServiceCommitmentEntryNo);
    end;
}
