// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Agent.PayablesAgent;

using System.IO;
using System.Utilities;

/// <summary>Factbox of a variant: a preview of the first page of its document, and its scenario's expected behavior.</summary>
page 133303 "PADev Variant FactBox"
{
    Caption = 'Scenario';
    PageType = CardPart;
    Editable = false;
    LinksAllowed = false;
    Extensible = false;

    layout
    {
        area(Content)
        {
            field(Picture; TempMediaRepository.Image)
            {
                ApplicationArea = All;
                ShowCaption = false;
                ExtendedDatatype = Document;
                ToolTip = 'Specifies a preview of the first page of the document that is sent to the Payables Agent.';
            }
            group(Expected)
            {
                Caption = 'Expected behavior';

                field(ExpectedBehavior; ExpectedBehavior)
                {
                    ApplicationArea = All;
                    MultiLine = true;
                    ShowCaption = false;
                    ToolTip = 'Specifies what the agent is expected to do in this scenario, in general terms.';
                }
            }
        }
    }

    var
        TempMediaRepository: Record "Media Repository" temporary;
        ShownScenario: Enum "PADev Scenario";
        ShownVariant: Code[20];
        HasShown: Boolean;
        ExpectedBehavior: Text;
        PreviewDescriptionLbl: Label 'PDF preview', Locked = true;

    internal procedure SetVariant(ScenarioVariant: Record "PADev Scenario Variant" temporary)
    begin
        ExpectedBehavior := ScenarioVariant."Expected Behavior";
        if HasShown and (ScenarioVariant.Scenario = ShownScenario) and (ScenarioVariant."Code" = ShownVariant) then
            exit;
        HasShown := true;
        ShownScenario := ScenarioVariant.Scenario;
        ShownVariant := ScenarioVariant."Code";
        Clear(TempMediaRepository);
        LoadFirstPage(ScenarioVariant);
        CurrPage.Update(false);
    end;

    local procedure LoadFirstPage(ScenarioVariant: Record "PADev Scenario Variant" temporary)
    var
        Runner: Codeunit "PADev Scenario Runner";
        PdfDocument: Codeunit "PDF Document";
        ImageBlob: Codeunit "Temp Blob";
        PdfStream: InStream;
        ImageStream: InStream;
    begin
        if not Runner.HasPdf(ScenarioVariant) then
            exit; // no preview; Run and View PDF say what is missing
        Runner.GetPdf(ScenarioVariant, PdfStream);
        if not PdfDocument.Load(PdfStream) then
            exit;
        ImageBlob.CreateInStream(ImageStream);
        if PdfDocument.ConvertPdfToImage(ImageStream, "Image Format"::Png, 1) then
            TempMediaRepository.Image.ImportStream(ImageStream, PreviewDescriptionLbl, 'image/png');
    end;
}
