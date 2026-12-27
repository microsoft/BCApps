// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.ExpenseAgent;

using Microsoft.CRM.Team;
using Microsoft.Finance.Currency;
using Microsoft.Finance.Dimension;
using Microsoft.Finance.GeneralLedger.Setup;
using Microsoft.Finance.VAT.Setup;
using Microsoft.Foundation.BatchProcessing;
using Microsoft.Foundation.NoSeries;
using Microsoft.Foundation.UOM;
using Microsoft.HumanResources.Employee;
using Microsoft.Projects.Project.Job;
using Microsoft.Sales.Customer;
using Microsoft.Utilities;
using System.Environment.Configuration;
using System.Security.AccessControl;
using System.Utilities;

/// <summary>
/// Stores a single expense, such as a receipt, that an expense user has incurred and that can later be included in an expense report.
/// </summary>
table 6900 Expense
{
    Caption = 'Expense';
    DataClassification = CustomerContent;
    LookupPageId = Expenses;
    DrillDownPageId = Expenses;
    ReplicateData = false;

    fields
    {
        field(1; "No."; Code[20])
        {
            Caption = 'No.';
            ToolTip = 'Specifies the expense document number. Leave blank to assign a number from the Expense Nos. number series.';

            trigger OnValidate()
            begin
                if "No." <> xRec."No." then begin
                    if AllowModificationOnPerDiemCategory(xRec."Expense Detail Required") then
                        DeleteExpensePerDiem();

                    CheckForAssociatedRecords(xRec."No.", Rec.FieldCaption("No."));
                    ExpenseAgentSetup.GetRecordOnce();
                    NoSeries.TestManual(ExpenseAgentSetup."Expense Nos.");
                    "No. Series" := '';
                end;
            end;
        }
        field(2; "Expense User No."; Code[20])
        {
            Caption = 'Expense User No.';
            ToolTip = 'Specifies the expense user who incurred the expense.';
            TableRelation = "Expense User"."No.";
            trigger OnValidate()
            var
                ExpenseUser: Record "Expense User";
                Employee: Record Employee;
            begin
                TestStatusOpen();
                if xRec."Expense User No." <> Rec."Expense User No." then
                    MarkNoReceiptDeclarationOutdated();
                if xRec."Expense User No." <> Rec."Expense User No." then
                    if Rec."Expense User No." = '' then
                        Rec.Validate("Expense Category", '')
                    else begin
                        ExpenseUser.Get(Rec."Expense User No.");
                        if not Employee.Get(ExpenseUser."Employee No.") then
                            Error(ExpenseUserMustBeLinkedToAnEmployeeErr, Rec."Expense User No.");

                        ApplyRule(false, true);
                    end;

                CreateDimFromDefaultDim(Rec.FieldNo("Expense User No."));
            end;
        }
        field(3; "Expense Report No."; Code[20])
        {
            Caption = 'Expense Report No.';
            ToolTip = 'Specifies the expense report that includes this expense. Set when added to a report.';
            TableRelation = "Expense Report Header"."No.";
            Editable = false;
        }
        field(4; "Expense Category"; Code[20])
        {
            Caption = 'Expense Category';
            ToolTip = 'Specifies the category assigned to this expense.';
            TableRelation = "Expense Category" where(Inactive = const(false));
            trigger OnValidate()
            begin
                TestStatusOpen();
                if "Expense Category" <> xRec."Expense Category" then begin
                    MarkNoReceiptDeclarationOutdated();
                    ConfirmAndDeleteAssociatedRecords(Rec.FieldCaption("Expense Category"));

                    ClearRuleId();
                    UpdateFromExpenseCategory();
                    ApplyRule();
                end;
            end;
        }
        field(39; "Expense Ext. Doc. No."; Code[30])
        {
            Caption = 'Expense External Document No.';
            ToolTip = 'Specifies the receipt number or external reference on the document.';
            trigger OnValidate()
            begin
                if xRec."Expense Ext. Doc. No." <> Rec."Expense Ext. Doc. No." then begin
                    TestStatusOpen();
                    ApplyRule(false, true);
                end;
            end;
        }
        field(38; "Expense Subcategory"; Code[20])
        {
            Caption = 'Expense Subcategory';
            TableRelation = "Expense Subcategory".Code where("Expense Category Code" = field("Expense Category"), Inactive = const(false));

            trigger OnValidate()
            begin
                TestStatusOpen();
                ApplyRule();
            end;
        }
        field(40; "Unit of Measure Code"; Code[10])
        {
            Caption = 'Unit of Measure Code';
            ToolTip = 'Specifies the unit of measure for mileage (for example, miles or kilometers). Available for Mileage expenses.';
            TableRelation = "Unit of Measure";
            trigger OnValidate()
            begin
                TestStatusOpen();
                ApplyRule();
            end;
        }
        field(5; "Status"; Enum "Expense Status")
        {
            Caption = 'Status';
            ToolTip = 'Specifies the current status of the expense.';
            Editable = false;
        }
        field(6; "Description"; Text[100])
        {
            Caption = 'Description';
            ToolTip = 'Specifies a short description of the expense.';
            trigger OnValidate()
            begin
                TestStatusOpen();
                if xRec.Description <> Rec.Description then
                    MarkNoReceiptDeclarationOutdated();
            end;
        }
        field(7; "Justification"; Text[100])
        {
            Caption = 'Justification';
            ToolTip = 'Specifies the justification for the expense per policy.';
            trigger OnValidate()
            begin
                TestStatusOpen();
                if xRec.Justification <> Rec.Justification then
                    MarkNoReceiptDeclarationOutdated();
                ApplyRule();
            end;
        }
        field(8; "Expense Date"; Date)
        {
            Caption = 'Expense Date';
            ToolTip = 'Specifies the date the expense occurred.';
            trigger OnValidate()
            begin
                TestStatusOpen();
                if xRec."Expense Date" <> Rec."Expense Date" then
                    MarkNoReceiptDeclarationOutdated();
                CheckCorporateCardSourceFields();

                if "Expense Date" <> xRec."Expense Date" then begin
                    UpdateAmount();
                    ClearRuleId();
                    ApplyRule();
                end;
            end;
        }
        field(9; "Expense Time"; Time)
        {
            Caption = 'Expense Time';
            ToolTip = 'Specifies the time the expense occurred.';
            trigger OnValidate()
            begin
                TestStatusOpen();
                ApplyRule();
            end;
        }
        field(10; "Currency Code"; Code[10])
        {
            Caption = 'Currency Code';
            ToolTip = 'Specifies the currency code of the amount.';
            TableRelation = "Currency";
            trigger OnValidate()
            begin
                TestStatusOpen();
                if xRec."Currency Code" <> Rec."Currency Code" then
                    MarkNoReceiptDeclarationOutdated();
                CheckCorporateCardSourceFields();
                UpdateAmount();
                ApplyRule();
            end;
        }
        field(11; "Amount"; Decimal)
        {
            Caption = 'Amount';
            ToolTip = 'Specifies the total amount in the expense currency.';
            AutoFormatExpression = Rec."Currency Code";
            AutoFormatType = 1;
            trigger OnValidate()
            begin
                TestStatusOpen();
                if xRec.Amount <> Rec.Amount then
                    MarkNoReceiptDeclarationOutdated();
                CheckCorporateCardSourceFields();
                UpdateAmount();
                ApplyRule();
            end;
        }
        field(12; "Amount (LCY)"; Decimal)
        {
            AutoFormatExpression = '';
            AutoFormatType = 1;
            Caption = 'Amount (LCY)';
            ToolTip = 'Specifies the total amount in the local currency.';
            Editable = false;
            trigger OnValidate()
            begin
                UpdateAmount();
            end;
        }
        field(13; "Merchant Name"; Text[100])
        {
            Caption = 'Merchant Name';
            ToolTip = 'Specifies the name of the merchant where the expense occurred.';
            trigger OnValidate()
            begin
                if xRec."Merchant Name" <> Rec."Merchant Name" then begin
                    TestStatusOpen();
                    CheckCorporateCardSourceFields();
                    MarkNoReceiptDeclarationOutdated();
                    ApplyRule(false, true);
                end;
            end;
        }
        field(14; "Receipt Attached"; Boolean)
        {
            Caption = 'Receipt Attached';
            Editable = false;
        }
        field(15; "Receipt Entry"; Integer)
        {
            Caption = 'Receipt Entry';

            trigger OnValidate()
            begin
                TestStatusOpen();
                if (Rec."Receipt Entry" <> 0) then
                    Rec.Validate("Receipt Attached", true)
                else
                    Rec.Validate("Receipt Attached", false)
            end;
        }
        field(16; "Extraction Confidence"; Integer)
        {
            Access = Internal;
            Caption = 'Extraction Confidence';
        }
        field(17; "Shortcut Dimension 1 Code"; Code[20])
        {
            CaptionClass = '1,2,1';
            Caption = 'Shortcut Dimension 1 Code';
            ToolTip = 'Specifies Shortcut Dimension 1 for this expense.';
            TableRelation = "Dimension Value".Code where("Global Dimension No." = const(1),
                                                          Blocked = const(false));
            trigger OnValidate()
            begin
                TestStatusOpen();

                Rec.ValidateShortcutDimCode(1, "Shortcut Dimension 1 Code");
            end;
        }
        field(18; "Shortcut Dimension 2 Code"; Code[20])
        {
            CaptionClass = '1,2,2';
            Caption = 'Shortcut Dimension 2 Code';
            ToolTip = 'Specifies Shortcut Dimension 2 for this expense.';
            TableRelation = "Dimension Value".Code where("Global Dimension No." = const(2),
                                                          Blocked = const(false));
            trigger OnValidate()
            begin
                TestStatusOpen();

                Rec.ValidateShortcutDimCode(2, "Shortcut Dimension 2 Code");
            end;
        }
        field(19; "Payment Method Code"; Code[10])
        {
            Caption = 'Payment Method Code';
            ToolTip = 'Specifies the payment method used for this expense.';
            TableRelation = "Expense Payment Method";
            trigger OnValidate()
            var
                ExpensePaymentMethod: Record "Expense Payment Method";
            begin
                TestStatusOpen();
                CheckCorporateCardSourceFields();
                if xRec."Payment Method Code" <> Rec."Payment Method Code" then begin
                    Rec.Validate("Reimbursement Type", Rec."Reimbursement Type"::" ");
                    if ExpensePaymentMethod.Get(Rec."Payment Method Code") then
                        Rec.Validate("Reimbursement Type", ExpensePaymentMethod."Reimbursement Type");
                end;
            end;
        }
        field(20; "Refundable"; Boolean)
        {
            Caption = 'Refundable';
            ToolTip = 'Specifies whether the expense is reimbursable.';
            trigger OnValidate()
            begin
                TestStatusOpen();
                if not Rec.Refundable then
                    Rec.TestField("Non-Refundable Amount", 0);

                UpdateAmount();
            end;
        }
        field(21; "Billable"; Boolean)
        {
            Caption = 'Billable';
            ToolTip = 'Specifies whether the expense is billable to a customer.';
            trigger OnValidate()
            begin
                TestStatusOpen();
            end;
        }
        field(22; "Billable to Customer"; Code[20])
        {
            Caption = 'Billable to Customer';
            ToolTip = 'Specifies the customer to bill for this expense. Available when Billable is turned on.';
            TableRelation = "Customer";
            trigger OnValidate()
            begin
                TestStatusOpen();
                if (Rec."Billable to Customer" <> '') and (Rec."Job No." <> '') then
                    Error(BillableCustomerAndProjectErr, Rec.FieldCaption("Billable to Customer"), Rec.FieldCaption("Job No."));

                CreateDimFromDefaultDim(Rec.FieldNo("Billable to Customer"));
            end;
        }
        field(23; "Expense Location"; Code[30]) // NB: Expense Location Code has length 20.
        {
            Caption = 'Expense Location';
            ToolTip = 'Specifies the travel location for the expense. Available for Per Diem expenses.';
            TableRelation = "Expense Location";
            trigger OnValidate()
            begin
                TestStatusOpen();
                if "Expense Location" <> xRec."Expense Location" then begin
                    if AllowModificationOnPerDiemCategory(xRec."Expense Detail Required") then
                        DeleteExpensePerDiem();

                    CheckForAssociatedRecords(Rec."No.", Rec.FieldCaption("Expense Location"));
                    if Rec."Expense Location" <> '' then
                        if not (Rec."Expense Detail Required" = Rec."Expense Detail Required"::"Per Diem") then
                            Error(OnlyUseExpenseLocationWithPerDiemErr, Rec."Expense Location", Rec."Expense Category", Rec."No.");
                    if Rec."Starting Date and Time" = 0DT then
                        Rec."Starting Date and Time" := CurrentDateTime;
                    if Rec."Ending Date and Time" = 0DT then
                        Rec."Ending Date and Time" := CurrentDateTime;

                    ClearRuleId();
                end;

                ApplyRule();
            end;
        }
        field(24; "Starting Date and Time"; DateTime)
        {
            Caption = 'Starting Date and Time';
            ToolTip = 'Specifies the start of the travel period for this expense. Editable for Per Diem expenses.';
            trigger OnValidate()
            begin
                TestStatusOpen();
                if Rec."Starting Date and Time" = 0DT then
                    Rec."Ending Date and Time" := 0DT;
                if Rec."Starting Date and Time" > Rec."Ending Date and Time" then
                    Rec."Ending Date and Time" := Rec."Starting Date and Time";

                ApplyRule();
            end;
        }
        field(25; "Ending Date and Time"; DateTime)
        {
            Caption = 'Ending Date and Time';
            ToolTip = 'Specifies the end of the travel period for this expense. Editable for Per Diem expenses.';
            trigger OnValidate()
            begin
                TestStatusOpen();
                if (Rec."Ending Date and Time" <> 0DT) and (Rec."Ending Date and Time" < Rec."Starting Date and Time") then
                    Error(InvalidEndingDateErr);

                ApplyRule();
            end;
        }
        field(26; "Non-Refundable Amount"; Decimal)
        {
            AutoFormatExpression = Rec."Currency Code";
            AutoFormatType = 1;
            Caption = 'Non-Refundable Amount';
            ToolTip = 'Specifies the reduction to the reimbursable amount. Available when Refundable is on and the category does not require itemization.';
            trigger OnValidate()
            begin
                TestStatusOpen();
                if Rec."Non-Refundable Amount" < 0 then
                    Error(NonRefundableAmountCannotBeNegativeErr, Rec.FieldCaption("Non-Refundable Amount"), Rec."No.");
                if Amount < "Non-Refundable Amount" then
                    Error(NonRefundableAmountGreaterThanAmountErr, Rec.FieldCaption("Non-Refundable Amount"));

                UpdateAmount();
                ApplyRule();
            end;
        }
        field(27; "Mileage"; Decimal)
        {
            AutoFormatType = 0;
            Caption = 'Mileage';
            ToolTip = 'Specifies the distance traveled for mileage reimbursement. Available for Mileage expenses.';
            trigger OnValidate()
            begin
                TestStatusOpen();
                ApplyRule();
            end;
        }
#pragma warning disable AS0086
        field(28; "Starting Point"; Text[2048])
        {
            Caption = 'Starting Point';
            ToolTip = 'Specifies the starting location for mileage. Available for Mileage expenses.';
            trigger OnValidate()
            begin
                TestStatusOpen();
            end;
        }
        field(29; "Ending Point"; Text[2048])
        {
            Caption = 'Ending Point';
            ToolTip = 'Specifies the ending location for mileage. Available for Mileage expenses.';
            trigger OnValidate()
            begin
                TestStatusOpen();
            end;
        }
#pragma warning restore AS0086
        field(53; "Round Trip"; Boolean)
        {
            Caption = 'Round Trip';
            ToolTip = 'Specifies whether the mileage expense is a round trip. When enabled, the distance is doubled for reimbursement calculation.';

            trigger OnValidate()
            begin
                TestStatusOpen();
                ApplyRule();
            end;
        }
        field(30; "Reimbursable Amount"; Decimal)
        {
            AutoFormatExpression = Rec."Currency Code";
            AutoFormatType = 1;
            Caption = 'Reimbursable Amount';
            ToolTip = 'Specifies the amount eligible for reimbursement based on policy.';
            Editable = false;
            trigger OnValidate()
            begin
                TestStatusOpen();

                UpdateAmount();
            end;
        }
        field(31; "Reimbursable Amount (LCY)"; Decimal)
        {
            AutoFormatExpression = '';
            AutoFormatType = 1;
            Caption = 'Reimbursable Amount (LCY)';
            ToolTip = 'Specifies the reimbursable amount in the local currency.';
            Editable = false;
            trigger OnValidate()
            begin
                UpdateAmount();
            end;
        }
        field(32; "No. Series"; Code[20])
        {
            Caption = 'No. Series';
        }
        field(33; "Credit Card Feed No."; Integer)
        {
            Access = Internal;
            Caption = 'Credit Card Feed No.';
            ToolTip = 'Specifies the reference to the imported credit card transaction. Set by the system when matched to a card feed.';
            trigger OnValidate()
            var
                CorpCardTrans: Record "EA Corp Card Trans";
            begin
                TestStatusOpen();
                if "Credit Card Feed No." <> 0 then begin
                    CorpCardTrans.Get("Credit Card Feed No.");
                    if "Corporate Card Id" = '' then
                        "Corporate Card Id" := CorpCardTrans."Card Id";
                    CorpCardSelectionMgt.ValidateExpenseCard(Rec, false);
                end;
            end;
        }
        field(107; "Corporate Card Id"; Code[50])
        {
            Access = Internal;
            Caption = 'Corporate Card';
            DataClassification = AccountData;
            TableRelation = "EA Corp Card"."Card Id";
            ToolTip = 'Specifies the corporate card used to pay for this expense, independently of whether a feed transaction has arrived.';

            trigger OnValidate()
            begin
                TestStatusOpen();
                CheckCorporateCardSourceFields();
                CorpCardSelectionMgt.ValidateExpenseCard(Rec, false);
            end;

            trigger OnLookup()
            begin
                CorpCardSelectionMgt.LookupCard(Rec);
            end;
        }
        field(108; "Card Expense Awaiting Report"; Boolean)
        {
            Access = Internal;
            Caption = 'Card Expense Awaiting Report';
            ToolTip = 'Specifies whether the expense was created from a corporate card transaction and is open or released and not yet on a report.';
            FieldClass = FlowField;
            CalcFormula = exist(Expense where("No." = field("No."),
                                              Source = const(CorporateCard),
                                              "Credit Card Feed No." = filter(<> 0),
                                              Status = filter(Open | Released),
                                              "Expense Report No." = const('')));
            Editable = false;
        }
        field(34; "Dimension Set ID"; Integer)
        {
            Caption = 'Dimension Set ID';
            Editable = false;
            TableRelation = "Dimension Set Entry";

            trigger OnLookup()
            var
                DimMgt: Codeunit DimensionManagement;
                OldDimSetID: Integer;
            begin
                OldDimSetID := Rec."Dimension Set ID";
                Rec."Dimension Set ID" :=
                  DimMgt.EditDimensionSet(
                    Rec, Rec."Dimension Set ID", StrSubstNo('%1', Rec."No."),
                    Rec."Shortcut Dimension 1 Code", Rec."Shortcut Dimension 2 Code");
                if OldDimSetID <> Rec."Dimension Set ID" then
                    Modify();
            end;

            trigger OnValidate()
            var
                DimMgt: Codeunit DimensionManagement;
            begin
                DimMgt.UpdateGlobalDimFromDimSetID("Dimension Set ID", "Shortcut Dimension 1 Code", "Shortcut Dimension 2 Code");
            end;
        }
        field(35; "VAT Bus. Posting Group"; Code[20])
        {
            Caption = 'VAT Bus. Posting Group';
            TableRelation = "VAT Business Posting Group";

            trigger OnValidate()
            begin
                TestStatusOpen();
            end;
        }
        field(36; "VAT Prod. Posting Group"; Code[20])
        {
            Caption = 'VAT Prod. Posting Group';
            TableRelation = "VAT Product Posting Group";

            trigger OnValidate()
            begin
                TestStatusOpen();
            end;
        }
        field(37; "Currency Factor"; Decimal)
        {
            AutoFormatType = 0;
            Caption = 'Currency Factor';
        }
        field(41; "Applied Rule Id"; Guid)
        {
            Caption = 'Applied Rule Id';

            trigger OnValidate()
            begin
                TestStatusOpen();
            end;
        }
        field(42; "Created By"; Code[50])
        {
            Caption = 'Created By';
            DataClassification = EndUserIdentifiableInformation;
            TableRelation = User."User Name";
#if not CLEAN29
            ObsoleteState = Pending;
            ObsoleteReason = 'This field is no longer required.';
            ObsoleteTag = '29.0';
#endif

            trigger OnValidate()
            begin
                TestStatusOpen();
            end;
        }
        field(43; "Reimbursement Type"; Enum "Expense Reimbursement Type")
        {
            Caption = 'Reimbursement Type';
            ToolTip = 'Specifies the type of reimbursement for this expense.';
            Editable = false;
            trigger OnValidate()
            begin
                TestStatusOpen();
                UpdateAmount();
            end;
        }
        field(44; "Rule Violations"; Boolean)
        {
            Caption = 'Rule Violations';
            ToolTip = 'Specifies whether any rule violations exist for this expense.';
            FieldClass = FlowField;
            CalcFormula = exist("Expense Rule Violation" where("Expense No." = field("No.")));
            Editable = false;
        }
        field(45; "Expense Detail Required"; Enum "Expense Detail Needed")
        {
            Caption = 'Expense Detail Required';
        }
        field(46; "Job No."; Code[20])
        {
            Caption = 'Project No.';
            ToolTip = 'Specifies the job to assign this expense to.';
            TableRelation = Job."No." where(Status = filter(<> Completed));
            trigger OnValidate()
            begin
                TestStatusOpen();
                if (Rec."Job No." <> '') and (Rec."Billable to Customer" <> '') then
                    Error(BillableCustomerAndProjectErr, Rec.FieldCaption("Billable to Customer"), Rec.FieldCaption("Job No."));
                if xRec."Job No." <> Rec."Job No." then
                    Rec.Validate("Job Task No.", '');

                CreateDimFromDefaultDim(Rec.FieldNo("Job No."));
            end;
        }
        field(47; "Job Task No."; Code[20])
        {
            Caption = 'Project Task No.';
            ToolTip = 'Specifies the job task to assign this expense to.';
            TableRelation = "Job Task"."Job Task No." where("Job No." = field("Job No."));
            trigger OnValidate()
            begin
                TestStatusOpen();
            end;
        }
        field(48; "Refundable Amount"; Decimal)
        {
            AutoFormatExpression = Rec."Currency Code";
            AutoFormatType = 1;
            Caption = 'Refundable Amount';
            ToolTip = 'Specifies the amount eligible for refund based on policy.';
            Editable = false;
            trigger OnValidate()
            begin
                TestStatusOpen();

                UpdateAmount();
            end;
        }
        field(49; "Refundable Amount (LCY)"; Decimal)
        {
            AutoFormatExpression = '';
            AutoFormatType = 1;
            Caption = 'Refundable Amount (LCY)';
            ToolTip = 'Specifies the refundable amount in the local currency.';
            Editable = false;
            trigger OnValidate()
            begin
                UpdateAmount();
            end;
        }
        field(50; "Posted Expense Report No."; Code[20])
        {
            Caption = 'Posted Expense Report No.';
            TableRelation = "Posted Expense Report Header"."No.";
            Editable = false;
        }
        field(51; "Non-Refundable Amount (LCY)"; Decimal)
        {
            AutoFormatExpression = '';
            AutoFormatType = 1;
            Caption = 'Non-Refundable Amount (LCY)';
            Editable = false;
        }
        field(52; "Created Date-Time"; DateTime)
        {
            Caption = 'Created Date Time';
            ToolTip = 'Specifies the date and time the expense was created.';
            DataClassification = SystemMetadata;
        }
        field(54; "Created By Exp. User Id"; Guid)
        {
            Caption = 'Created By Expense User Id';
            DataClassification = EndUserIdentifiableInformation;
            Editable = false;
        }
        field(55; "Modified By Exp. User Id"; Guid)
        {
            Caption = 'Modified By Expense User Id';
            DataClassification = EndUserIdentifiableInformation;
            Editable = false;
        }
        field(60; "Merchant Registration No."; Text[50])
        {
            Caption = 'Merchant Registration No.';
            ToolTip = 'Specifies the vendor or merchant registration number for this expense.';
            trigger OnValidate()
            begin
                if xRec."Merchant Registration No." <> Rec."Merchant Registration No." then begin
                    TestStatusOpen();
                    ApplyRule(false, true);
                end;
            end;
        }
        field(61; "Merchant VAT Registration No."; Text[20])
        {
            Caption = 'Merchant VAT Registration No.';
            ToolTip = 'Specifies the vendor or merchant VAT registration number for this expense.';
            trigger OnValidate()
            begin
                if xRec."Merchant VAT Registration No." <> Rec."Merchant VAT Registration No." then begin
                    TestStatusOpen();
                    ApplyRule(false, true);
                end;
            end;
        }
        field(62; "Expense Vendor No."; Code[20])
        {
            Caption = 'Expense Vendor No.';
            ToolTip = 'Specifies the expense vendor record created for accountant review and matching to a Business Central vendor.';
            TableRelation = "Expense Vendor";
            Editable = false;
        }
        field(63; "Vehicle Type"; Code[20])
        {
            Caption = 'Vehicle Type';
            TableRelation = "Expense Vehicle Type";
            ToolTip = 'Specifies the vehicle type used for this mileage expense. The mileage rate matching this vehicle type is applied, or the generic rate when no vehicle-specific rate exists.';

            trigger OnValidate()
            begin
                TestStatusOpen();
                ApplyRule();
            end;
        }
        field(64; Source; Enum "Expense Source")
        {
            Access = Internal;
            Caption = 'Source';
            DataClassification = SystemMetadata;
            ToolTip = 'Specifies how the expense was originally created.';
            Editable = false;
        }
        field(200; "No Receipt Type"; Enum "Expense No Receipt Type")
        {
            Caption = 'No Receipt Type';
            ToolTip = 'Specifies whether the original receipt was lost and replaced by a no receipt declaration.';
            Editable = false;
        }
        field(201; "No Receipt Reason"; Text[250])
        {
            Caption = 'Reason Receipt Is Unavailable';
            ToolTip = 'Specifies why the original receipt is unavailable.';
            DataClassification = CustomerContent;
            trigger OnValidate()
            begin
                TestStatusOpen();
                if xRec."No Receipt Reason" <> Rec."No Receipt Reason" then
                    MarkNoReceiptDeclarationOutdated();
            end;
        }
        field(202; "No Receipt Declaration ID"; Guid)
        {
            Caption = 'No Receipt Declaration ID';
            DataClassification = SystemMetadata;
            Editable = false;
        }
        field(204; "Compliance Status"; Enum "Expense Compliance Status")
        {
            Caption = 'Compliance Status';
            ToolTip = 'Specifies the compliance status assigned to the expense.';
            Editable = false;
        }
        field(206; "No Receipt Generated At"; DateTime)
        {
            Caption = 'No Receipt Generated At';
            DataClassification = SystemMetadata;
            Editable = false;
        }
        field(207; "No Receipt Generated By"; Code[50])
        {
            Caption = 'No Receipt Generated By';
            DataClassification = EndUserIdentifiableInformation;
        }
        field(208; "Start Time Zone"; Text[180])
        {
            Caption = 'Start Time Zone';
            ToolTip = 'Specifies the time zone where the travel starts, as a Windows time zone ID. The per diem days are the local calendar days in this time zone. If blank, UTC is used.';
            trigger OnValidate()
            var
                ExpenseTripTimeZone: Codeunit "Expense Trip Time Zone";
            begin
                TestStatusOpen();
                ExpenseTripTimeZone.ValidateTimeZone(Rec."Start Time Zone");
                if (Rec."Start Time Zone" <> xRec."Start Time Zone") and (Rec."Starting Date and Time" <> 0DT) then
                    ApplyRule();
            end;

            trigger OnLookup()
            begin
                LookupStartTimeZone();
            end;
        }
        field(209; "End Time Zone"; Text[180])
        {
            Caption = 'End Time Zone';
            ToolTip = 'Specifies the time zone where the travel ends, as a Windows time zone ID. If blank, the start time zone is used.';
            trigger OnValidate()
            var
                ExpenseTripTimeZone: Codeunit "Expense Trip Time Zone";
            begin
                TestStatusOpen();
                ExpenseTripTimeZone.ValidateTimeZone(Rec."End Time Zone");
                if (Rec."End Time Zone" <> xRec."End Time Zone") and (Rec."Ending Date and Time" <> 0DT) then
                    ApplyRule();
            end;

            trigger OnLookup()
            begin
                LookupEndTimeZone();
            end;
        }
    }
    keys
    {
        key(PK; "No.")
        {
            Clustered = true;
        }
        key(CreditCardFeedNo; "Credit Card Feed No.")
        {
        }
        key(CorporateCard; "Corporate Card Id")
        {
        }
        key(ExpenseUserStatus; "Expense User No.", Status)
        {
        }
    }
    fieldgroups
    {
        fieldgroup(DropDown; "No.", "Expense User No.", Amount, Description, "Amount (LCY)") { }
        fieldgroup(Brick; "No.", "Expense User No.", Amount, Description, "Amount (LCY)") { }
    }

    trigger OnInsert()
    var
        NoSeriesManagement: Codeunit "No. Series";
        EAKPITrack: Codeunit "EA KPI Track";
    begin
        if Rec."No." = '' then begin
            ExpenseAgentSetup.GetRecordOnce();
            ExpenseAgentSetup.TestField("Expense Nos.");
            Rec."No." := NoSeriesManagement.GetNextNo(ExpenseAgentSetup."Expense Nos.", WorkDate(), true);
            "No. Series" := ExpenseAgentSetup."Expense Nos.";
        end;
        if Rec."Created Date-Time" = 0DT then
            Rec."Created Date-Time" := CurrentDateTime;

        SetExpenseUserOnCreate();
        CorpCardSelectionMgt.ValidateExpenseCard(Rec, false);

        if CalledFromExpenseAgent then
            EAKPITrack.UpdateExpenseEntry(Rec);
    end;

    trigger OnModify()
    var
        StoredExpense: Record Expense;
    begin
        StoredExpense := xRec;
        CheckCorporateCardSourceFields(StoredExpense);
        if ("Corporate Card Id" <> StoredExpense."Corporate Card Id") or
           ("Expense User No." <> StoredExpense."Expense User No.") or
           ("Expense Date" <> StoredExpense."Expense Date") or
           ("Reimbursement Type" <> StoredExpense."Reimbursement Type") or
           ("Credit Card Feed No." <> StoredExpense."Credit Card Feed No.")
        then
            CorpCardSelectionMgt.ValidateExpenseCard(Rec, false);
        UpdateExpenseUserOnModify();
    end;

    trigger OnDelete()
    var
        ExpenseRuleViolation: Record "Expense Rule Violation";
        ExpenseVATSpecification: Record "Expense VAT Specification";
        StoredExpense: Record Expense;
    begin
        if Rec."Expense Report No." <> '' then
            Error(CannotDeleteWithExpenseReportErr, Rec."No.", Rec."Expense Report No.");

        if not Rec.IsTemporary() then begin
            StoredExpense.ReadIsolation := IsolationLevel::UpdLock;
            StoredExpense.Get(Rec."No.");
            if StoredExpense."Expense Report No." <> '' then
                Error(CannotDeleteWithExpenseReportErr, StoredExpense."No.", StoredExpense."Expense Report No.");
            if StoredExpense."Credit Card Feed No." <> 0 then
                Error(CannotDeleteFeedLinkedExpenseErr, StoredExpense."No.", StoredExpense."Credit Card Feed No.");
        end;

        DeleteExpenseParticipant();
        DeleteExpenseItemization();
        DeleteExpensePerDiem();

        ExpenseRuleViolation.SetRange("Expense No.", Rec."No.");
        if not ExpenseRuleViolation.IsEmpty() then
            ExpenseRuleViolation.DeleteAll(true);

        ExpenseVATSpecification.SetRange("Expense No.", Rec."No.");
        if not ExpenseVATSpecification.IsEmpty() then
            ExpenseVATSpecification.DeleteAll();
    end;

    var
        GeneralLedgerSetup: Record "General Ledger Setup";
        ExpenseAgentSetup: Record "Expense Agent Setup";
        NoSeries: Codeunit "No. Series";
        DimMgt: Codeunit DimensionManagement;
        ExpenseAgentAPIValidation: Codeunit "Expense Agent API Validation";
        CorpCardSelectionMgt: Codeunit "EA Corp Card Selection Mgt";
        HideValidationDialog: Boolean;
        SkipRuleApplication: Boolean;
        CalledFromExpenseAgent: Boolean;
        EmptyGuid: Guid;
        CannotDeleteWithExpenseReportErr: Label 'You cannot delete expense %1 because it is associated with expense report %2.', Comment = '%1 = Expense No., %2 = Expense Report No.';
        CannotDeleteFeedLinkedExpenseErr: Label 'You cannot delete expense %1 because it is linked to corporate card transaction %2.', Comment = '%1 = expense number, %2 = corporate card transaction entry number';
        CannotModifyWithParticipantsErr: Label 'You cannot modify %1 field of expense %2 because it has associated participants.', Comment = '%1 = Field Name, %2 = Expense No.';
        CannotModifyWithItemizationErr: Label 'You cannot modify %1 field of expense %2 because it has associated itemizations.', Comment = '%1 = Field Name, %2 = Expense No.';
        DeleteAssociatedRecordsQst: Label 'If you change %1, the existing %2 details will be deleted.\\Do you want to continue?', Comment = '%1 = Field Name, %2 = Expense Detail Required';
        SubcategoryBlankedMsg: Label 'The expense category of expense %1 was changed, so the subcategories on its itemizations were cleared. Review the itemizations and select a subcategory that matches the new category.', Comment = '%1 = Expense No.';
        OnlyUseExpenseLocationWithPerDiemErr: Label 'The selected Expense Location %1 and Expense Category %2 can only be used with per diem expenses on Expense No. %3.', Comment = '%1 = Expense Location, %2 = Expense Category, %3 = Expense No.';
        InvalidEndingDateErr: Label 'Ending Date and Time cannot be earlier than Starting Date and Time.';
        NonRefundableAmountGreaterThanAmountErr: Label '%1 cannot be greater than Amount.', Comment = '%1 = Field Caption';
        NonRefundableAmountCannotBeNegativeErr: Label '%1 cannot be in negative on Expense No. %2.', Comment = '%1 = Field Caption, %2 = Expense No.';
        ExpenseUserMustBeLinkedToAnEmployeeErr: Label 'Expense User %1 must be linked to an Employee No.', Comment = '%1 = Expense User No.';
        BillableCustomerAndProjectErr: Label 'You cannot use both %1 and %2 at the same time.', Comment = '%1 = Billable to Customer field caption, %2 = Project No. field caption';
        ModifyOrDeleteErr: Label 'Modifications and delete are not allowed for records created by the Expense Agent API.';
        CorporateCardSourceFieldCannotChangeErr: Label '%1 cannot be changed on an expense linked to a corporate card transaction.', Comment = '%1 = field caption';

    /// <summary>
    /// Lets the user select a number series for the expense and assigns the next number from the selected series.
    /// </summary>
    /// <returns>True if a number series was selected and a new number was assigned; otherwise, false.</returns>
    procedure AssistEdit() Result: Boolean
    begin
        ExpenseAgentSetup.GetRecordOnce();
        ExpenseAgentSetup.TestField("Expense Nos.");
        if NoSeries.LookupRelatedNoSeries(ExpenseAgentSetup."Expense Nos.", xRec."No. Series", "No. Series") then begin
            "No." := NoSeries.GetNextNo("No. Series");
            exit(true);
        end;
    end;

    local procedure SetExpenseUserOnCreate()
    var
        ExpenseUser: Record "Expense User";
    begin
        // Only update the Created By and Modified By Expense User Id when the change is made through Expense Agent, otherwise leave them unchanged as the change is made by other Business Central user.
        if not ExpenseAgentAPIValidation.IsCurrentUserExpenseAgent() then
            exit;
        if Rec."Expense User No." = '' then
            exit;
        if not ExpenseUser.Get(Rec."Expense User No.") then
            exit;

        Rec."Created By Exp. User Id" := ExpenseUser.SystemId;
        Rec."Modified By Exp. User Id" := ExpenseUser.SystemId;
    end;

    local procedure UpdateExpenseUserOnModify()
    var
        ExpenseUser: Record "Expense User";
    begin
        // Only update Modified By Expense User Id when the change is made through Expense Agent, otherwise change it to Blank as the change is made by other Business Central user.
        if not ExpenseAgentAPIValidation.IsCurrentUserExpenseAgent() then begin
            Rec."Modified By Exp. User Id" := EmptyGuid;
            exit;
        end;
        if Rec."Expense User No." = '' then
            exit;
        if not ExpenseUser.Get(Rec."Expense User No.") then
            exit;

        Rec."Modified By Exp. User Id" := ExpenseUser.SystemId;
    end;

    /// <summary>
    /// Validates a shortcut dimension value and updates the dimension set of the expense.
    /// </summary>
    /// <param name="FieldNumber">The number of the shortcut dimension field (1-8).</param>
    /// <param name="ShortcutDimCode">The shortcut dimension value code to validate.</param>
    procedure ValidateShortcutDimCode(FieldNumber: Integer; var ShortcutDimCode: Code[20])
    var
        DimensionManagement: Codeunit DimensionManagement;
    begin
        DimensionManagement.ValidateShortcutDimValues(FieldNumber, ShortcutDimCode, "Dimension Set ID");
        if "No." <> '' then
            Modify();
    end;

    /// <summary>
    /// Releases the current expense as the current user, unless it is already released.
    /// </summary>
    /// <remarks>
    /// The transaction is committed after a successful release, so earlier changes made by the caller cannot be rolled back by a later error.
    /// </remarks>
    procedure PerformManualRelease()
    var
        ReleaseExpenseDoc: Codeunit "Release Expense Document";
    begin
        if Rec.Status = Rec.Status::Released then
            exit;

        ReleaseExpenseDoc.PerformManualRelease(Rec);
        Commit();
    end;

    /// <summary>
    /// Opens the dimension set of the expense for editing and saves any changes.
    /// </summary>
    procedure ShowDocDim()
    var
        OldDimSetID: Integer;
    begin
        OldDimSetID := "Dimension Set ID";
        "Dimension Set ID" :=
          DimMgt.EditDimensionSet(
            Rec, "Dimension Set ID", StrSubstNo('%1', "No."),
            "Shortcut Dimension 1 Code", "Shortcut Dimension 2 Code");
        if OldDimSetID <> "Dimension Set ID" then
            Modify();
    end;

    /// <summary>
    /// Releases the selected expenses as the current user in a batch. Expenses that are already released are skipped.
    /// </summary>
    /// <param name="Expense">The set of expenses to release.</param>
    /// <remarks>
    /// Each record is processed by Batch Processing Mgt. and committed individually, so the caller's open transaction is committed as well.
    /// </remarks>
    procedure PerformManualRelease(var Expense: Record Expense)
    var
        BatchProcessingMgt: Codeunit "Batch Processing Mgt.";
        NoOfSelected: Integer;
        NoOfSkipped: Integer;
        PrevFilterGroup: Integer;
    begin
        NoOfSelected := Expense.Count;
        PrevFilterGroup := Expense.FilterGroup();
        Expense.FilterGroup(10);
        Expense.SetFilter(Status, '<>%1', Expense.Status::Released);
        NoOfSkipped := NoOfSelected - Expense.Count;
        BatchProcessingMgt.BatchProcess(Expense, Codeunit::"Expense Manual Release", Enum::"Error Handling Options"::"Show Error", NoOfSelected, NoOfSkipped);
        Expense.SetRange(Status);
        Expense.FilterGroup(PrevFilterGroup);
    end;

    /// <summary>
    /// Reopens the selected expenses as the current user in a batch. Expenses that are already open are skipped.
    /// </summary>
    /// <param name="Expense">The set of expenses to reopen.</param>
    /// <remarks>
    /// Each record is processed by Batch Processing Mgt. and committed individually, so the caller's open transaction is committed as well.
    /// </remarks>
    procedure PerformManualReopen(var Expense: Record Expense)
    var
        BatchProcessingMgt: Codeunit "Batch Processing Mgt.";
        NoOfSelected: Integer;
        NoOfSkipped: Integer;
    begin
        NoOfSelected := Expense.Count;
        Expense.SetFilter(Status, '<>%1', Expense.Status::Open);
        NoOfSkipped := NoOfSelected - Expense.Count;
        BatchProcessingMgt.BatchProcess(Expense, Codeunit::"Expense Manual Reopen", Enum::"Error Handling Options"::"Show Error", NoOfSelected, NoOfSkipped);
    end;

#if not CLEAN29
    [Obsolete('This function is no longer used.', '29.0')]
    internal procedure FilterByUserId(FilterUserId: Code[50])
    begin
    end;
#endif

    internal procedure FilterByCurrentUser()
    var
        ExpenseUser: Record "Expense User";
    begin
        Rec.SetRange("Expense User No.", ExpenseUser.GetExpenseUserNoByCurrentUser());
    end;

    /// <summary>
    /// Specifies whether confirmation dialogs are suppressed when fields on the expense are validated.
    /// </summary>
    /// <param name="NewHideValidationDialog">True to suppress confirmation dialogs; otherwise, false.</param>
    procedure SetHideValidationDialog(NewHideValidationDialog: Boolean)
    begin
        HideValidationDialog := NewHideValidationDialog;
    end;

    /// <summary>
    /// Gets whether confirmation dialogs are suppressed when fields on the expense are validated.
    /// </summary>
    /// <returns>True if confirmation dialogs are suppressed; otherwise, false.</returns>
    procedure GetHideValidationDialog(): Boolean
    begin
        exit(HideValidationDialog);
    end;

    internal procedure GetStatusStyleText() StatusStyleText: Text
    begin
        if Status = Status::Open then
            StatusStyleText := 'Favorable'
        else
            StatusStyleText := 'Strong';
    end;

    /// <summary>
    /// Checks that the status of the expense is Open and raises an error if it is not.
    /// </summary>
    procedure TestStatusOpen()
    begin
        Rec.TestField(Status, Status::Open);
    end;

    local procedure CheckCorporateCardSourceFields()
    var
        StoredExpense: Record Expense;
    begin
        CheckCorporateCardSourceFields(StoredExpense);
    end;

    local procedure CheckCorporateCardSourceFields(var StoredExpense: Record Expense)
    begin
        if Rec.IsTemporary() or IsNullGuid(Rec.SystemId) then
            exit;
        if not StoredExpense.GetBySystemId(Rec.SystemId) then
            exit;
        if not StoredExpense.HasCardTransactionValues() then
            exit;

        if Rec.Amount <> StoredExpense.Amount then
            Error(CorporateCardSourceFieldCannotChangeErr, Rec.FieldCaption(Amount));
        if Rec."Expense Date" <> StoredExpense."Expense Date" then
            Error(CorporateCardSourceFieldCannotChangeErr, Rec.FieldCaption("Expense Date"));
        if Rec."Currency Code" <> StoredExpense."Currency Code" then
            Error(CorporateCardSourceFieldCannotChangeErr, Rec.FieldCaption("Currency Code"));
        // A merchant the card feed left blank can be filled in by the user; a merchant from the feed is kept.
        if (StoredExpense."Merchant Name" <> '') and (Rec."Merchant Name" <> StoredExpense."Merchant Name") then
            Error(CorporateCardSourceFieldCannotChangeErr, Rec.FieldCaption("Merchant Name"));
        if Rec."Payment Method Code" <> StoredExpense."Payment Method Code" then
            Error(CorporateCardSourceFieldCannotChangeErr, Rec.FieldCaption("Payment Method Code"));
        if Rec."Corporate Card Id" <> StoredExpense."Corporate Card Id" then
            Error(CorporateCardSourceFieldCannotChangeErr, Rec.FieldCaption("Corporate Card Id"));
    end;

    internal procedure HasCardTransactionValues(): Boolean
    begin
        exit((Rec."Credit Card Feed No." <> 0) or (Rec.Source = Rec.Source::CorporateCard));
    end;

    internal procedure GetRuleStyleText() StatusStyleText: Text
    begin
        if IsNullGuid("Applied Rule Id") then
            StatusStyleText := 'Attention'
        else
            StatusStyleText := 'Strong';
    end;

    local procedure AllowModificationOnPerDiemCategory(ExpenseDetail: Enum "Expense Detail Needed"): Boolean
    begin
        exit(ExpenseDetail = ExpenseDetail::"Per Diem");
    end;

    local procedure DeleteExpensePerDiem()
    var
        ExpensePerDiem: Record "Expense Per Diem";
    begin
        ExpensePerDiem.SetRange("Expense No.", Rec."No.");
        if not ExpensePerDiem.IsEmpty() then
            ExpensePerDiem.DeleteAll();
    end;

    local procedure DeleteExpenseItemization()
    var
        ExpenseItemization: Record "Expense Itemization";
    begin
        ExpenseItemization.SetRange("Expense No.", Rec."No.");
        if not ExpenseItemization.IsEmpty() then
            ExpenseItemization.DeleteAll();
    end;

    local procedure DeleteExpenseParticipant()
    var
        ExpenseParticipant: Record "Expense Participant";
    begin
        ExpenseParticipant.SetRange("Expense No.", Rec."No.");
        if not ExpenseParticipant.IsEmpty() then
            ExpenseParticipant.DeleteAll();
    end;

    local procedure ClearRuleId()
    begin
        Rec."Applied Rule Id" := EmptyGuid;
    end;

    local procedure CheckForAssociatedRecords(ExpenseNo: Code[20]; FieldName: Text)
    var
        ExpenseParticipant: Record "Expense Participant";
        ExpenseItemization: Record "Expense Itemization";
    begin
        ExpenseParticipant.SetRange("Expense No.", ExpenseNo);
        if not ExpenseParticipant.IsEmpty() then
            Error(CannotModifyWithParticipantsErr, FieldName, ExpenseNo);

        ExpenseItemization.SetRange("Expense No.", ExpenseNo);
        if not ExpenseItemization.IsEmpty() then
            Error(CannotModifyWithItemizationErr, FieldName, ExpenseNo);
    end;

    local procedure ConfirmAndDeleteAssociatedRecords(FieldCaption: Text)
    var
        ExpenseCategory: Record "Expense Category";
        ConfirmManagement: Codeunit "Confirm Management";
        KeepItemization: Boolean;
    begin
        if Rec."Expense Category" <> '' then
            if ExpenseCategory.Get(Rec."Expense Category") then
                KeepItemization := ExpenseCategory.IsItemizationRequired();

        if HasAssociatedRecords(KeepItemization) and not HideValidationDialog then
            if not ConfirmManagement.GetResponseOrDefault(StrSubstNo(DeleteAssociatedRecordsQst, FieldCaption, Rec."Expense Detail Required"), true) then
                Error('');

        DeleteAssociatedRecords(KeepItemization);
    end;

    local procedure HasAssociatedRecords(KeepItemization: Boolean): Boolean
    var
        ExpenseParticipant: Record "Expense Participant";
        ExpenseItemization: Record "Expense Itemization";
        ExpensePerDiem: Record "Expense Per Diem";
    begin
        if not KeepItemization then begin
            ExpenseItemization.SetRange("Expense No.", Rec."No.");
            if not ExpenseItemization.IsEmpty() then
                exit(true);
        end;

        case Rec."Expense Detail Required" of
            Rec."Expense Detail Required"::Itemize:
                exit(false);
            Rec."Expense Detail Required"::Participants:
                begin
                    ExpenseParticipant.SetRange("Expense No.", Rec."No.");
                    exit(not ExpenseParticipant.IsEmpty());
                end;
            Rec."Expense Detail Required"::"Per Diem":
                begin
                    ExpensePerDiem.SetRange("Expense No.", Rec."No.");
                    exit(not ExpensePerDiem.IsEmpty());
                end;
        end;
    end;

    local procedure DeleteAssociatedRecords(KeepItemization: Boolean)
    begin
        DeleteExpenseParticipant();
        DeleteExpensePerDiem();

        if KeepItemization then
            ClearItemizationSubcategory()
        else
            DeleteExpenseItemization();
    end;

    local procedure ClearItemizationSubcategory()
    var
        ExpenseItemization: Record "Expense Itemization";
    begin
        ExpenseItemization.SetRange("Expense No.", Rec."No.");
        ExpenseItemization.SetFilter("Expense Subcategory Code", '<>%1', '');
        if not ExpenseItemization.IsEmpty() and not HideValidationDialog then
            SendSubcategoryBlankedNotification();

        ExpenseItemization.SetRange("Expense Subcategory Code");
        ExpenseItemization.ModifyAll("Expense Category Code", Rec."Expense Category", false);
        ExpenseItemization.ModifyAll("Expense Subcategory Code", '', false);
    end;

    local procedure SendSubcategoryBlankedNotification()
    var
        NotificationLifecycleMgt: Codeunit "Notification Lifecycle Mgt.";
        NotificationToSend: Notification;
    begin
        NotificationToSend.Id := GetSubcategoryBlankedNotificationId();
        NotificationToSend.Recall();
        NotificationToSend.Message(StrSubstNo(SubcategoryBlankedMsg, Rec."No."));
        NotificationLifecycleMgt.SendNotification(NotificationToSend, Rec.RecordId);
    end;

    local procedure GetSubcategoryBlankedNotificationId(): Guid
    begin
        exit('c3f1d6a2-7b84-4e0f-9a35-5d2e8b1f4c71');
    end;

    internal procedure ApplyRule(ApplyAndValidateRuleOnExpense: Boolean; ValidateRuleOnly: Boolean)
    var
        ExpenseRuleValidation: Codeunit "Expense Rule Validation";
    begin
        if ApplyAndValidateRuleOnExpense then begin
            ApplyRule();
            exit;
        end;
        if ValidateRuleOnly then begin
            TestStatusOpen();
            UpdateNoReceiptType();
            ExpenseRuleValidation.ValidateExpenseAgainstRule(Rec);
        end;
    end;

    internal procedure ApplyRule()
    var
        ExpenseAutoPopulation: Codeunit "Expense Auto Population";
        ExpenseRuleValidation: Codeunit "Expense Rule Validation";
    begin
        if Rec."No." = '' then
            exit;

        TestStatusOpen();
        if SkipRuleApplication then
            exit;

        Rec.SetSkipRuleApplication(true);
        ExpenseAutoPopulation.FindRuleAndUpdateExpense(Rec);
        UpdateNoReceiptType();
        ExpenseRuleValidation.ValidateExpenseAgainstRule(Rec);
        Rec.SetSkipRuleApplication(false);
    end;

    /// <summary>
    /// Lets the user select the start time zone. Returns true if a time zone was selected.
    /// </summary>
    internal procedure LookupStartTimeZone(): Boolean
    var
        ExpenseTripTimeZone: Codeunit "Expense Trip Time Zone";
        TimeZoneId: Text[180];
    begin
        TestStatusOpen();
        TimeZoneId := Rec."Start Time Zone";
        if not ExpenseTripTimeZone.LookupTimeZone(TimeZoneId) then
            exit(false);
        Rec.Validate("Start Time Zone", TimeZoneId);
        exit(true);
    end;

    /// <summary>
    /// Lets the user select the end time zone. Returns true if a time zone was selected.
    /// </summary>
    internal procedure LookupEndTimeZone(): Boolean
    var
        ExpenseTripTimeZone: Codeunit "Expense Trip Time Zone";
        TimeZoneId: Text[180];
    begin
        TestStatusOpen();
        TimeZoneId := Rec."End Time Zone";
        if not ExpenseTripTimeZone.LookupTimeZone(TimeZoneId) then
            exit(false);
        Rec.Validate("End Time Zone", TimeZoneId);
        exit(true);
    end;

    /// <summary>
    /// Fills in the user's time zone for a trip start or end that a user has just entered and that has no time zone.
    /// </summary>
    internal procedure SetDefaultTimeZones(PreviousStartingDateTime: DateTime; PreviousEndingDateTime: DateTime)
    var
        ExpenseTripTimeZone: Codeunit "Expense Trip Time Zone";
        DefaultTimeZone: Text[180];
    begin
        DefaultTimeZone := ExpenseTripTimeZone.GetDefaultTimeZone(PreviousStartingDateTime, Rec."Starting Date and Time", Rec."Start Time Zone");
        if DefaultTimeZone <> '' then
            Rec.Validate("Start Time Zone", DefaultTimeZone);
        DefaultTimeZone := ExpenseTripTimeZone.GetDefaultTimeZone(PreviousEndingDateTime, Rec."Ending Date and Time", Rec."End Time Zone");
        if DefaultTimeZone <> '' then
            Rec.Validate("End Time Zone", DefaultTimeZone);
    end;

    local procedure MarkNoReceiptDeclarationOutdated()
    var
        NoReceiptDeclarationMgt: Codeunit "No Receipt Declaration Mgt.";
    begin
        if IsNullGuid(Rec."No Receipt Declaration ID") then
            exit;
        NoReceiptDeclarationMgt.MarkDeclarationOutdated(Rec);
        if IsNullGuid(Rec."No Receipt Declaration ID") then
            UpdateNoReceiptType();
    end;

    internal procedure SetSkipRuleApplication(NewSkipRuleApplication: Boolean)
    begin
        SkipRuleApplication := NewSkipRuleApplication;
    end;

    /// <summary>
    /// Initializes the dimensions for the Expense.
    /// </summary>
    /// <param name="FieldNo">The number of the field whose value change triggers the default dimension update.</param>
    procedure CreateDimFromDefaultDim(FieldNo: Integer)
    var
        DefaultDimSource: List of [Dictionary of [Integer, Code[20]]];
    begin
        InitDefaultDimensionSources(DefaultDimSource, FieldNo);
        CreateDim(DefaultDimSource);
    end;

    /// <summary>
    /// Creates dimensions from default dimension sources for the expense.
    /// </summary>
    /// <param name="DefaultDimSource">List of dictionaries containing dimension source data.</param>
    local procedure CreateDim(DefaultDimSource: List of [Dictionary of [Integer, Code[20]]])
    begin
        "Shortcut Dimension 1 Code" := '';
        "Shortcut Dimension 2 Code" := '';

        "Dimension Set ID" :=
          DimMgt.GetRecDefaultDimID(
            Rec, CurrFieldNo, DefaultDimSource, '', "Shortcut Dimension 1 Code", "Shortcut Dimension 2 Code", 0, 0);

        DimMgt.UpdateGlobalDimFromDimSetID(Rec."Dimension Set ID", Rec."Shortcut Dimension 1 Code", Rec."Shortcut Dimension 2 Code");
    end;

    local procedure InitDefaultDimensionSources(var DefaultDimSource: List of [Dictionary of [Integer, Code[20]]]; FieldNo: Integer)
    begin
        DimMgt.AddDimSource(DefaultDimSource, Database::Employee, GetEmployeeNo(), FieldNo = Rec.FieldNo("Expense User No."));
        DimMgt.AddDimSource(DefaultDimSource, Database::Customer, Rec."Billable to Customer", FieldNo = Rec.FieldNo("Billable to Customer"));
        DimMgt.AddDimSource(DefaultDimSource, Database::Job, Rec."Job No.", FieldNo = Rec.FieldNo("Job No."));
        DimMgt.AddDimSource(DefaultDimSource, Database::"Salesperson/Purchaser", GetSalesPersonCodeFromEmployee());
    end;

    local procedure GetEmployeeNo(): Code[20]
    var
        ExpenseUser: Record "Expense User";
    begin
        if ExpenseUser.Get(Rec."Expense User No.") then
            exit(ExpenseUser."Employee No.")
        else
            exit('');
    end;

    local procedure GetSalesPersonCodeFromEmployee(): Code[20]
    var
        ExpenseUser: Record "Expense User";
        Employee: Record Employee;
    begin
        if ExpenseUser.Get(Rec."Expense User No.") then begin
            if Employee.Get(ExpenseUser."Employee No.") then
                exit(Employee."Salespers./Purch. Code");
        end else
            exit('');
    end;

    internal procedure CheckExpensePrerequisitesBeforeUsing()
    begin
        Rec.TestField("No.");
        Rec.TestField("Expense User No.");
        Rec.TestField("Expense Category");
    end;

    /// <summary>
    /// Recalculates the reimbursable, refundable, and local currency amounts of the expense based on the amount, the non-refundable amount, and the reimbursement type.
    /// </summary>
    procedure UpdateAmount()
    var
        ExpenseCurrency: Record Currency;
    begin
        ExpenseCurrency.Initialize(Rec."Currency Code");
        GeneralLedgerSetup.GetRecordOnce();
        UpdateCurrencyFactor();
        if Rec."Non-Refundable Amount" <> 0 then
            Rec.TestField(Refundable, true);

        Rec."Reimbursable Amount" := 0;
        Rec."Refundable Amount" := 0;
        if Rec.Refundable then begin
            if Rec."Reimbursement Type" = Rec."Reimbursement Type"::"Employee Paid" then
                Rec."Reimbursable Amount" := Rec.Amount - Rec."Non-Refundable Amount"
            else
                Rec."Reimbursable Amount" := -Rec."Non-Refundable Amount";

            Rec."Refundable Amount" := Rec.Amount - Rec."Non-Refundable Amount";
        end else
            if Rec."Reimbursement Type" <> Rec."Reimbursement Type"::"Employee Paid" then
                Rec."Reimbursable Amount" := -Rec.Amount;

        UpdateAmountLCY();
    end;

    local procedure UpdateAmountLCY()
    var
        ReceiptRequirement: Codeunit "EA Receipt Requirement";
    begin
        Rec."Amount (LCY)" := ReceiptRequirement.CalcAmountLCY(Rec.Amount, Rec."Currency Code", Rec."Expense Date", Rec."Currency Factor");
        Rec."Reimbursable Amount (LCY)" :=
            ReceiptRequirement.CalcAmountLCY(Rec."Reimbursable Amount", Rec."Currency Code", Rec."Expense Date", Rec."Currency Factor");
        Rec."Refundable Amount (LCY)" :=
            ReceiptRequirement.CalcAmountLCY(Rec."Refundable Amount", Rec."Currency Code", Rec."Expense Date", Rec."Currency Factor");
        Rec."Non-Refundable Amount (LCY)" :=
            ReceiptRequirement.CalcAmountLCY(Rec."Non-Refundable Amount", Rec."Currency Code", Rec."Expense Date", Rec."Currency Factor");
        UpdateNoReceiptType();
    end;

    // A current lost-receipt declaration is kept under the category's no-receipt limit, because the user declared it on purpose.
    // Only a Lost Receipt expense without a current declaration, for example after a change outdated it, becomes Receipt not needed.
    local procedure UpdateNoReceiptType()
    var
        NoReceiptDeclarationMgt: Codeunit "No Receipt Declaration Mgt.";
        ReceiptRequirement: Codeunit "EA Receipt Requirement";
    begin
        if ReceiptRequirement.IsReceiptNotNeeded(Rec."Expense Category", Rec."Amount (LCY)") then begin
            if Rec."No Receipt Type" = Rec."No Receipt Type"::"Lost Receipt" then begin
                if NoReceiptDeclarationMgt.HasCurrentDeclaration(Rec) then
                    exit;
                // Category validation temporarily resets the amount before the API applies the final amount.
                if Rec.Amount = 0 then
                    exit;
                NoReceiptDeclarationMgt.ClearDeclaration(Rec);
            end;
            Rec."No Receipt Type" := Rec."No Receipt Type"::"Receipt not needed";
            exit;
        end;

        if Rec."No Receipt Type" = Rec."No Receipt Type"::"Lost Receipt" then
            exit;
        Clear(Rec."No Receipt Type");
    end;

    local procedure UpdateCurrencyFactor()
    var
        ReceiptRequirement: Codeunit "EA Receipt Requirement";
    begin
        Rec."Currency Factor" := ReceiptRequirement.GetCurrencyFactor(Rec."Currency Code", Rec."Expense Date");
    end;

    local procedure UpdateFromExpenseCategory()
    var
        ExpenseCategory: Record "Expense Category";
        CardDescription: Text[100];
        IsCardExpense: Boolean;
    begin
        // The description of a card expense must survive a category change, like on a card line.
        IsCardExpense := Rec.HasCardTransactionValues();
        if IsCardExpense then
            CardDescription := Rec.Description;
        Rec.Description := '';
        Rec."Expense Detail Required" := Rec."Expense Detail Required"::" ";
        if Rec."Expense Category" = '' then begin
            Rec.Validate("Expense Location", '');
            Rec."Unit of Measure Code" := '';
            if IsCardExpense then
                Rec.Description := CardDescription;
            // Card amounts come from the transaction; manual expenses keep their currency when the category is cleared.
            if not IsCardExpense then begin
                Rec.Amount := 0;
                Rec.UpdateAmount();
            end;
            exit;
        end;
        if not ExpenseCategory.Get(Rec."Expense Category") then begin
            Rec.Validate("Expense Location", '');
            exit;
        end;

        Rec.Validate("Expense Detail Required", ExpenseCategory."Expense Detail Required");

        if ExpenseCategory."Expense Detail Required" <> ExpenseCategory."Expense Detail Required"::"Per Diem" then
            Rec.Validate("Expense Location", '');

        Rec.TestField("Expense User No.");

        Rec.Validate(Refundable, ExpenseCategory.Refundable);
        if IsCardExpense and (CardDescription <> '') then
            Rec.Validate(Description, CardDescription)
        else
            Rec.Validate(Description, ExpenseCategory."Posting Description");
        // Card expenses are always paid by the corporate card, regardless of the category defaults.
        if not IsCardExpense then begin
            Rec.Validate("Reimbursement Type", ExpenseCategory."Reimbursement Type");
            if ExpenseCategory."Default Payment Method" <> '' then
                Rec.Validate("Payment Method Code", ExpenseCategory."Default Payment Method");
        end;

        ExpenseAgentSetup.GetRecordOnce();
        if Rec."Expense Detail Required" = Rec."Expense Detail Required"::Mileage then begin
            ExpenseAgentSetup.TestField("Default Mileage UOM");
            Rec.Validate("Unit of Measure Code", ExpenseAgentSetup."Default Mileage UOM");
        end;

        ResetAmountFromExpenseCategory();
    end;

    local procedure ResetAmountFromExpenseCategory()
    begin
        // Amount and currency come from the card transaction and must survive a category change.
        if Rec.HasCardTransactionValues() then
            exit;

        Rec.Validate("Currency Code", '');
        Rec.Amount := 0;
        Rec.UpdateAmount();
    end;

    /// <summary>
    /// Opens the itemization lines of the expense for the expense category of the expense.
    /// </summary>
    procedure ShowItemization()
    var
        ExpenseItemization: Record "Expense Itemization";
    begin
        ExpenseItemization.SetRange("Expense No.", Rec."No.");
        ExpenseItemization.SetRange("Expense Category Code", Rec."Expense Category");

        Page.RunModal(Page::"Expense Itemizations", ExpenseItemization);
    end;

    /// <summary>
    /// Opens the participants of the expense.
    /// </summary>
    procedure ShowParticipants()
    var
        ExpenseParticipant: Record "Expense Participant";
    begin
        ExpenseParticipant.SetRange("Expense No.", Rec."No.");

        Page.RunModal(Page::"Expense Participants", ExpenseParticipant);
    end;

    /// <summary>
    /// Opens the per diem lines of the expense.
    /// </summary>
    procedure ShowPerDiem()
    var
        ExpensePerDiem: Record "Expense Per Diem";
    begin
        ExpensePerDiem.SetRange("Expense No.", Rec."No.");

        Page.RunModal(Page::"Per Diem Expenses", ExpensePerDiem);
    end;

    internal procedure SetCalledFromExpenseAgent(NewCalledFromExpenseAgent: Boolean)
    begin
        CalledFromExpenseAgent := NewCalledFromExpenseAgent;
    end;

    internal procedure GetVATAmounts(var VATAmount: Decimal; var VATAmountLCY: Decimal): Boolean
    var
        ExpenseVATSpecification: Record "Expense VAT Specification";
    begin
        ExpenseVATSpecification.SetRange("Expense No.", Rec."No.");
        ExpenseVATSpecification.CalcSums("VAT Amount", "VAT Amount (LCY)");
        VATAmount := ExpenseVATSpecification."VAT Amount";
        VATAmountLCY := ExpenseVATSpecification."VAT Amount (LCY)";
        exit(VATAmount <> 0);
    end;

    internal procedure UpdateVATSpecification(ExpenseNo: Code[20])
    var
        ExpenseCategory: Record "Expense Category";
        ExpenseItemization: Record "Expense Itemization";
        ExpenseVATSpec: Record "Expense VAT Specification";
        TempExpenseVATSpec: Record "Expense VAT Specification" temporary;
        LineNo: Integer;
    begin
        ExpenseAgentSetup.Get();
        if ExpenseAgentSetup."Default VAT Bus. Posting Group" = '' then
            exit;

        ExpenseVATSpec.SetRange("Expense No.", ExpenseNo);
        ExpenseVATSpec.SetRange(Source, ExpenseVATSpec.Source::Agent);
        if not ExpenseVATSpec.IsEmpty() then
            error(ModifyOrDeleteErr);

        ExpenseCategory.Get("Expense Category");
        case ExpenseCategory."Expense Detail Required" of
            ExpenseCategory."Expense Detail Required"::Itemize:
                begin
                    ExpenseItemization.SetRange("Expense No.", ExpenseNo);
                    if not ExpenseItemization.IsEmpty() then begin
                        ExpenseVATSpec.SetRange(Source);
                        ExpenseVATSpec.DeleteAll();

                        LineNo := 0;
                        ExpenseItemization.FindSet();
                        repeat
                            TempExpenseVATSpec.SetRange("Expense Category", ExpenseItemization."Expense Category Code");
                            TempExpenseVATSpec.SetRange("Expense Subcategory", ExpenseItemization."Expense Subcategory Code");
                            if TempExpenseVATSpec.FindFirst() then begin
                                TempExpenseVATSpec.Validate(Amount, TempExpenseVATSpec.Amount + ExpenseItemization.Amount);
                                TempExpenseVATSpec.Modify();
                            end else begin
                                TempExpenseVATSpec.Init();
                                TempExpenseVATSpec.Source := TempExpenseVATSpec.Source::Manual;
                                TempExpenseVATSpec."Expense No." := ExpenseNo;
                                LineNo += 1;
                                TempExpenseVATSpec."Line No." := LineNo;
                                TempExpenseVATSpec.Validate("Expense Category", ExpenseItemization."Expense Category Code");
                                TempExpenseVATSpec.Validate("Expense Subcategory", ExpenseItemization."Expense Subcategory Code");
                                TempExpenseVATSpec.Validate("VAT Bus. Posting Group", ExpenseAgentSetup."Default VAT Bus. Posting Group");
                                TempExpenseVATSpec.Validate("Amount", ExpenseItemization.Amount);
                                TempExpenseVATSpec.Insert();
                            end;
                        until ExpenseItemization.Next() = 0;
                    end;
                end;
            else
                if ExpenseCategory."VAT Prod. Posting Group" <> '' then begin
                    ExpenseVATSpec.SetRange(Source);
                    ExpenseVATSpec.DeleteAll();

                    TempExpenseVATSpec.Init();
                    TempExpenseVATSpec.Source := TempExpenseVATSpec.Source::Manual;
                    TempExpenseVATSpec."Expense No." := ExpenseNo;
                    LineNo += 1;
                    TempExpenseVATSpec."Line No." := LineNo;
                    TempExpenseVATSpec.Validate("Expense Category", "Expense Category");
                    if "Expense Subcategory" <> '' then
                        TempExpenseVATSpec.Validate("Expense Subcategory", "Expense Subcategory");
                    TempExpenseVATSpec.Validate("VAT Bus. Posting Group", ExpenseAgentSetup."Default VAT Bus. Posting Group");
                    TempExpenseVATSpec.Validate("Amount", Amount);
                    TempExpenseVATSpec.Insert();
                end;
        end;

        TempExpenseVATSpec.Reset();
        if TempExpenseVATSpec.FindSet() then
            repeat
                ExpenseVATSpec := TempExpenseVATSpec;
                ExpenseVATSpec.Insert();
            until TempExpenseVATSpec.Next() = 0;
    end;

    internal procedure IsItemizationRequired(): Boolean
    begin
        if Rec."Expense Detail Required" = Rec."Expense Detail Required"::Itemize then
            exit(true);

        exit(Rec.IsEnforcedItemizationRequired());
    end;

    internal procedure IsEnforcedItemizationRequired(): Boolean
    var
        ExpensePolicy: Record "Expense Policy";
    begin
        if (Rec."Expense Detail Required" = Rec."Expense Detail Required"::Itemize) or
           (Rec."Expense Detail Required" = Rec."Expense Detail Required"::Mileage) or
           (Rec."Expense Detail Required" = Rec."Expense Detail Required"::"Per Diem") or
           (Rec."Expense Category" = '')
        then
            exit(false);

        ExpensePolicy.SetRange("Expense Category Code", Rec."Expense Category");
        ExpensePolicy.SetRange(Enabled, true);
        ExpensePolicy.SetFilter("Policy Text", '<>%1', '');
        exit(not ExpensePolicy.IsEmpty());
    end;
}