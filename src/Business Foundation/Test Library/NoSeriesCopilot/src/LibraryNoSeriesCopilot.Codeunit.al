// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Foundation.NoSeries.Test;

using Microsoft.Foundation.NoSeries;
using System.AI;

codeunit 134520 "Library - No. Series Copilot"
{
    procedure Generate(var NoSeriesGeneration: Record "No. Series Generation"; var NoSeriesGenerationDetail: Record "No. Series Generation Detail"; InputText: Text)
    var 
        NoSeriesCopilotImpl: Codeunit "No. Series Copilot Impl.";
    begin
        NoSeriesCopilotImpl.Generate(NoSeriesGeneration, NoSeriesGenerationDetail, InputText);
    end;

    procedure ReviewToolCompletion(AOAIChatMessages: Codeunit "AOAI Chat Messages"; InitialMessageCount: Integer; ExpectedNoSeriesCount: Integer): Boolean
    var
        NoSeriesCopilotImpl: Codeunit "No. Series Copilot Impl.";
    begin
        exit(NoSeriesCopilotImpl.ReviewToolCompletion(AOAIChatMessages, InitialMessageCount, AOAIChatMessages.GetLastMessage(), AOAIChatMessages.GetLastName(), ExpectedNoSeriesCount));
    end;
}
