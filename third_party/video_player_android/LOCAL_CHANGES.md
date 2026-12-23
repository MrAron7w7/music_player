# Android background video

Based on Flutter's video_player_android 2.13.0. The upstream license is in LICENSE.

When mixWithOthers is enabled, the Android player disables audio tracks before
preparing the media. Audio attributes are also configured before preparation.
This app uses that mode for decorative motion artwork so its music player
remains the sole owner of audio focus.

Keep this change when updating the upstream package, or replace it with an
upstream equivalent that guarantees video-only playback.
