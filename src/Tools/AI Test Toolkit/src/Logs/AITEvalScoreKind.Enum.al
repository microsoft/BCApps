// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace System.TestTools.AITestToolkit;

enum 149035 "AIT Eval Score Kind"
{
    Caption = 'AI Eval Score Kind';
    Extensible = false;
    Access = Public;

    /// <summary>
    /// A quality score between 0 and 1. Scores are averaged per eval line and version.
    /// </summary>
    value(0; Score)
    {
        Caption = 'Score';
    }
    /// <summary>
    /// A numeric measurement without a fixed range, such as a count or a duration.
    /// </summary>
    value(1; Metric)
    {
        Caption = 'Metric';
    }
    /// <summary>
    /// A text value that segments the results, such as a document type.
    /// </summary>
    value(2; Tag)
    {
        Caption = 'Tag';
    }
}
