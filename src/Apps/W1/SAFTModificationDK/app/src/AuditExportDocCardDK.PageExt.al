// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Finance.AuditFileExport;

pageextension 13689 "Audit Export Doc. Card DK" extends "Audit File Export Doc. Card"
{
    layout
    {
        addafter(EndingDate)
        {
            field("SAF-T Version DK"; Rec."SAF-T Version DK")
            {
                ApplicationArea = Basic, Suite;
                Editable = SAFTVersionEditable;
                ToolTip = 'Specifies the version of the SAF-T format that is used for the export. SAF-T 2.1 is mandatory for fiscal years that start on or after January 1, 2027. For earlier fiscal years, SAF-T 2.1 can be used voluntarily.';
                Visible = SAFTModificationDK;

                trigger OnValidate()
                begin
                    ShownSAFTVersion := Rec."SAF-T Version DK";
                end;
            }
        }
        modify(GLAccountMappingCode)
        {
            trigger OnAfterValidate()
            begin
                // The mapping code sets the starting date, which can change the version
                NotifyIfSAFTVersionChanged();
            end;
        }
        modify(StartingDate)
        {
            trigger OnAfterValidate()
            begin
                // The version is changed by the validation of the starting date in the table
                NotifyIfSAFTVersionChanged();
            end;
        }
    }

    trigger OnOpenPage()
    begin
        SAFTModificationDK := IsSAFTModificationDK();
    end;

    trigger OnNewRecord(BelowxRec: Boolean)
    begin
        ShownSAFTVersion := Rec."SAF-T Version DK";
    end;

    trigger OnAfterGetCurrRecord()
    begin
        SAFTVersionEditable := Rec.Status <> Rec.Status::"In Progress";
        ShownSAFTVersion := Rec."SAF-T Version DK";
    end;

    var
        ShownSAFTVersion: Enum "SAF-T Version DK";
        SAFTModificationDK: Boolean;
        SAFTVersionEditable: Boolean;
        SAFTVersion21RequiredMsg: Label 'The SAF-T version was changed to %1 because it is mandatory for fiscal years that start on or after %2.', Comment = '%1 - SAF-T version, %2 - date';
        SAFTVersionDefaultMsg: Label 'The SAF-T version was changed to %1, the default version in the Audit File Export Setup, because SAF-T 2.1 is not mandatory for the export period.', Comment = '%1 - SAF-T version';

    local procedure NotifyIfSAFTVersionChanged()
    begin
        if SAFTModificationDK and (Rec."SAF-T Version DK" <> ShownSAFTVersion) then
            SendSAFTVersionChangedNotification();
        ShownSAFTVersion := Rec."SAF-T Version DK";
    end;

    local procedure SendSAFTVersionChangedNotification()
    var
        SAFTVersionNotification: Notification;
    begin
        SAFTVersionNotification.Id := GetSAFTVersionChangedNotificationId();
        SAFTVersionNotification.Recall();
        if Rec."SAF-T Version DK" = Rec."SAF-T Version DK"::"SAF-T 2.1" then
            SAFTVersionNotification.Message(StrSubstNo(SAFTVersion21RequiredMsg, Rec."SAF-T Version DK", Rec.GetSAFTVersion21StartingDateDK()))
        else
            SAFTVersionNotification.Message(StrSubstNo(SAFTVersionDefaultMsg, Rec."SAF-T Version DK"));
        SAFTVersionNotification.Scope := NotificationScope::LocalScope;
        SAFTVersionNotification.Send();
    end;

    local procedure GetSAFTVersionChangedNotificationId(): Guid
    begin
        exit('6f3d2a8e-4b1c-4e7a-9d52-8c0b7e1f2a34');
    end;

    local procedure IsSAFTModificationDK(): Boolean
    var
        AuditFileExportSetup: Record "Audit File Export Setup";
    begin
        if not AuditFileExportSetup.Get() then
            exit(false);
        exit(
            (AuditFileExportSetup."Audit File Export Format" = Enum::"Audit File Export Format"::SAFT) and
            (AuditFileExportSetup."SAF-T Modification" = Enum::"SAF-T Modification"::DK));
    end;
}
