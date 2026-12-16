// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Utilities;

/// <summary>
/// Features that have their own indexes on shared tables, which codeunit "Feature-Specific Indexes" turns off in companies that don't use the feature.
/// </summary>
/// <remarks>
/// Each value is turned off by its own upgrade step. Several values can belong to the same feature and share its usage signal.
/// </remarks>
enum 446 "Feature With Specific Indexes"
{
    Access = Internal;
    Extensible = false;

    value(0; Intercompany)
    {
        Caption = 'Intercompany';
    }
    value(1; Projects)
    {
        Caption = 'Projects';
    }
    value(2; "Sales Tax")
    {
        Caption = 'Sales Tax';
    }
    value(3; "Project Entries and Lines")
    {
        Caption = 'Project Entries and Lines';
    }
}
