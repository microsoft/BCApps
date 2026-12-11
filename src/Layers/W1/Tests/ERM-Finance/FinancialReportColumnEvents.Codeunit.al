codeunit 134937 "Financial Report Column Events"
{
    EventSubscriberInstance = Manual;

    var
        ObservedColumnLayoutName: Code[10];
        FirstColumnValue: Decimal;
        SecondColumnValue: Decimal;

    procedure SetColumnAdjustments(ColumnLayoutName: Code[10]; NewFirstColumnValue: Decimal; NewSecondColumnValue: Decimal)
    begin
        ObservedColumnLayoutName := ColumnLayoutName;
        FirstColumnValue := NewFirstColumnValue;
        SecondColumnValue := NewSecondColumnValue;
    end;

    [EventSubscriber(ObjectType::Page, Page::"Acc. Schedule Overview", 'OnOnAfterGetRecordOnAfterAssignColumnValue', '', false, false)]
    local procedure AdjustEarlierColumnAfterLaterColumn(var ColumnValues: array[15] of Decimal; var ColumnNo: Integer; var ColumnOffset: Integer; var TempColumnLayout: Record "Column Layout" temporary; var UseAmtsInAddCurr: Boolean)
    begin
        if (TempColumnLayout."Column Layout Name" <> ObservedColumnLayoutName) or (ColumnNo - ColumnOffset <> 2) then
            exit;

        ColumnValues[1] := FirstColumnValue;
        ColumnValues[2] := SecondColumnValue;
    end;
}
