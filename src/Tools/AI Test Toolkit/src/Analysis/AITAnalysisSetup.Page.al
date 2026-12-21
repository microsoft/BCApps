// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace System.TestTools.AITestToolkit;

page 149055 "AIT Analysis Setup"
{
    Caption = 'AI Evaluation Analysis Setup';
    PageType = Card;
    SourceTable = "AIT Analysis Setup";
    ApplicationArea = All;
    UsageCategory = Administration;
    InsertAllowed = false;
    DeleteAllowed = false;

    layout
    {
        area(Content)
        {
            group(General)
            {
                Caption = 'Native Workspace Analysis';
                field(Enabled; Rec.Enabled) { }
                field(Timeout; Rec."Timeout (ms)") { }
                field(Retention; Rec."Workspace Retention Days") { }
            }
        }
    }

    trigger OnOpenPage()
    begin
        if not Rec.Get() then begin
            Rec.Init();
            Rec.Insert();
        end;
    end;
}
