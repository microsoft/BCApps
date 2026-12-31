// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Agent.PayablesAgent;

codeunit 3316 "PA Source Recovery"
{
    Access = Internal;
    TableNo = "PA Retrieval Schedule";
    InherentEntitlements = X;
    InherentPermissions = X;
    Permissions = tabledata "PA Source Setup" = R;

    trigger OnRun()
    var
        Source: Record "PA Source Setup";
        Scheduler: Codeunit "PA Source Scheduler";
        Management: Codeunit "PA Source Run Management";
        EmptyId: Guid;
    begin
        if not Scheduler.IsCurrent(Rec."Activation ID") then
            exit;
        Source.ReadIsolation := IsolationLevel::ReadCommitted;
        Source.SetFilter("Run ID", '<>%1', EmptyId);
        if Source.FindSet() then
            repeat
                if not Scheduler.IsCurrent(Rec."Activation ID") then
                    exit;
                Management.RecoverEndedRun(Source.Id, Source."Run ID", Rec."Activation ID");
            until Source.Next() = 0;
        Scheduler.Recover(Rec."Activation ID");
    end;
}
