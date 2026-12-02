// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Intercompany.Partner;

using Microsoft.Foundation.Company;

/// <summary>
/// Turns off the indexes on the "IC Partner Code" field of the G/L Entry, Customer and Vendor tables in a new company
/// that has no IC partners. Runs as a background task so that company initialization doesn't wait for the index changes.
/// </summary>
codeunit 438 "IC Partner Code Indexes"
{
    Access = Internal;

    trigger OnRun()
    var
        ICPartner: Record "IC Partner";
    begin
        ICPartner.DisableICPartnerCodeIndexesIfICNotUsed();
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Company-Initialize", 'OnCompanyInitialize', '', false, false)]
    local procedure ScheduleDisableICPartnerCodeIndexesOnCompanyInitialize()
    begin
        if not TaskScheduler.CanCreateTask() then
            exit;

        TaskScheduler.CreateTask(Codeunit::"IC Partner Code Indexes", 0, true, CompanyName(), CurrentDateTime());
    end;
}
