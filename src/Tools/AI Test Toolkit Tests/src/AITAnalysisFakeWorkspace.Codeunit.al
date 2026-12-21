// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace System.TestTools.AITestToolkit.Tests;

using System.TestTools.AITestToolkit;

codeunit 149061 "AIT Analysis Fake Workspace"
{
    EventSubscriberInstance = Manual;

    procedure SetResponse(Response: JsonObject)
    begin
        FakeResponse := Response.Clone().AsObject();
        FailWithoutMessage := false;
    end;

    procedure SetFailureWithoutMessage()
    begin
        FailWithoutMessage := true;
    end;

    procedure GetCallCount(): Integer
    begin
        exit(CallCount);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"AIT Turn Analysis Mgt.", OnExecuteWorkspace, '', false, false)]
    local procedure Execute(Request: JsonObject; var Response: JsonObject; var Handled: Boolean)
    begin
        CallCount += 1;
        if FailWithoutMessage then
            Error('');
        Response := FakeResponse.Clone().AsObject();
        Handled := true;
    end;

    var
        FakeResponse: JsonObject;
        FailWithoutMessage: Boolean;
        CallCount: Integer;
}
