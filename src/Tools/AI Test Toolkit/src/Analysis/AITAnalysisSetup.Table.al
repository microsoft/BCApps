// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace System.TestTools.AITestToolkit;

table 149044 "AIT Analysis Setup"
{
    Caption = 'AI Evaluation Analysis Setup';
    DataClassification = SystemMetadata;

    fields
    {
        field(1; "Primary Key"; Code[10]) { Caption = 'Primary Key'; }
        field(2; Enabled; Boolean)
        {
            Caption = 'Enabled';
            ToolTip = 'Specifies whether configured evaluation turns may submit their included evidence to native AI Workspaces.';
        }
        field(3; "Timeout (ms)"; Integer)
        {
            Caption = 'Timeout (ms)';
            ToolTip = 'Specifies the total synchronous analysis budget, including submission and bounded cancellation.';
            InitValue = 180000;
            MinValue = 10000;
            MaxValue = 600000;
        }
        field(4; "Workspace Retention Days"; Integer)
        {
            Caption = 'Workspace Retention Days';
            ToolTip = 'Specifies workspace idle retention within the platform limit. Zero uses the platform default. Saved evaluation findings are retained with their evaluation log.';
            MinValue = 0;
            MaxValue = 30;
        }
    }

    keys
    {
        key(PK; "Primary Key") { Clustered = true; }
    }
}
