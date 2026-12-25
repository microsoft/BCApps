// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Test.Utilities;

using System.TestLibraries.Utilities;

codeunit 139203 "Library Random Lifecycle Tests"
// [FEATURE] [Library Random] [Native Test Lifecycle]
{
    Subtype = Test;
    TestPermissions = Disabled;

    var
        LibraryRandom: Codeunit "Library - Random";
        Assert: Codeunit "Library Assert";

    [Test]
    procedure RandomIsInitializedBeforeFirstUse()
    var
        ActualFirst: Integer;
        ActualValue: Integer;
        ExpectedFirst: Integer;
        ExpectedValue: Integer;
    begin
        // [SCENARIO] First library use continues the native procedure's default random sequence without rewinding.
        // [GIVEN] The native lifecycle has initialized the random seed before the procedure.
        // [WHEN] Random values are drawn directly and through the library.
        ActualFirst := Random(100000);
        ActualValue := LibraryRandom.RandInt(100000);
        // [GIVEN] The expected sequence is reproduced with the default seed.
        LibraryRandom.SetSeed(1);
        ExpectedFirst := Random(100000);
        ExpectedValue := LibraryRandom.RandInt(100000);

        // [THEN] Both draws match the uninterrupted default sequence.
        Assert.AreEqual(ExpectedFirst, ActualFirst, 'Native procedures must start with the default sequence.');
        Assert.AreEqual(ExpectedValue, ActualValue, 'First library use must not rewind the shared random sequence.');
        // [GIVEN] A nondefault seed is left for the next procedure boundary.
        LibraryRandom.SetSeed(8721);
    end;

    [Test]
    procedure PreviousSeedDoesNotLeak()
    var
        ActualValue: Integer;
        ExpectedValue: Integer;
    begin
        // [SCENARIO] A procedure uses the default sequence rather than a seed left by an earlier procedure.
        // [GIVEN] The native lifecycle has initialized a new procedure.
        // [WHEN] Its first library value is drawn.
        ActualValue := LibraryRandom.RandInt(100000);
        // [GIVEN] The expected first value is reproduced with the default seed.
        LibraryRandom.SetSeed(1);
        ExpectedValue := LibraryRandom.RandInt(100000);

        // [THEN] The value belongs to the default sequence.
        Assert.AreEqual(ExpectedValue, ActualValue, 'A previous procedure seed must not leak into this procedure.');
    end;

    [Test]
    procedure ExplicitBodySeedIsPreserved()
    var
        ExpectedFirst: Integer;
        ExpectedSecond: Integer;
    begin
        // [SCENARIO] A procedure can override the default seed without its sequence being interrupted.
        // [GIVEN] Two expected values are calculated for an explicit seed.
        Randomize(37);
        ExpectedFirst := Random(100000);
        ExpectedSecond := Random(100000);
        // [WHEN] The procedure selects that seed through the library.
        LibraryRandom.SetSeed(37);

        // [THEN] Consecutive library draws follow the explicit sequence.
        Assert.AreEqual(ExpectedFirst, LibraryRandom.RandInt(100000), 'The body must be able to override the automatic seed.');
        Assert.AreEqual(ExpectedSecond, LibraryRandom.RandInt(100000), 'No automatic reset may interrupt the body sequence.');
    end;

    [TestDataSource(Codeunit::"Library Random Test Cases", 'Default')]
    procedure EachCaseStartsWithDefaultSeed(Context: Interface System.Test.ITestContext)
    var
        CaseValues: Codeunit "Library Random Test Cases";
        ExpectedFirst: Integer;
        ExpectedSecond: Integer;
    begin
        // [SCENARIO] Every provider invocation starts with the default sequence, including the first case.
        // [GIVEN] The provider has drawn a direct value followed by a library value.
        // [WHEN] The expected default sequence is reproduced in the body.
        Randomize(1);
        ExpectedFirst := Random(100000);
        ExpectedSecond := Random(100000);

        // [THEN] Both provider draws match without a second reset on first library use.
        Assert.AreEqual(ExpectedFirst, CaseValues.FirstValue(), 'Every case must reset before GetTestCase, including the first.');
        Assert.AreEqual(ExpectedSecond, CaseValues.SecondValue(), 'First library use in the provider must not reset again.');
        // [GIVEN] A nondefault seed is left for the next case boundary.
        LibraryRandom.SetSeed(8721);
    end;

    [TestDataSource(Codeunit::"Library Random Test Cases", 'Explicit')]
    procedure ExplicitProviderSeedIsPreserved(Context: Interface System.Test.ITestContext)
    var
        CaseValues: Codeunit "Library Random Test Cases";
        ExpectedFirst: Integer;
        ExpectedSecond: Integer;
        ActualNext: Integer;
    begin
        // [SCENARIO] A provider's explicit seed remains effective when its test body starts.
        // [GIVEN] The provider has selected seed 91 and drawn its first value.
        // [WHEN] The body draws the next library value.
        ActualNext := LibraryRandom.RandInt(100000);
        // [GIVEN] The expected first two values are reproduced independently.
        Randomize(91);
        ExpectedFirst := Random(100000);
        ExpectedSecond := Random(100000);

        // [THEN] Provider and body draws belong to the same explicit sequence.
        Assert.AreEqual(ExpectedFirst, CaseValues.FirstValue(), 'The provider must be able to choose its own seed.');
        Assert.AreEqual(ExpectedSecond, ActualNext, 'No reset may occur between GetTestCase and the test body.');
    end;
}
