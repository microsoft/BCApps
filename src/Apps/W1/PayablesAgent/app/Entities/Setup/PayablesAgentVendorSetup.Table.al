// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Agent.PayablesAgent;

using Microsoft.Purchases.Vendor;

table 3340 "Payables Agent Vendor Setup"
{
    Access = Internal;
    Extensible = false;
    Caption = 'Payables Agent Vendor Setup';
    DataPerCompany = true;
    DataClassification = CustomerContent;
    InherentEntitlements = RIMDX;
    ReplicateData = false;

    fields
    {
        field(1; "Vendor No."; Code[20])
        {
            Caption = 'Vendor No.';
            NotBlank = true;
            TableRelation = Vendor."No.";
            ToolTip = 'Specifies the buy-from vendor for these settings.';
        }
        field(2; "Vendor Name"; Text[100])
        {
            Caption = 'Vendor name';
            FieldClass = FlowField;
            CalcFormula = lookup(Vendor.Name where("No." = field("Vendor No.")));
            Editable = false;
            ToolTip = 'Specifies the name of the buy-from vendor.';
        }
        field(3; "Review Experience"; Enum "PA Vendor Review Experience")
        {
            Caption = 'Review experience';
            ToolTip = 'Leave Review experience blank to use the company''s review experience and amount threshold.';

            trigger OnValidate()
            begin
                if Rec."Review Experience" <> Rec."Review Experience"::"Continue automatically" then
                    Rec."Amount Threshold" := 0;
                CheckExperience();
            end;
        }
        field(4; "Amount Threshold"; Decimal)
        {
            Caption = 'Amount threshold';
            AutoFormatType = 1;
            AutoFormatExpression = '';
            MinValue = 0;
            ToolTip = 'Specifies the amount in local currency excluding VAT above which review is required when continuing automatically. Zero means no threshold.';

            trigger OnValidate()
            begin
                CheckThreshold();
            end;
        }
    }
    keys
    {
        key(PK; "Vendor No.")
        {
            Clustered = true;
        }
    }

    trigger OnInsert()
    var
        Vendor: Record Vendor;
    begin
        Rec.TestField("Vendor No.");
        Vendor.Get(Rec."Vendor No.");
        CheckExperience();
        CheckThreshold();
    end;

    internal procedure CheckChanges(Previous: Record "Payables Agent Vendor Setup")
    begin
        if Rec."Review Experience" <> Previous."Review Experience" then
            CheckExperience();
        CheckThreshold();
    end;

    local procedure CheckExperience()
    var
        ApprovalSafety: Codeunit "PA Approval Safety";
    begin
        if Rec."Review Experience" = Rec."Review Experience"::"Continue automatically" then
            ApprovalSafety.CheckAutomatic(ApprovalSafety.GetSender(''));
    end;

    local procedure CheckThreshold()
    var
        NegativeThresholdErr: Label 'must not be negative';
    begin
        if Rec."Amount Threshold" < 0 then
            Rec.FieldError("Amount Threshold", NegativeThresholdErr);
        if Rec."Amount Threshold" <> 0 then
            Rec.TestField("Review Experience", Rec."Review Experience"::"Continue automatically");
    end;
}
