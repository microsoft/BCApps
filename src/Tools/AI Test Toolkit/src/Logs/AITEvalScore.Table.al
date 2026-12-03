// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace System.TestTools.AITestToolkit;

/// <summary>
/// Named scores, metrics and tags that an eval reports for one log entry.
/// </summary>
table 149042 "AIT Eval Score"
{
    Caption = 'AI Eval Score';
    DataClassification = SystemMetadata;
    Extensible = false;
    Access = Public;
    ReplicateData = false;

    fields
    {
        field(1; "Log Entry No."; Integer)
        {
            Caption = 'Log Entry No.';
            TableRelation = "AIT Log Entry";
            ToolTip = 'Specifies the log entry of the eval that reported the value.';
        }
        field(2; Kind; Enum "AIT Eval Score Kind")
        {
            Caption = 'Kind';
            ToolTip = 'Specifies whether the value is a score between 0 and 1, a metric or a tag.';
        }
        field(3; Name; Text[100])
        {
            Caption = 'Name';
            ToolTip = 'Specifies the name of the score, metric or tag.';
        }
        field(10; Value; Decimal)
        {
            Caption = 'Value';
            AutoFormatType = 0;
            DecimalPlaces = 0 : 5;
            ToolTip = 'Specifies the value of the score or metric. For several evals, the value is the average.';
        }
        field(11; "Text Value"; Text[250])
        {
            Caption = 'Text Value';
            DataClassification = CustomerContent;
            ToolTip = 'Specifies the value of the tag.';
        }
        field(12; "Core Score"; Boolean)
        {
            Caption = 'Core Score';
            ToolTip = 'Specifies whether the score is the main quality measure of the eval.';
        }
        field(20; "Test Suite Code"; Code[100])
        {
            Caption = 'Eval Suite Code';
            TableRelation = "AIT Test Suite";
        }
        field(21; "Test Method Line No."; Integer)
        {
            Caption = 'Line No.';
        }
        field(22; Version; Integer)
        {
            Caption = 'Version';
            ToolTip = 'Specifies the version of the eval run.';
        }
        field(30; "No. of Evals"; Integer)
        {
            Caption = 'No. of Evals';
            ToolTip = 'Specifies the number of evals that reported the value.';
        }
    }

    keys
    {
        key(Key1; "Log Entry No.", Kind, Name)
        {
            Clustered = true;
        }
        key(Key2; "Test Suite Code", "Test Method Line No.", Version, "Core Score")
        {
            SumIndexFields = Value;
        }
    }
}
