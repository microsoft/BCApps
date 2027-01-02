// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.ExpenseAgent;

/// <summary>
/// Catalogue of expense-feature capabilities reported by this BC environment.
///
/// Each value is the source of truth for one boolean capability exposed via
/// the Expense Capabilities API page. Adding a value here is not enough on
/// its own — you must also add a matching branch in
/// "Expense Capabilities Provider".IsEnabled so the provider knows how
/// to derive the state.
///
/// Convention: the value emitted in the API's capabilityName
/// field is the enum value identifier.
/// Captions are Locked = true.
/// </summary>
enum 6984 "Expense Capability"
{
    Access = Internal;
    Extensible = false;
    Caption = 'Expense Capability', Locked = true;

    /// <summary>
    /// Project / task association is available on expenses
    /// </summary>
    value(0; Projects)
    {
        Caption = 'Projects', Locked = true;
    }

    /// <summary>
    /// Per diem locations query is available in the expense app
    /// </summary>
    value(1; PerDiemLocations)
    {
        Caption = 'Per Diem Locations', Locked = true;
    }

    /// <summary>
    /// Consolidated assigned-projects API (projects with nested tasks) is available
    /// </summary>
    value(2; ConsolidatedProjects)
    {
        Caption = 'Consolidated Projects', Locked = true;
    }

    /// <summary>
    /// VAT specifications are available when VAT reclaim is enabled
    /// </summary>
    value(3; VATSpecifications)
    {
        Caption = 'VAT Specifications', Locked = true;
    }

    /// <summary>
    /// Expense activity history API is available.
    /// </summary>
    value(4; ActivityLog)
    {
        Caption = 'Activity Log', Locked = true;
    }

    /// <summary>
    /// The backend supports AI-assisted policy evaluation. Reported
    /// enabled only when "Evaluate Policies" is enabled in the Expense Agent Setup.
    /// It's enabled by default for new setups. A backend that predates this feature omits the value entirely, so the frontend
    /// can treat an absent capability as "backend not ready".
    /// </summary>
    value(5; AiAssistedPolicyEvaluation)
    {
        Caption = 'AI-Assisted Policy Evaluation', Locked = true;
    }

    /// <summary>
    /// Mileage rate setup (vehicle types and date-range rates) is available in the expense app
    /// </summary>
    value(6; MileageRateSetup)
    {
        Caption = 'Mileage Rate Setup', Locked = true;
    }

    /// <summary>
    /// Submitter comments can be supplied during submission, and comments can be exchanged during rejection and resubmission.
    /// </summary>
    value(7; ApprovalConversation)
    {
        Caption = 'Approval Conversation', Locked = true;
    }

    /// <summary>
    /// Travel requests are available in the expense app.
    /// </summary>
    value(8; TravelRequest)
    {
        Caption = 'Travel Request', Locked = true;
    }

    /// <summary>
    /// Credit card feed APIs are supported by this backend, independently of provider setup or mandatory card selection.
    /// </summary>
    value(9; CreditCardFeed)
    {
        Caption = 'Credit Card Feed', Locked = true;
    }

    /// <summary>
    /// No receipt declarations and category thresholds are enabled by company policy.
    /// </summary>
    value(10; NoReceipt)
    {
        Caption = 'No Receipt', Locked = true;
    }

    /// <summary>
    /// Expense reports expose their active approver and can be filtered by that approver.
    /// </summary>
    value(11; ActiveApproverRouting)
    {
        Caption = 'Active Approver Routing', Locked = true;
    }

    /// <summary>
    /// Interim approvers can be assigned when Allow Interim Approvers is enabled in Expense Agent Setup.
    /// </summary>
    value(12; InterimApprover)
    {
        Caption = 'Interim Approver', Locked = true;
    }

    /// <summary>
    /// Approval actions return an explicit outcome, independently of interim approver setup.
    /// </summary>
    value(13; ApprovalsWithOutcome)
    {
        Caption = 'Approvals With Outcome', Locked = true;
    }

    /// <summary>
    /// Card receipt data can replace the current receipt of a corporate card expense and its expense report line.
    /// </summary>
    value(14; CardReceiptReplace)
    {
        Caption = 'Card Receipt Replace', Locked = true;
    }

    /// <summary>
    /// Enabled category policies require itemization except for mileage and per diem expenses.
    /// </summary>
    value(15; ItemizationForPolicies)
    {
        Caption = 'Itemization For Policies', Locked = true;
    }

    /// <summary>
    /// expenseUsers({id})/receiptRequirementChecks returns whether an expense needs a receipt without saving anything, and
    /// the receipt of a corporate card expense report line on an open expense report can be declared lost
    /// (expenseReportLines create/cancelNoReceiptDeclaration). Requires Allow No Receipt in Expense Agent Setup.
    /// </summary>
    value(16; ReceiptCompliance)
    {
        Caption = 'Receipt Compliance', Locked = true;
    }

    /// <summary>
    /// Submitters can assign or change the interim approver on their expense reports. Reported enabled only when the agent,
    /// "Allow Interim Approvers", and "Allow Change Interim Approver" are enabled in the Expense Agent Setup.
    /// </summary>
    value(17; InterimApproverChange)
    {
        Caption = 'Interim Approver Change', Locked = true;
    }

    /// <summary>
    /// Travel requests, expenses and expense report lines accept startTimeZone and endTimeZone (Windows time zone IDs)
    /// next to their UTC start and end date-times, and per diem uses the local calendar days of the trip.
    /// </summary>
    value(18; PerDiemTimeZones)
    {
        Caption = 'Per Diem Time Zones', Locked = true;
    }

    /// <summary>
    /// V2 consumption APIs are supported, independently of pipeline activation or available quota.
    /// </summary>
    value(19; ConsumptionV2)
    {
        Caption = 'Consumption V2', Locked = true;
    }

    /// <summary>
    /// Expense reports go through approval. Reported enabled only when Enable Approvals is turned on in the Expense Agent Setup.
    /// When disabled, submitting an expense report for approval is not possible.
    /// </summary>
    value(20; Approvals)
    {
        Caption = 'Approvals', Locked = true;
    }
}
