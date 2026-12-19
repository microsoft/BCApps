// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Finance.VAT.Reporting;

/// <summary>
/// Defines VAT report configuration types determining report format and processing behavior.
/// Controls validation rules, submission methods, and data collection requirements for different VAT report types.
/// </summary>
#if CLEANSCHEMA33
// The obsolete BAS member is replaced by the AU-local member and migrated by Upgrade BAS Report Type.
#pragma warning disable AS0083
#endif
enum 740 "VAT Report Configuration"
{
    Extensible = true;
    AssignmentCompatibility = true;

    /// <summary>
    /// European Community Sales List for intra-community VAT reporting requirements.
    /// </summary>
    value(0; "EC Sales List") { Caption = 'EC Sales List'; }
    /// <summary>
    /// Standard VAT return for periodic VAT liability reporting to tax authorities.
    /// </summary>
    value(1; "VAT Return") { Caption = 'VAT Return'; }
    /// <summary>
    /// Intrastat report for statistical reporting of goods movement within EU.
    /// </summary>
    value(2; "Intrastat Report") { Caption = 'Intrastat Report'; }
#if not CLEANSCHEMA33
// Retain the published BAS value until the schema cutover, including in clean builds.
#pragma warning disable AS0105
    value(3; "BAS Report")
    {
        Caption = 'BAS Report';
        ObsoleteState = Pending;
        ObsoleteReason = 'Use the AU-local BAS Report AU value after the report type upgrade.';
        ObsoleteTag = '30.0';
    }
#pragma warning restore AS0105
#endif
}
#if CLEANSCHEMA33
#pragma warning restore AS0083
#endif
