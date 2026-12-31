// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Agent.PayablesAgent;

codeunit 3358 "PA Waiting List Cleanup"
{
    Access = Internal;
    InherentEntitlements = X;
    InherentPermissions = X;
    Permissions = tabledata "PA Waiting Item" = RD;

    internal procedure RemoveCompleted(RunManagement: Codeunit "PA Source Run Management"; AtTime: DateTime)
    var
        Source: Record "PA Source Setup";
        Waiting: Record "PA Waiting Item";
        SevenDays: Duration;
    begin
        SevenDays := 7 * 24 * 60 * 60 * 1000;
        RunManagement.GetOwnedSource(Source, true);
        Waiting.SetRange("Source Id", Source.Id);
        Waiting.SetRange("Preparation State", "PA Preparation State"::Done);
        Waiting.SetFilter("Receipt State", '<>%1', "PA Receipt State"::Pending);
        Waiting.SetFilter("Completed At", '>%1&<=%2', 0DT, AtTime - SevenDays);
        Waiting.DeleteAll();
    end;
}
