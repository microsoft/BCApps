// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.

"use strict";

try {
    window.InitializeVideoPlayer();
    Microsoft.Dynamics.NAV.InvokeExtensibilityMethod("Ready", []);
} catch (error) {
    console.error("The video control could not start.", error);
    Microsoft.Dynamics.NAV.InvokeExtensibilityMethod("PlaybackStateChanged", ["startup-error", 0]);
}
