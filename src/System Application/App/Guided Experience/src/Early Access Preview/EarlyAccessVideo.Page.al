// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace System.Environment.Configuration;

page 1471 "Early Access Video"
{
    PageType = Card;
    Caption = 'Feature video';
    Editable = false;
    Extensible = false;
    InherentEntitlements = X;
    InherentPermissions = X;

    layout
    {
        area(Content)
        {
            usercontrol(Player; EarlyAccessVideoPlayer)
            {
                ApplicationArea = All;

                trigger Ready()
                begin
                    CurrPage.Player.SetVideoUrl(VideoUrl);
                end;

                trigger PlaybackStateChanged(State: Text; ErrorCode: Integer)
                begin
                    case State of
                        'error', 'startup-error':
                            HasPlaybackError := true;
                        'loaded', 'playing':
                            begin
                                if not HasPlaybackError then
                                    exit;
                                HasPlaybackError := false;
                            end;
                        else
                            exit;
                    end;
                    CurrPage.Update(false);
                end;
            }
            group(PlaybackFailure)
            {
                ShowCaption = false;
                Visible = HasPlaybackError;

                field(VideoError; PlaybackFailedLbl)
                {
                    ApplicationArea = All;
                    Caption = 'Video unavailable';
                    ShowCaption = false;
                    ToolTip = 'Open the original video in your browser.';
                    MultiLine = true;
                    DrillDown = true;

                    trigger OnDrillDown()
                    begin
                        if VideoUrl <> '' then
                            Hyperlink(VideoUrl);
                    end;
                }
            }
        }
    }

    internal procedure SetUrl(NewVideoUrl: Text)
    begin
        VideoUrl := NewVideoUrl;
        HasPlaybackError := false;
    end;

    var
        VideoUrl: Text;
        HasPlaybackError: Boolean;
        PlaybackFailedLbl: Label 'The video could not be played here. Open it in your browser.';
}
