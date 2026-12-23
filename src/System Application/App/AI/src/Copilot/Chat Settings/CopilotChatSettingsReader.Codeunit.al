// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace System.AI;

/// <summary>
/// Provides the effective Copilot Chat settings of a user to the Business Central platform.
/// </summary>
/// <remarks>
/// PLATFORM CONTRACT: the platform invokes this codeunit by its fixed ID (7790) and verifies the owning app.
/// Do not change the object ID, the procedure name or its signature, or the JSON shape returned.
/// </remarks>
codeunit 7790 "Copilot Chat Settings Reader"
{
    Access = Public;
    InherentEntitlements = X;
    InherentPermissions = X;

    /// <summary>
    /// Gets the effective Copilot Chat settings of a user in the current environment.
    /// The procedure is read-only: it does not commit, show UI or change any stored value.
    /// The result depends only on the specified user and the environment, never on the calling session's user or company:
    /// the Copilot Chat master check uses the capability status, the tenant block list and the organization-level privacy notice
    /// decisions, falling back to the specified user's own privacy notice approval only when the organization has not decided.
    /// </summary>
    /// <param name="UserSecurityId">The security ID of the user whose settings to resolve.</param>
    /// <returns>
    /// A JSON document: {"version":1,"read":{"decision":..,"reason":..},"edit":{..},"businessSkills":{..},"deleteRecords":{..}}.
    /// For read, edit and businessSkills, decision is "allowed" or "denied" and reason is "default", "override" or "masterOff".
    /// Read is always allowed with reason "default" while Microsoft Copilot is active, and denied with reason "masterOff" otherwise.
    /// For edit, businessSkills and deleteRecords, a user with a user setting gets reason "override" and any other user gets reason "default",
    /// unless "masterOff" (or "editDenied" for deleteRecords) takes precedence.
    /// For deleteRecords, decision is "allowed" (proceed without asking), "ask" (always pause and ask) or "denied" (blocked), and reason
    /// is "default", "override", "masterOff" or "editDenied"; deleting records is always denied when edit is denied.
    /// An error is raised on failure (for example an empty or unknown user security ID); a default value is never returned on failure.
    /// </returns>
    procedure GetCopilotChatSettings(UserSecurityId: Guid): Text
    var
        CopilotChatSettingsImpl: Codeunit "Copilot Chat Settings Impl.";
    begin
        exit(CopilotChatSettingsImpl.GetSettingsJson(UserSecurityId));
    end;
}
