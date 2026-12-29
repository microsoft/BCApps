// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Finance.VAT.Reporting;

using System.Utilities;

report 10034 "Create Transmission IRIS"
{
    ApplicationArea = BasicCA, BasicUS;
    ProcessingOnly = true;

    requestpage
    {
        SaveValues = true;

        layout
        {
            area(Content)
            {
                group(PeriodGroup)
                {
                    ShowCaption = false;
                    field(PeriodNoField; PeriodNo)
                    {
                        ApplicationArea = BasicCA, BasicUS;
                        Caption = 'Reporting Period';
                        ToolTip = 'Specifies the period for which the 1099 forms will be submitted.';
                        TableRelation = "IRS Reporting Period"."No.";

                        trigger OnValidate()
                        begin
                            ValidatePeriod(PeriodNo);
                        end;
                    }
                }
            }
        }
    }

    var
        PeriodNo: Text[4];
        FormBoxesNotReportedMsg: Text;
        FormBoxNotReported: Text;
        FormBoxNotReportedList: List of [Text];
        FormBoxesNotReportedTxt: Label 'The form box(es) below will not be reported to IRS. Do you want to continue?\';
        TransmissionExistsQst: Label 'A transmission for the period %1 already exists. Do you want to replace it?', Comment = '%1 - period year, e.g. 2024';
        PeriodNoErr: Label 'The period %1 was not found. Make sure it exists on the IRS Reporting Periods page.', Comment = '%1 - period year, e.g. 2024';
        TransmissionChangedErr: Label 'The transmission changed or no longer exists. Open the transmission again and retry the action.';

    trigger OnPostReport()
    var
        CurrReportingPeriod: Record "IRS Reporting Period";
        Transmission: Record "Transmission IRIS";
        DataCheckIRIS: Codeunit "Data Check IRIS";
        IRSFormsFacade: Codeunit "IRS Forms Facade";
        IRSReportingPeriod: Codeunit "IRS Reporting Period";
        ConfirmMgt: Codeunit "Confirm Management";
        PrevPeriodNo: Code[20];
        ReplacedTransmissions: Dictionary of [Guid, BigInteger];
    begin
        CurrReportingPeriod.Get(PeriodNo);
        PrevPeriodNo := IRSReportingPeriod.GetReportingPeriod(CalcDate('<-1Y>', CurrReportingPeriod."Ending Date"));
        if PrevPeriodNo <> '' then
            IRSReportingPeriod.UpdateDataForNewTaxYear(PrevPeriodNo, PeriodNo, true);

        Transmission.SetRange("Period No.", PeriodNo);
        OnPostReportOnBeforeTransmissionFindFirst(Transmission);
        if Transmission.FindSet() then begin
            repeat
                ReplacedTransmissions.Add(Transmission.SystemId, Transmission.SystemRowVersion);
            until Transmission.Next() = 0;
            if not ConfirmMgt.GetResponseOrDefault(StrSubstNo(TransmissionExistsQst, PeriodNo), false) then
                Error('');
        end;

        FormBoxNotReportedList := DataCheckIRIS.GetUnreportedFormBoxes(PeriodNo);
        if FormBoxNotReportedList.Count > 0 then begin
            FormBoxesNotReportedMsg := FormBoxesNotReportedTxt;
            foreach FormBoxNotReported in FormBoxNotReportedList do
                FormBoxesNotReportedMsg += '\' + FormBoxNotReported;
            if not ConfirmMgt.GetResponseOrDefault(FormBoxesNotReportedMsg, false) then
                Error('');
        end;

        IRSFormsFacade.CreateTransmission(Transmission, PeriodNo);
        DeleteReplacedTransmissions(ReplacedTransmissions);
    end;

    [CommitBehavior(CommitBehavior::Error)]
    local procedure DeleteReplacedTransmissions(ReplacedTransmissions: Dictionary of [Guid, BigInteger])
    var
        Transmission: Record "Transmission IRIS";
        TransmissionSystemId: Guid;
    begin
        Transmission.LockTable();
        foreach TransmissionSystemId in ReplacedTransmissions.Keys() do begin
            if not Transmission.GetBySystemId(TransmissionSystemId) then
                Error(TransmissionChangedErr);
            if Transmission.SystemRowVersion <> ReplacedTransmissions.Get(TransmissionSystemId) then
                Error(TransmissionChangedErr);
            Transmission.Delete(true);
        end;
    end;

    internal procedure SetPeriod(NewPeriodNo: Text[4])
    begin
        ValidatePeriod(NewPeriodNo);
        PeriodNo := NewPeriodNo;
    end;

    local procedure ValidatePeriod(NewPeriodNo: Text[4])
    var
        IRSReportingPeriod: Record "IRS Reporting Period";
    begin
        if not IRSReportingPeriod.Get(NewPeriodNo) then
            Error(PeriodNoErr, NewPeriodNo);
    end;

    [IntegrationEvent(false, false)]
    internal procedure OnPostReportOnBeforeTransmissionFindFirst(var Transmission: Record "Transmission IRIS")
    begin
    end;
}
