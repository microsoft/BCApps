// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Agent.PayablesAgent;

/// <summary>
/// One record the development tools own and a variant relies on. Configure the implementation through its own fluent
/// setters, then declare it ("PADev Scenario Declarations".AddFixture). Records are found by their "PADev Fixture Key" (GetKey),
/// never by name. Removing owned data is per kind, not per fixture: see interface "PADev Fixture Kind".
/// </summary>
interface "PADev Controlled Fixture"
{
    Access = Internal;

    /// <summary>KIND:IDENTITY, from identity parameters only (see "PADev Fixture Key".Compose).</summary>
    procedure GetKey(): Text[250];

    /// <summary>One line, e.g. Vendor "Sunshine Office Supplies Ltd".</summary>
    procedure Describe(): Text;

    /// <summary>Afterwards exactly one active record carries GetKey() and matches the configuration (an upsert, so it is safe to call twice).</summary>
    procedure Create();

    /// <summary>The whole configuration, human readable (one fact per line): what Create makes the record look like.</summary>
    procedure GetDetails(): Text
    begin
        exit(Describe());
    end;

    /// <summary>The active record carrying the key, if it exists.</summary>
    procedure TryGetRecordId(var RecId: RecordId): Boolean
    begin
        exit(false);
    end;
}
