// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Agent.PayablesAgent;

interface "PADev Controlled Fixture"
{
    Access = Internal;

    procedure GetKey(): Text[250];

    procedure Describe(): Text;

    procedure Create();

    procedure GetDetails(): Text
    begin
        exit(Describe());
    end;

    procedure TryGetRecordId(var RecId: RecordId): Boolean
    begin
        exit(false);
    end;
}
