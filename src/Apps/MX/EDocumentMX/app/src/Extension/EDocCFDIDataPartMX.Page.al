// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.EServices.EDocument.Interfactura;

using Microsoft.eServices.EDocument;

page 3377 "EDoc CFDI Data Part MX"
{
    Caption = 'CFDI';
    PageType = CardPart;
    SourceTable = "E-Document";
    Editable = false;

    layout
    {
        area(Content)
        {
            group(CFDIGeneral)
            {
                ShowCaption = false;

                field("CFDI Export Code"; Rec."CFDI Export Code")
                {
                    ApplicationArea = All;
                    ToolTip = 'Specifies the SAT export code (Exportacion) sent in the CFDI.';
                }
                field("CFDI Exchange Rate USD"; Rec."CFDI Exchange Rate USD")
                {
                    ApplicationArea = All;
                    ToolTip = 'Specifies the USD exchange rate (TipoCambioUSD) sent in the foreign trade complement.';
                }
                field("CFDI Foreign Trade"; Rec."CFDI Foreign Trade")
                {
                    ApplicationArea = All;
                    ToolTip = 'Specifies whether the CFDI includes the foreign trade complement (Comercio Exterior).';
                }
                field("CFDI SAT Address ID"; Rec."CFDI SAT Address ID")
                {
                    ApplicationArea = All;
                    ToolTip = 'Specifies the SAT address of the receiver used in the foreign trade complement.';
                }
                field("CFDI Intl. Trade Term"; Rec."CFDI Intl. Trade Term")
                {
                    ApplicationArea = All;
                    ToolTip = 'Specifies the international trade term (Incoterm) sent in the foreign trade complement.';
                }
                field("CFDI Cert. of Origin No."; Rec."CFDI Cert. of Origin No.")
                {
                    ApplicationArea = All;
                    ToolTip = 'Specifies the certificate of origin number (NumCertificadoOrigen) sent in the foreign trade complement.';
                }
            }
            group(CFDICartaPorte)
            {
                ShowCaption = false;
                Visible = CartaPorteVisible;

                field("CFDI Transport Type"; Rec."CFDI Transport Type")
                {
                    ApplicationArea = All;
                    ToolTip = 'Specifies the mode of transport for the Carta Porte complement (ViaEntradaSalida). Defaults to 01 if left blank.';
                }
                field(TransportOperators; TransportOperatorCount)
                {
                    ApplicationArea = All;
                    Caption = 'Transport Operators';
                    ToolTip = 'Specifies the operators of the vehicle that transports the goods.';

                    trigger OnDrillDown()
                    var
                        EDocCFDIDataMX: Codeunit "EDoc CFDI Data MX";
                    begin
                        EDocCFDIDataMX.OpenTransportOperators(Rec);
                        TransportOperatorCount := EDocCFDIDataMX.CountTransportOperators(Rec);
                    end;
                }
                field("CFDI Transit-from Date/Time"; Rec."CFDI Transit-from Date/Time")
                {
                    ApplicationArea = All;
                    ToolTip = 'Specifies when the goods leave the origin location.';
                }
                field("CFDI Transit Hours"; Rec."CFDI Transit Hours")
                {
                    ApplicationArea = All;
                    ToolTip = 'Specifies the estimated transit time in hours.';
                }
                field("CFDI Transit Distance"; Rec."CFDI Transit Distance")
                {
                    ApplicationArea = All;
                    ToolTip = 'Specifies the distance traveled in kilometers.';
                }
                field("CFDI Vehicle Code"; Rec."CFDI Vehicle Code")
                {
                    ApplicationArea = All;
                    ToolTip = 'Specifies the vehicle that transports the goods.';
                }
                field("CFDI Trailer 1"; Rec."CFDI Trailer 1")
                {
                    ApplicationArea = All;
                    ToolTip = 'Specifies the first trailer used to transport the goods.';
                }
                field("CFDI Trailer 2"; Rec."CFDI Trailer 2")
                {
                    ApplicationArea = All;
                    ToolTip = 'Specifies the second trailer used to transport the goods.';
                }
                field("CFDI Customs Regime"; Rec."CFDI Customs Regime")
                {
                    ApplicationArea = All;
                    ToolTip = 'Specifies the SAT customs regime (RegimenAduanero) for foreign trade shipments.';
                }
                field("CFDI Transfer Reason"; Rec."CFDI Transfer Reason")
                {
                    ApplicationArea = All;
                    ToolTip = 'Specifies the SAT transfer reason (MotivoTraslado) for foreign trade shipments.';
                }
                field("CFDI SAT ISTMO"; Rec."CFDI SAT ISTMO")
                {
                    ApplicationArea = All;
                    ToolTip = 'Specifies whether the shipment is within the Istmo de Tehuantepec development zone (RegistroISTMO).';
                }
                field("CFDI ISTMO Polo Origen"; Rec."CFDI ISTMO Polo Origen")
                {
                    ApplicationArea = All;
                    ToolTip = 'Specifies the origin pole within the Istmo de Tehuantepec development zone (UbicacionPoloOrigen).';
                }
                field("CFDI ISTMO Polo Destino"; Rec."CFDI ISTMO Polo Destino")
                {
                    ApplicationArea = All;
                    ToolTip = 'Specifies the destination pole within the Istmo de Tehuantepec development zone (UbicacionPoloDestino).';
                }
                field("CFDI Insurer Name"; Rec."CFDI Insurer Name")
                {
                    ApplicationArea = All;
                    ToolTip = 'Specifies the insurer that covers the civil liability of the vehicle.';
                }
                field("CFDI Insurer Policy Number"; Rec."CFDI Insurer Policy Number")
                {
                    ApplicationArea = All;
                    ToolTip = 'Specifies the civil liability insurance policy number.';
                }
                field("CFDI Medical Insurer Name"; Rec."CFDI Medical Insurer Name")
                {
                    ApplicationArea = All;
                    ToolTip = 'Specifies the insurer that covers environmental damage for hazardous materials.';
                }
                field("CFDI Medical Ins. Policy No."; Rec."CFDI Medical Ins. Policy No.")
                {
                    ApplicationArea = All;
                    ToolTip = 'Specifies the environmental damage insurance policy number.';
                }
                field("CFDI Weight Unit Of Measure"; Rec."CFDI Weight Unit Of Measure")
                {
                    ApplicationArea = All;
                    ToolTip = 'Specifies the SAT unit of measure for the gross weight (UnidadPeso).';
                }
            }
        }
    }

    trigger OnAfterGetRecord()
    var
        EDocCFDIDataMX: Codeunit "EDoc CFDI Data MX";
    begin
        CartaPorteVisible := EDocCFDIDataMX.IsCartaPorte(Rec);
        TransportOperatorCount := 0;
        if CartaPorteVisible then
            TransportOperatorCount := EDocCFDIDataMX.CountTransportOperators(Rec);
    end;

    var
        TransportOperatorCount: Integer;
        CartaPorteVisible: Boolean;
}
