// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace System.Environment.Configuration;

controladdin EarlyAccessVideoPlayer
{
    RequestedHeight = 480;
    MinimumHeight = 180;
    HorizontalStretch = true;
    VerticalStretch = true;
    Scripts = '*EarlyAccessVideoPlayer.js';
    StartupScript = 'VideoPlayerStartup.js';

    event Ready();

    event PlaybackStateChanged(State: Text; ErrorCode: Integer);

    procedure SetVideoUrl(Url: Text);
}
