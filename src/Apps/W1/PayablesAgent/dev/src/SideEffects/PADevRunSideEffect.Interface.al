// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Agent.PayablesAgent;

/// <summary>
/// Data a run is expected to leave behind, e.g. the purchase invoice the agent created. Found by an anchor (a
/// fixture) or a natural identity. Find must not match records the tools own (fixtures): filter them out in the query.
/// </summary>
interface "PADev Run Side Effect"
{
    Access = Internal;

    /// <summary>One line, e.g. Purchase documents (open and posted) of Vendor "Sunshine Office Supplies Ltd".</summary>
    procedure Describe(): Text;

    /// <summary>Must work whether or not a run happened, and must not depend on the run being finished.</summary>
    procedure Find(var Found: List of [RecordId]);

    /// <summary>Deletes a found record (without validation if BC would refuse; the company may end up inconsistent).</summary>
    procedure Delete(Found: RecordId);
}
