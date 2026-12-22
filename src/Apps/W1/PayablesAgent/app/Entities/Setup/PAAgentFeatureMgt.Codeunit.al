// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Agent.PayablesAgent;

codeunit 3337 "PA Agent Feature Mgt."
{
    Access = Internal;
    InherentEntitlements = X;
    InherentPermissions = X;
    Permissions = tabledata "PA Agent Feature Setup" = RIM;

    internal procedure IsBusinessIQEnabled(AgentUserId: Guid): Boolean
    var
        FeatureSetup: Record "PA Agent Feature Setup";
    begin
        if IsNullGuid(AgentUserId) then
            exit(false);
        if not FeatureSetup.Get(AgentUserId) then
            exit(false);

        exit(FeatureSetup."Use Business IQ");
    end;

    internal procedure SetBusinessIQEnabled(AgentUserId: Guid; Enabled: Boolean)
    var
        FeatureSetup: Record "PA Agent Feature Setup";
    begin
        FeatureSetup."Agent User ID" := AgentUserId;
        FeatureSetup.TestField("Agent User ID");
        if not FeatureSetup.Get(AgentUserId) then begin
            if not Enabled then
                exit;
            FeatureSetup."Use Business IQ" := true;
            FeatureSetup.Insert(true);
            exit;
        end;

        if FeatureSetup."Use Business IQ" = Enabled then
            exit;

        FeatureSetup."Use Business IQ" := Enabled;
        FeatureSetup.Modify(true);
    end;
}
