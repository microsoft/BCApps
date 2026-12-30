// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Agent.PayablesAgent;

using Microsoft.Purchases.Document;
using System.Agents;

tableextension 3340 "PA Purchase Attention" extends "Purchase Header"
{
    fields
    {
        field(3340; "PA Task ID"; BigInteger)
        {
            Caption = 'Payables Agent task ID';
            DataClassification = SystemMetadata;
            Editable = false;
            AllowInCustomizations = Never;
        }
        field(3341; "PA Needs Attention"; Boolean)
        {
            Caption = 'Payables Agent needs attention';
            FieldClass = FlowField;
            CalcFormula = exist("Agent Task" where(ID = field("PA Task ID"), "Needs Attention" = const(true)));
            Editable = false;
        }
        field(3342; "PA Current Review"; Boolean)
        {
            Caption = 'Payables Agent waiting for review';
            FieldClass = FlowField;
            // The timeline provider computes Present by equality with a single step ID per task.
            CalcFormula = exist("Agent Task Timeline Step" where("Task ID" = field("PA Task ID"), Category = const(Present),
                Type = const(UserInterventionRequest), "User Intervention Request Type" = const(ReviewRecord)));
            Editable = false;
        }
    }
}
