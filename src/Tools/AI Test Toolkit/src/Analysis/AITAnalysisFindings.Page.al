// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace System.TestTools.AITestToolkit;

page 149053 "AIT Analysis Findings"
{
    Caption = 'Checks and Recommendations';
    PageType = ListPart;
    SourceTable = "AIT Analysis Finding";
    ApplicationArea = All;
    Editable = false;
    InsertAllowed = false;
    ModifyAllowed = false;
    DeleteAllowed = false;

    layout
    {
        area(Content)
        {
            repeater(Checks)
            {
                field(Name; Rec.Name) { ToolTip = 'Specifies the check. Only expected_actual is a reserved stable name.'; }
                field(Result; Rec.Result) { ToolTip = 'Specifies the judgment for this check.'; }
                field(Reason; ReasonText) { Caption = 'Reason'; ToolTip = 'Specifies the evidence-based explanation.'; MultiLine = true; }
                field(Evidence; EvidenceText) { Caption = 'Evidence'; ToolTip = 'Specifies validated references into the captured turn.'; MultiLine = true; }
                field(Recommendation; RecommendationText) { Caption = 'Recommendation'; ToolTip = 'Specifies a suggested fix, when available. It is not applied automatically.'; MultiLine = true; }
            }
        }
    }

    trigger OnAfterGetRecord()
    var
        Details: JsonObject;
        Recommendation: JsonToken;
    begin
        Details := Rec.GetDetails();
        ReasonText := Details.GetText('reason');
        Details.GetArray('evidence').WriteTo(EvidenceText);
        Details.Get('recommendation', Recommendation);
        Clear(RecommendationText);
        if not Recommendation.AsValue().IsNull() then
            RecommendationText := Recommendation.AsValue().AsText();
    end;

    var
        ReasonText: Text;
        EvidenceText: Text;
        RecommendationText: Text;
}
