// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.

(function () {
    "use strict";

    let activeVideo;

    function reportState(video, state, errorCode = 0) {
        if (video === activeVideo) {
            Microsoft.Dynamics.NAV.InvokeExtensibilityMethod("PlaybackStateChanged", [state, errorCode]);
        }
    }

    function createVideo() {
        const container = document.getElementById("controlAddIn");
        if (activeVideo) {
            activeVideo.pause();
        }
        const video = document.createElement("video");
        activeVideo = video;
        video.controls = true;
        video.playsInline = true;
        video.preload = "metadata";
        video.style.width = "100%";
        video.style.height = "100%";
        video.style.background = "black";
        container.style.minHeight = "180px";
        container.style.height = "100%";
        container.style.background = "black";
        video.addEventListener("loadeddata", () => reportState(video, "loaded"));
        video.addEventListener("playing", () => reportState(video, "playing"));
        video.addEventListener("pause", () => reportState(video, "paused"));
        video.addEventListener("ended", () => reportState(video, "ended"));
        video.addEventListener("error", () => reportState(video, "error", video.error ? video.error.code : 4));
        container.replaceChildren(video);
        return video;
    }

    // BC resolves AL-to-JavaScript procedures on window, not in startup's local scope.
    window.InitializeVideoPlayer = function () {
        createVideo();
    };

    window.SetVideoUrl = function (url) {
        const video = createVideo();
        reportState(video, "loading");
        const source = document.createElement("source");
        source.src = url;
        // Raw file hosts can serve MP4 as application/octet-stream.
        source.type = "video/mp4";
        source.addEventListener("error", () => reportState(video, "error", video.error ? video.error.code : 4));
        video.appendChild(source);
        video.load();
    };
}());
