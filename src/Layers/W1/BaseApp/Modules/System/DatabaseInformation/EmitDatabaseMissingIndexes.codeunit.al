namespace System.Telemetry;

using System.Diagnostics;

codeunit 9522 "Emit Database Missing Indexes"
{
    Access = Internal;

    var
        DatabaseMissingIndexTxt: Label 'Database Missing Index', Locked = true;

    trigger OnRun()
    var
        DatabaseMissingIndexes: Record "Database Missing Indexes";
        Telemetry: Codeunit Telemetry;
    begin
        if not DatabaseMissingIndexes.ReadPermission() then
            exit;

        if not DatabaseMissingIndexes.FindSet() then
            exit;

        repeat
            Telemetry.LogMessage('0000DMI', DatabaseMissingIndexTxt, Verbosity::Warning, DataClassification::SystemMetadata, TelemetryScope::All, GetCustomDimensions(DatabaseMissingIndexes));
        until DatabaseMissingIndexes.Next() = 0;
    end;

    local procedure GetCustomDimensions(DatabaseMissingIndexes: Record "Database Missing Indexes") CustomDimensions: Dictionary of [Text, Text]
    begin
        AddDimension(CustomDimensions, 'TableName', DatabaseMissingIndexes."Table Name");
        if not IsNullGuid(DatabaseMissingIndexes."Extension Id") then
            CustomDimensions.Add('ExtensionId', Format(DatabaseMissingIndexes."Extension Id"));
        CustomDimensions.Add('Handle', Format(DatabaseMissingIndexes."Index Handle", 0, 9));
        AddDimension(CustomDimensions, 'Statement', DatabaseMissingIndexes.Statement);
        AddDimension(CustomDimensions, 'EqualityColumns', DatabaseMissingIndexes."Index Equality Columns");
        AddDimension(CustomDimensions, 'InequalityColumns', DatabaseMissingIndexes."Index Inequality Columns");
        AddDimension(CustomDimensions, 'IncludeColumns', DatabaseMissingIndexes."Index Include Columns");
        CustomDimensions.Add('UserSeeks', Format(DatabaseMissingIndexes."User Seeks", 0, 9));
        if DatabaseMissingIndexes."User Scans" <> 0 then
            CustomDimensions.Add('UserScans', Format(DatabaseMissingIndexes."User Scans", 0, 9));
        CustomDimensions.Add('AverageImpact', Format(DatabaseMissingIndexes."Average User Impact", 0, 9));
        CustomDimensions.Add('AverageTotalCost', Format(DatabaseMissingIndexes."Average Total User Cost", 0, 9));
        CustomDimensions.Add('EstimatedBenefit', Format(DatabaseMissingIndexes."Estimated Benefit", 0, 9));
    end;

    local procedure AddDimension(var CustomDimensions: Dictionary of [Text, Text]; DimensionName: Text; DimensionValue: Text)
    begin
        if DimensionValue = '' then
            exit;
        CustomDimensions.Add(DimensionName, DimensionValue);
    end;
}
