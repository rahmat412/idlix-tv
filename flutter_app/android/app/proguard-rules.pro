# VolumeBoost.kt looks these up by name.
-keepclassmembers class io.flutter.plugins.videoplayer.VideoPlayerPlugin {
    private android.util.LongSparseArray videoPlayers;
}
-keep class io.flutter.plugins.videoplayer.VideoPlayer {
    public androidx.media3.exoplayer.ExoPlayer getExoPlayer();
}
-keep interface androidx.media3.exoplayer.ExoPlayer {
    public int getAudioSessionId();
}
