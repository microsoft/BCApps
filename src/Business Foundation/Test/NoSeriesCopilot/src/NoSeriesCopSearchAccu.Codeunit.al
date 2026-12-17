// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Foundation.NoSeries.Test;

using System.TestLibraries.Utilities;
using System.TestTools.AITestToolkit;
using System.TestTools.TestRunner;

codeunit 133691 "No. Series Cop. Search Accu."
{
    Subtype = Test;
    TestPermissions = Disabled;
    TestType = AITest;

    var
        Assert: Codeunit "Library Assert";
        AITTestContext: Codeunit "AIT Test Context";
        NoSeriesCopilotTestLib: Codeunit "Library - No. Series Copilot";
        TooFewExpectedErr: Label '%1 of the expected fields were found, at least %2 are required.', Comment = '%1 = Number of found expected fields, %2 = Required number';
        TooManyUnexpectedErr: Label '%1 unexpected fields were found, at most %2 are tolerated: %3', Comment = '%1 = Number of unexpected fields, %2 = Tolerated number, %3 = List of unexpected fields';

    [Test]
    procedure SearchFindsExpectedSetupFields()
    var
        ExpectedData: Codeunit "Test Input Json";
        AcceptableData: Codeunit "Test Input Json";
        Entities: List of [Text];
        Results: JsonArray;
        Result: JsonToken;
        ResultsText: Text;
        UnexpectedFields: Text;
        FoundExpectedCount: Integer;
        UnexpectedCount: Integer;
    begin
        // [SCENARIO] Keyword and semantic search together find the setup number series fields for the entities of a request
        // [GIVEN] The entities from the dataset, or the question when the dataset lists no entities
        GetEntities(Entities);

        // [WHEN] All search methods run
        Results := NoSeriesCopilotTestLib.SearchRelevantFields(Entities);
        Results.WriteTo(ResultsText);
        AITTestContext.SetTestOutput(ResultsText);

        // [THEN] Enough expected fields are found, and not more fields outside the expected and acceptable ones than tolerated
        ExpectedData := AITTestContext.GetExpectedData();
        GetAcceptableData(AcceptableData);
        foreach Result in Results do
            if IsListed(Result, ExpectedData) then
                FoundExpectedCount += 1
            else
                if not IsListed(Result, AcceptableData) then begin
                    UnexpectedCount += 1;
                    UnexpectedFields += GetResultText(Result, 'tableName') + ' / ' + GetResultText(Result, 'fieldName') + '; ';
                end;

        Assert.IsTrue(
            FoundExpectedCount >= GetLimit('min_expected', ExpectedData.GetElementCount()),
            StrSubstNo(TooFewExpectedErr, FoundExpectedCount, GetLimit('min_expected', ExpectedData.GetElementCount())));
        Assert.IsTrue(
            UnexpectedCount <= GetLimit('max_unexpected', 0),
            StrSubstNo(TooManyUnexpectedErr, UnexpectedCount, GetLimit('max_unexpected', 0), UnexpectedFields));
    end;

    local procedure GetEntities(var Entities: List of [Text])
    var
        EntitiesInput: Codeunit "Test Input Json";
        Found: Boolean;
        i: Integer;
    begin
        EntitiesInput := AITTestContext.GetInput().ElementExists('entities', Found);
        if not Found then begin
            Entities.Add(AITTestContext.GetQuery().ValueAsText());
            exit;
        end;

        for i := 0 to EntitiesInput.GetElementCount() - 1 do
            Entities.Add(EntitiesInput.ElementAt(i).ValueAsText());
    end;

    local procedure GetAcceptableData(var AcceptableData: Codeunit "Test Input Json")
    var
        Found: Boolean;
    begin
        AcceptableData := AITTestContext.GetInput().ElementExists('acceptable_data', Found);
    end;

    local procedure GetLimit(Name: Text; DefaultLimit: Integer): Integer
    var
        Limit: Codeunit "Test Input Json";
        Found: Boolean;
    begin
        Limit := AITTestContext.GetInput().ElementExists(Name, Found);
        if not Found then
            exit(DefaultLimit);
        exit(Limit.ValueAsInteger());
    end;

    local procedure IsListed(Result: JsonToken; ListedFields: Codeunit "Test Input Json"): Boolean
    var
        ListedField: Codeunit "Test Input Json";
        i: Integer;
    begin
        for i := 0 to ListedFields.GetElementCount() - 1 do begin
            ListedField := ListedFields.ElementAt(i);
            if (GetResultText(Result, 'tableName') = ListedField.Element('table_name').ValueAsText()) and
               (GetResultText(Result, 'fieldName') = ListedField.Element('field_name').ValueAsText())
            then
                exit(true);
        end;
        exit(false);
    end;

    local procedure GetResultText(Result: JsonToken; Name: Text): Text
    var
        Value: JsonToken;
    begin
        Result.AsObject().Get(Name, Value);
        exit(Value.AsValue().AsText());
    end;
}
