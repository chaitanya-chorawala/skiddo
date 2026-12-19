# Media3 / ExoPlayer reflection & audio_service keep rules for Phase 0.5a R8 release testing.
-keep class androidx.media3.** { *; }
-keep interface androidx.media3.** { *; }
-keep class com.ryanheise.audioservice.** { *; }
-keep class com.ryanheise.just_audio.** { *; }
-keep class com.ryanheise.audio_session.** { *; }
-keep class android.media.AudioTrack { *; }
-dontwarn com.google.errorprone.annotations.**
