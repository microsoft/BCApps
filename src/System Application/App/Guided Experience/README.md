# Guided Experience

## Early Access Preview videos

The EAP list's video link and Watch Video actions use the same video routing.
Direct HTTP(S) URLs whose path ends in `.mp4` (case-insensitive, with optional
query or fragment) open an in-application HTML5 player with playback controls.
YouTube links, GitHub blob pages, and other URLs continue to open externally.
The modal contains only the video and its standard playback controls. A concise
browser-open link appears only if playback fails.
Video files are streamed from their original URL, not bundled in the app.