// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace System.Security.AccessControl;
using System.Agents;

page 9887 "User by Security Group"
{
    Caption = 'User by Security Group';
    UsageCategory = Lists;
    ApplicationArea = All;
    SourceTable = "Security Group Member Buffer";
    DeleteAllowed = false;
    InsertAllowed = false;
    LinksAllowed = false;
    ModifyAllowed = false;
    PageType = List;
    AboutTitle = 'About User by Security Group';
    AboutText = 'Get an overview of how users are assigned to your security groups, a user can be a member of multiple security groups at the same time. This page is best viewed in analysis mode and comes with 3 pre-defined views, as well as the ability to add your own. Security group membership can be managed in the M365 admin centre or the Azure portal.';

    layout
    {
        area(content)
        {
            repeater(Users)
            {
                Editable = false;
                field("User Name"; Rec."User Name")
                {
                    ToolTip = 'Specifies the name of the user.';
                }
                field("User Full Name"; Rec."User Full Name")
                {
                    ToolTip = 'Specifies the full name of the user.';
                }
                field("Security Group Code"; Rec."Security Group Code")
                {
                    ToolTip = 'Specifies the security group code.';
                }
                field("Security Group Name"; Rec."Security Group Name")
                {
                    ToolTip = 'Specifies the security group name.';
                }
                field(IsSecurityGroupMember; 1)
                {
                    Caption = 'Is Security Group Member';
                    ToolTip = 'Specifies whether the user is a member of the security group.';
                }

            }
        }
    }

    actions
    {
        area(processing)
        {
            action(Refresh)
            {
                Caption = 'Refresh';
                ToolTip = 'Refresh the data on the page based on the current filters.';
                Image = Refresh;

                trigger OnAction()
                begin
                    LoadData();
                end;
            }

        }
        area(Promoted)
        {
            group(Category_Process)
            {
                actionref(Refresh_Promoted; Refresh) { }
            }
        }
    }
    analysisviews
    {
        analysisview(UserBySecurityGroup)
        {
            DefinitionFile = 'System/SecurityGroups/UserBySecurityGroup.analysis.json';
        }
        analysisview(SecurityGroupByUser)
        {
            DefinitionFile = 'System/SecurityGroups/SecurityGroupByUser.analysis.json';
        }
        analysisview(UserNameBySecurityGroupName)
        {
            DefinitionFile = 'System/SecurityGroups/UserNameBySecurityGroupName.analysis.json';
        }
    }

    trigger OnOpenPage()
    var
        AgentUtilities: Codeunit "Agent Utilities";
    begin
        AgentUtilities.BlockPageFromBeingOpenedByAgent();
        LoadData();
    end;

    local procedure LoadData()
    var
        SecurityGroup: Codeunit "Security Group";
    begin
        SecurityGroup.GetMembers(Rec);
    end;
}