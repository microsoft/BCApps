// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Agent.PayablesAgent;

table 3341 "Payables Agent Company Setup"
{
    Access = Internal;
    Extensible = false;
    Caption = 'Payables Agent Company Setup';
    DataPerCompany = true;
    DataClassification = CustomerContent;
    InherentEntitlements = RIMDX;
    ReplicateData = false;

    fields
    {
        field(1; Id; Integer)
        {
            Caption = 'Id';
            MinValue = 0;
            MaxValue = 0;
            DataClassification = SystemMetadata;
        }
        field(2; "Review Experience"; Enum "PA Review Experience")
        {
            Caption = 'Review experience';
            ToolTip = 'The agent finishes the invoice without stopping for review. If an approval workflow is enabled, it sends the invoice for approval. The agent never posts.';

            trigger OnValidate()
            begin
                CheckExperience();
            end;
        }
        field(3; "Amount Threshold"; Decimal)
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
        key(PK; Id)
        {
            Clustered = true;
        }
    }

    trigger OnInsert()
    begin
        Rec.TestField(Id, 0);
        CheckExperience();
        CheckThreshold();
    end;

    trigger OnModify()
    begin
        if Rec."Review Experience" <> xRec."Review Experience" then
            CheckExperience();
        CheckThreshold();
    end;

    trigger OnRename()
    begin
        Rec.TestField(Id, 0);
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
    end;

    internal procedure GetOrDefault()
    begin
        if not Rec.Get(0) then begin
            Rec.Init();
            Rec.Id := 0;
        end;
    end;
}
