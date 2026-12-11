// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Agent.PayablesAgent;

/// <summary>
/// A kind of record the development tools own (Vendor, Item, ...). Kind-level: implementations ignore any fixture
/// configuration. Listed by the enum of the same name.
/// </summary>
interface "PADev Fixture Kind"
{
    Access = Internal;

    /// <summary>
    /// Afterwards no record of this kind carries a fixture key. Deletes without BC's validation (a posted invoice from
    /// a previous run doesn't stop it): history may be left pointing to records that no longer exist, which is fine
    /// in the companies the tools run in. Delete what would get in the way of the next run (e.g. a vendor's contacts).
    /// </summary>
    procedure DeleteAllOwned();
}
