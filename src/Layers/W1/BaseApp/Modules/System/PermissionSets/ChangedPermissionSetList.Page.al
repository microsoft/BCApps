namespace System.Security.AccessControl;

page 9846 "Changed Permission Set List"
{
    Caption = 'Changed Permission Set List';
    DeleteAllowed = false;
    InsertAllowed = false;
    ModifyAllowed = false;
    PageType = List;
    Permissions = TableData "Permission Set Link" = r;
    SourceTable = "Permission Set Link";

    layout
    {
        area(content)
        {
            repeater(Group)
            {
                field("Permission Set ID"; Rec."Permission Set ID")
                {
                    ApplicationArea = Basic, Suite;
                    Caption = 'Permission Set';
                }
                field("Linked Permission Set ID"; Rec."Linked Permission Set ID")
                {
                    ApplicationArea = Basic, Suite;
                    Caption = 'Copied Permission Set';
                }
            }
        }
    }

    actions
    {
        area(processing)
        {
            action(AboutPermissionSet)
            {
                ApplicationArea = All;
                Caption = 'About this permission set';
                Enabled = Rec."Permission Set ID" <> '';
                Image = Info;
                Scope = Repeater;
                ToolTip = 'View additional information about the source permission set. Select the app if more than one permission set has this ID.';

                trigger OnAction()
                var
                    AggregatePermissionSet: Record "Aggregate Permission Set";
                begin
                    ShowPermissionSetAbout(AggregatePermissionSet.Scope::System, Rec."Permission Set ID");
                end;
            }
            action(AboutCopiedPermissionSet)
            {
                ApplicationArea = All;
                Caption = 'About copied permission set';
                Enabled = Rec."Linked Permission Set ID" <> '';
                Image = Info;
                Scope = Repeater;
                ToolTip = 'View additional information about the copied permission set. Select the app if more than one permission set has this ID.';

                trigger OnAction()
                var
                    AggregatePermissionSet: Record "Aggregate Permission Set";
                begin
                    ShowPermissionSetAbout(AggregatePermissionSet.Scope::Tenant, Rec."Linked Permission Set ID");
                end;
            }
        }
    }

    var
        PermissionSetUnavailableErr: Label 'This permission set is no longer available. Refresh the Permission Sets page and try again.';

    local procedure ShowPermissionSetAbout(PermissionScope: Option System,Tenant; RoleId: Code[20])
    var
        AggregatePermissionSet: Record "Aggregate Permission Set";
        PermissionSetAbout: Codeunit "Permission Set About";
        LookupPermissionSet: Page "Lookup Permission Set";
    begin
        AggregatePermissionSet.SetRange(Scope, PermissionScope);
        AggregatePermissionSet.SetRange("Role ID", RoleId);
        case AggregatePermissionSet.Count() of
            0:
                Error(PermissionSetUnavailableErr);
            1:
                AggregatePermissionSet.FindFirst();
            else begin
                LookupPermissionSet.SetTableView(AggregatePermissionSet);
                LookupPermissionSet.LookupMode(true);
                if LookupPermissionSet.RunModal() <> Action::LookupOK then
                    exit;
                LookupPermissionSet.GetRecord(AggregatePermissionSet);
                AggregatePermissionSet.TestField(Scope, PermissionScope);
                AggregatePermissionSet.TestField("Role ID", RoleId);
            end;
        end;
        PermissionSetAbout.Show(AggregatePermissionSet.Scope, AggregatePermissionSet."App ID", AggregatePermissionSet."Role ID");
    end;
}

