package com.example.music_app

import android.speech.RecognizerIntent
import android.Manifest
import android.content.Intent
import android.provider.OpenableColumns
import android.content.pm.ApplicationInfo
import android.content.pm.PackageManager
import android.os.Build
import android.os.Bundle
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import com.ryanheise.audioservice.AudioServiceActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : AudioServiceActivity() {
    companion object {
        private const val REQUEST_POST_NOTIFICATIONS = 1001
    }

    private var voiceReply: MethodChannel.Result? = null

    private var pendingAudio: MethodChannel.Result? = null

    private fun listAudio(result: MethodChannel.Result) {
        Thread {
            val rows = contentResolver.persistedUriPermissions.mapNotNull { grant ->
                if (!grant.isReadPermission) return@mapNotNull null
                try {
                    val uri = grant.uri
                    if (contentResolver.getType(uri)?.startsWith("audio/") != true) {
                        return@mapNotNull null
                    }
                    val name = contentResolver.query(uri,
                        arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)?.use {
                        if (it.moveToFirst()) it.getString(0) else null
                    } ?: "Local audio"
                    mapOf("name" to name, "uri" to uri.toString())
                } catch (_: Exception) { null }
            }
            runOnUiThread { result.success(rows) }
        }.start()
    }

    @Deprecated("Activity result bridge")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode == 8413) {
            val reply = voiceReply ?: return
            voiceReply = null
            val spoken = if (resultCode == RESULT_OK)
                data?.getStringArrayListExtra(RecognizerIntent.EXTRA_RESULTS)
                    ?.firstOrNull { it.isNotBlank() } else null
            reply.success(spoken)
            return
        }
        if (requestCode != 8412) {
            super.onActivityResult(requestCode, resultCode, data)
            return
        }
        val result = pendingAudio ?: return
        pendingAudio = null
        if (resultCode == RESULT_OK && data != null) {
            val clip = data.clipData
            val uris = if (clip == null) listOfNotNull(data.data)
                else (0 until clip.itemCount).mapNotNull { clip.getItemAt(it).uri }
            try {
                for (uri in uris) {
                    contentResolver.takePersistableUriPermission(
                        uri, Intent.FLAG_GRANT_READ_URI_PERMISSION)
                }
            } catch (_: SecurityException) {
                result.error("access", "Select a file with persistent read access", null)
                return
            }
        }
        listAudio(result)
    }

    private var newPipeBridge: NewPipeBridge? = null
    private var audioEffects: NewPipeAudioEffects? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        requestNotificationPermissionIfNeeded()
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger
        MethodChannel(messenger, "khayaal/storage").setMethodCallHandler { call, result ->
            if (call.method == "availableBytes") result.success(cacheDir.usableSpace)
            else result.notImplemented()
        }

        MethodChannel(messenger, "khayaal/voice").setMethodCallHandler { call, reply ->
            if (call.method != "listen") {
                reply.notImplemented()
            } else if (voiceReply != null) {
                reply.error("busy", "Already listening", null)
            } else {
                voiceReply = reply
                try {
                    val speech = Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH).apply {
                        putExtra(RecognizerIntent.EXTRA_LANGUAGE_MODEL,
                            RecognizerIntent.LANGUAGE_MODEL_FREE_FORM)
                        putExtra(RecognizerIntent.EXTRA_PROMPT, "Say a song or artist")
                        putExtra(RecognizerIntent.EXTRA_MAX_RESULTS, 1)
                    }
                    @Suppress("DEPRECATION")
                    startActivityForResult(speech, 8413)
                } catch (_: Exception) {
                    voiceReply = null
                    reply.error("unavailable", "Voice recognition unavailable", null)
                }
            }
        }

        MethodChannel(messenger, "velvet/local_audio").setMethodCallHandler { call, result ->
            when (call.method) {
                "list" -> listAudio(result)
                "pick" -> {
                    if (pendingAudio != null) {
                        result.error("busy", "Picker already open", null)
                    } else {
                        pendingAudio = result
                        try {
                            val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                                type = "audio/*"
                                addCategory(Intent.CATEGORY_OPENABLE)
                                putExtra(Intent.EXTRA_ALLOW_MULTIPLE, true)
                                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or
                                    Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION)
                            }
                            startActivityForResult(intent, 8412)
                        } catch (_: Exception) {
                            pendingAudio = null
                            result.error("picker", "Cannot open document picker", null)
                        }
                    }
                }
                else -> result.notImplemented()
            }
        }

        val isDebuggable =
            (applicationInfo.flags and ApplicationInfo.FLAG_DEBUGGABLE) != 0
        val bridge = NewPipeBridge(isDebuggable = isDebuggable)
        newPipeBridge = bridge
        MethodChannel(messenger, NewPipeBridge.CHANNEL_NAME)
            .setMethodCallHandler(bridge)

        val effects = NewPipeAudioEffects(applicationContext)
        audioEffects = effects
        MethodChannel(messenger, NewPipeAudioEffects.CHANNEL_NAME)
            .setMethodCallHandler(effects)
    }

    override fun onDestroy() {
        newPipeBridge?.dispose()
        newPipeBridge = null
        audioEffects?.dispose()
        audioEffects = null
        super.onDestroy()
    }

    private fun requestNotificationPermissionIfNeeded() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            val granted = ContextCompat.checkSelfPermission(
                this,
                Manifest.permission.POST_NOTIFICATIONS,
            ) == PackageManager.PERMISSION_GRANTED
            if (!granted) {
                ActivityCompat.requestPermissions(
                    this,
                    arrayOf(Manifest.permission.POST_NOTIFICATIONS),
                    REQUEST_POST_NOTIFICATIONS,
                )
            }
        }
    }
}
