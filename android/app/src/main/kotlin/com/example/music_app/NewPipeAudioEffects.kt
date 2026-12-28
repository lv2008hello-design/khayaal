package com.example.music_app

import android.content.Context
import android.content.Intent
import android.media.AudioManager
import android.media.audiofx.AudioEffect
import androidx.core.content.ContextCompat
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * Adapted from NewPipe's `AudioReactor.java`
 * (`D:\newpipe\NewPipe-dev\app\src\main\java\org\schabi\newpipe\player\helper\AudioReactor.java`).
 *
 * Bridges Velvet's Media3 (`just_audio`) Android audio session ID with system
 * equalizer / audio-effect apps via `ACTION_OPEN_AUDIO_EFFECT_CONTROL_SESSION`
 * and `ACTION_CLOSE_AUDIO_EFFECT_CONTROL_SESSION`.
 */
class NewPipeAudioEffects(private val appContext: Context) : MethodChannel.MethodCallHandler {
    companion object {
        const val CHANNEL_NAME = "com.example.music_app/audio_effects"
        private const val STREAM_TYPE = AudioManager.STREAM_MUSIC
    }

    private val audioManager: AudioManager? =
        ContextCompat.getSystemService(appContext, AudioManager::class.java)
    private var activeSessionId: Int? = null

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "openSession" -> {
                val sessionId = call.argument<Int>("sessionId")
                if (sessionId == null || sessionId <= 0) {
                    result.success(false)
                    return
                }
                if (activeSessionId != null && activeSessionId != sessionId) {
                    notifyAudioSessionUpdate(false, activeSessionId!!)
                }
                activeSessionId = sessionId
                notifyAudioSessionUpdate(true, sessionId)
                result.success(true)
            }
            "closeSession" -> {
                val sessionId = call.argument<Int>("sessionId") ?: activeSessionId
                if (sessionId != null && sessionId > 0) {
                    notifyAudioSessionUpdate(false, sessionId)
                }
                if (sessionId == activeSessionId) {
                    activeSessionId = null
                }
                result.success(true)
            }
            "getStreamVolume" -> {
                val mgr = audioManager
                val current = mgr?.getStreamVolume(STREAM_TYPE) ?: 0
                val max = mgr?.getStreamMaxVolume(STREAM_TYPE) ?: 15
                result.success(mapOf("volume" to current, "maxVolume" to max))
            }
            else -> result.notImplemented()
        }
    }

    private fun notifyAudioSessionUpdate(active: Boolean, audioSessionId: Int) {
        val intent = Intent(
            if (active) {
                AudioEffect.ACTION_OPEN_AUDIO_EFFECT_CONTROL_SESSION
            } else {
                AudioEffect.ACTION_CLOSE_AUDIO_EFFECT_CONTROL_SESSION
            }
        ).apply {
            putExtra(AudioEffect.EXTRA_AUDIO_SESSION, audioSessionId)
            putExtra(AudioEffect.EXTRA_PACKAGE_NAME, appContext.packageName)
        }
        appContext.sendBroadcast(intent)
    }

    fun dispose() {
        activeSessionId?.let { notifyAudioSessionUpdate(false, it) }
        activeSessionId = null
    }
}
