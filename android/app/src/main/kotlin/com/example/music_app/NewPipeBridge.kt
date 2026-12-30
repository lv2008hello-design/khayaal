package com.example.music_app

import android.os.Handler
import android.os.Looper
import android.util.Log
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import org.schabi.newpipe.extractor.Image
import org.schabi.newpipe.extractor.InfoItem
import org.schabi.newpipe.extractor.MediaFormat
import org.schabi.newpipe.extractor.NewPipe
import org.schabi.newpipe.extractor.ServiceList
import org.schabi.newpipe.extractor.exceptions.AccountTerminatedException
import org.schabi.newpipe.extractor.exceptions.AgeRestrictedContentException
import org.schabi.newpipe.extractor.exceptions.ContentNotAvailableException
import org.schabi.newpipe.extractor.exceptions.ContentNotSupportedException
import org.schabi.newpipe.extractor.exceptions.ExtractionException
import org.schabi.newpipe.extractor.exceptions.GeographicRestrictionException
import org.schabi.newpipe.extractor.exceptions.HttpResponseException
import org.schabi.newpipe.extractor.exceptions.PaidContentException
import org.schabi.newpipe.extractor.exceptions.PrivateContentException
import org.schabi.newpipe.extractor.exceptions.ReCaptchaException
import org.schabi.newpipe.extractor.exceptions.SignInConfirmNotBotException
import org.schabi.newpipe.extractor.exceptions.UnsupportedContentInCountryException
import org.schabi.newpipe.extractor.exceptions.YoutubeMusicPremiumContentException
import org.schabi.newpipe.extractor.localization.Localization
import org.schabi.newpipe.extractor.services.youtube.ItagItem
import org.schabi.newpipe.extractor.stream.AudioStream
import org.schabi.newpipe.extractor.stream.AudioTrackType
import org.schabi.newpipe.extractor.stream.DeliveryMethod
import org.schabi.newpipe.extractor.stream.StreamInfo
import org.schabi.newpipe.extractor.stream.StreamInfoItem
import org.schabi.newpipe.extractor.stream.StreamType
import java.io.IOException
import java.net.ConnectException
import java.net.NoRouteToHostException
import java.net.URI
import java.net.URLDecoder
import java.net.UnknownHostException
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicBoolean

/**
 * Native Android bridge exposing NewPipeExtractor v0.27.1 for YouTube
 * search, channel browsing, and strict AUDIO-ONLY stream resolution.
 *
 * Playback URLs are taken ONLY from [StreamInfo.getAudioStreams].
 * Video streams, video-only streams, HLS manifests, and DASH manifests are
 * never accessed or returned under any circumstance.
 * Audio stream URLs are never cached or persisted.
 */
class NewPipeBridge(
    private val isDebuggable: Boolean = false,
) : MethodChannel.MethodCallHandler {
    companion object {
        const val CHANNEL_NAME = "com.example.music_app/newpipe"
        private const val LOG_TAG = "VelvetAudio"
        private const val TOP_RESULT_LIMIT = 7

        private val SUPPORTED_AUDIO_FORMATS = setOf(
            MediaFormat.M4A,
            MediaFormat.WEBMA_OPUS,
            MediaFormat.WEBMA,
            MediaFormat.OPUS,
            MediaFormat.OGG,
            MediaFormat.MP3,
            MediaFormat.FLAC,
            MediaFormat.WAV,
            MediaFormat.ALAC,
            MediaFormat.MP2,
            MediaFormat.AIFF,
            MediaFormat.AIF,
        )

        private val DOWNLOAD_AUDIO_FORMATS = setOf(
            MediaFormat.M4A,
            MediaFormat.WEBMA_OPUS,
            MediaFormat.WEBMA,
        )

        /**
         * Strictly selects the best direct, progressive HTTP audio-only stream
         * from [audioStreams]. Prefers M4A, then other supported audio formats,
         * highest bitrate first.
         *
         * Returns `null` if no stream passes every audio-only check.
         */
        fun selectBestAudioStream(
            audioStreams: List<AudioStream>,
            downloadOnly: Boolean = false,
        ): SelectedAudioStream? {
            val allowedFormats = if (downloadOnly) DOWNLOAD_AUDIO_FORMATS else SUPPORTED_AUDIO_FORMATS
            val valid = audioStreams.mapNotNull { candidate ->
                validateAudioStream(candidate, allowedFormats)
            }
            if (valid.isEmpty()) return null

            return valid.sortedWith(
                compareBy<SelectedAudioStream> { it.formatRank }
                    .thenBy { it.trackTypeRank }
                    .thenByDescending { it.sortBitrate }
                    .thenBy { if (it.isDrc) 1 else 0 },
            ).first()
        }

        private fun validateAudioStream(
            stream: AudioStream,
            allowedFormats: Set<MediaFormat> = SUPPORTED_AUDIO_FORMATS,
        ): SelectedAudioStream? {
            // 1. Must be a direct URL (not a manifest or inline payload).
            if (!stream.isUrl) return null

            // 2. Must use progressive HTTP delivery (reject HLS, DASH, SS, TORRENT).
            if (stream.deliveryMethod != DeliveryMethod.PROGRESSIVE_HTTP) return null

            // 3. If YouTube itag metadata is present, it must explicitly be AUDIO.
            val itagItem = stream.itagItem
            if (itagItem != null && itagItem.itagType != ItagItem.ItagType.AUDIO) {
                return null
            }

            // 4. Must have a supported audio format and an audio/* MIME type.
            val format = stream.format ?: return null
            if (format !in allowedFormats) return null

            val mimeType = format.mimeType?.trim()?.lowercase() ?: return null
            if (!mimeType.startsWith("audio/")) return null

            // 5. Must have a valid HTTPS direct URL (no HLS/DASH manifest paths).
            val rawUrl = (stream.url ?: stream.content ?: "").trim()
            if (rawUrl.isEmpty()) return null
            val uri = try {
                URI(rawUrl)
            } catch (_: Exception) {
                return null
            }
            val scheme = uri.scheme?.lowercase() ?: return null
            if (scheme != "https") return null
            if (uri.host.isNullOrBlank()) return null

            val lowerPath = (uri.path ?: "").lowercase()
            if (lowerPath.endsWith(".m3u8") || lowerPath.endsWith(".mpd")) {
                return null
            }

            // 6. If URL carries a "mime" query parameter, it must start with "audio".
            if (!hasValidMimeQueryParam(uri.rawQuery)) return null

            val formatRank = if (format == MediaFormat.M4A) 0 else 1
            val trackTypeRank = when (stream.audioTrackType) {
                AudioTrackType.ORIGINAL -> 0
                null -> 1
                else -> 2
            }
            val avgKbps = stream.averageBitrate.takeIf { it > 0 }
            val bps = stream.bitrate.takeIf { it > 0 }
            val bitrateKbps = avgKbps ?: bps?.let { it / 1000 } ?: 0
            val sortBitrate = bps ?: (avgKbps?.times(1000) ?: 0)
            val isDrc = itagItem?.isDrc == true

            return SelectedAudioStream(
                url = rawUrl,
                mimeType = mimeType,
                format = format.name.uppercase(),
                bitrate = bitrateKbps,
                itag = stream.itag,
                formatRank = formatRank,
                trackTypeRank = trackTypeRank,
                sortBitrate = sortBitrate,
                isDrc = isDrc,
            )
        }

        private fun hasValidMimeQueryParam(rawQuery: String?): Boolean {
            if (rawQuery.isNullOrBlank()) return true
            val pairs = rawQuery.split('&')
            for (pair in pairs) {
                if (pair.isEmpty()) continue
                val eqIndex = pair.indexOf('=')
                if (eqIndex <= 0) continue
                val rawKey = pair.substring(0, eqIndex)
                val rawVal = pair.substring(eqIndex + 1)
                val key = decodeQueryComponent(rawKey) ?: continue
                if (!key.equals("mime", ignoreCase = true)) continue
                val value = decodeQueryComponent(rawVal)?.trim()?.lowercase() ?: return false
                if (!value.startsWith("audio")) return false
            }
            return true
        }

        private fun decodeQueryComponent(component: String): String? {
            return try {
                URLDecoder.decode(component, "UTF-8")
            } catch (_: Exception) {
                null
            }
        }
    }

    data class SelectedAudioStream(
        val url: String,
        val mimeType: String,
        val format: String,
        val bitrate: Int,
        val itag: Int,
        val formatRank: Int,
        val trackTypeRank: Int,
        val sortBitrate: Int,
        val isDrc: Boolean,
    )

    private class LiveStreamException : Exception("Live streams are not supported for audio-only playback.")
    private class NoAudioStreamException : Exception("No direct progressive audio-only stream is available for this track.")

    private val executor = Executors.newCachedThreadPool()
    private val mainHandler = Handler(Looper.getMainLooper())
    private val initLock = Any()
    private val initialized = AtomicBoolean(false)
    private val infoCache = NewPipeInfoCache()

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "isAvailable" -> result.success(true)
            "clearCache" -> {
                infoCache.clear()
                result.success(true)
            }
            "initialize" -> runAsync(result) {
                ensureInitialized()
                mapOf("initialized" to true)
            }
            "searchTracks", "search" -> {
                val query = (call.argument<String>("query") ?: "").trim()
                val requestedLimit = call.argument<Int>("limit") ?: TOP_RESULT_LIMIT
                val limit = requestedLimit.coerceIn(1, TOP_RESULT_LIMIT)
                if (query.isEmpty()) {
                    result.success(emptyList<Map<String, Any?>>())
                    return
                }
                runAsync(result) {
                    ensureInitialized()
                    searchYouTube(query, limit)
                }
            }
            "getChannelTracks" -> {
                val channelUrl = (call.argument<String>("url") ?: "").trim()
                val limit = (call.argument<Int>("limit") ?: 20).coerceIn(1, 30)
                if (channelUrl.isEmpty()) {
                    result.success(emptyList<Map<String, Any?>>())
                    return
                }
                runAsync(result) {
                    ensureInitialized()
                    fetchChannelTracks(channelUrl, limit)
                }
            }
            "getRelatedTracks" -> {
                val videoUrl = (call.argument<String>("videoUrl") ?: "").trim()
                if (videoUrl.isEmpty()) {
                    result.success(emptyList<Map<String, Any?>>())
                    return
                }
                runAsync(result) {
                    ensureInitialized()
                    StreamInfo.getInfo(ServiceList.YouTube, videoUrl)
                        .relatedItems
                        .filterIsInstance<StreamInfoItem>()
                        .filter { it.duration in 60..600 }
                        .mapNotNull { mapStreamItem(it) }
                }
            }
            "getAudioUrl" -> {
                val videoUrl = (call.argument<String>("videoUrl")
                    ?: call.argument<String>("url")
                    ?: "").trim()
                val downloadOnly = call.argument<Boolean>("download") ?: false
                if (videoUrl.isEmpty()) {
                    result.error(
                        "UNAVAILABLE",
                        "Missing YouTube video URL.",
                        null,
                    )
                    return
                }
                runAsync(result) {
                    ensureInitialized()
                    resolveAudioUrl(videoUrl, downloadOnly = downloadOnly)
                }
            }
            else -> result.notImplemented()
        }
    }

    private fun ensureInitialized() {
        if (initialized.get()) return
        synchronized(initLock) {
            if (initialized.get()) return
            NewPipe.init(NewPipeDownloader.getInstance(), Localization("en", "US"))
            initialized.set(true)
        }
    }

    private fun searchYouTube(query: String, limit: Int): List<Map<String, Any?>> {
        val cacheKey = "${query.lowercase()}|$limit"
        infoCache.get(NewPipeInfoCache.Type.SEARCH, cacheKey)?.let { return it }

        val youtube = ServiceList.YouTube
        val extractor = youtube.getSearchExtractor(query)
        extractor.fetchPage()

        val pageItems = extractor.initialPage.items
        val seenIds = mutableSetOf<String>()
        val seenTitleArtist = mutableSetOf<String>()
        val results = mutableListOf<Map<String, Any?>>()

        for (item in pageItems) {
            if (item !is StreamInfoItem) continue
            val mapped = mapStreamItem(item) ?: continue
            val id = mapped["id"] as? String ?: continue
            val title = (mapped["title"] as? String ?: "").trim().lowercase()
            val channel = (mapped["channel"] as? String ?: "").trim().lowercase()

            if (!seenIds.add(id)) continue
            if (!seenTitleArtist.add("$title|$channel")) continue

            results.add(mapped)
            if (results.size >= limit) break
        }

        if (results.isNotEmpty()) {
            infoCache.put(NewPipeInfoCache.Type.SEARCH, cacheKey, results)
        }
        return results
    }

    private fun fetchChannelTracks(channelUrl: String, limit: Int): List<Map<String, Any?>> {
        val cacheKey = "$channelUrl|$limit"
        infoCache.get(NewPipeInfoCache.Type.CHANNEL, cacheKey)?.let { return it }

        val youtube = ServiceList.YouTube
        val extractor = youtube.getChannelExtractor(channelUrl)
        extractor.fetchPage()

        val tabs = extractor.tabs
        val results = mutableListOf<Map<String, Any?>>()
        if (tabs.isNotEmpty()) {
            val tabExtractor = youtube.getChannelTabExtractor(tabs.first())
            tabExtractor.fetchPage()
            val items: List<InfoItem> = tabExtractor.initialPage.items
            for (item in items) {
                if (item !is StreamInfoItem) continue
                val mapped = mapStreamItem(item) ?: continue
                results.add(mapped)
                if (results.size >= limit) break
            }
        }
        if (results.isNotEmpty()) {
            infoCache.put(NewPipeInfoCache.Type.CHANNEL, cacheKey, results)
        }
        return results
    }

    private fun resolveAudioUrl(videoUrl: String, downloadOnly: Boolean = false): Map<String, Any?> {
        val safeUrl = sanitizeHttpsUrl(videoUrl)
            ?: throw ContentNotAvailableException("Invalid YouTube video URL.")

        // Always fetch fresh stream metadata; never cache resolved audio URLs.
        val streamInfo = StreamInfo.getInfo(ServiceList.YouTube, safeUrl)

        if (streamInfo.streamType == StreamType.LIVE_STREAM ||
            streamInfo.streamType == StreamType.AUDIO_LIVE_STREAM
        ) {
            throw LiveStreamException()
        }

        // STRICT RULE: Take playback/download URL ONLY from StreamInfo.audioStreams.
        val selected = selectBestAudioStream(
            streamInfo.audioStreams,
            downloadOnly = downloadOnly,
        ) ?: throw NoAudioStreamException()

        if (isDebuggable) {
            // Log stream metadata only — never log the full signed URL.
            Log.d(
                LOG_TAG,
                "Selected audio stream: download=$downloadOnly itag=${selected.itag} mime=${selected.mimeType} format=${selected.format} bitrate=${selected.bitrate}kbps",
            )
        }

        return mapOf(
            "url" to selected.url,
            "mimeType" to selected.mimeType,
            "format" to selected.format,
            "bitrate" to selected.bitrate,
            "itag" to selected.itag,
            "userAgent" to NewPipeDownloader.DEFAULT_USER_AGENT,
        )
    }

    private fun mapStreamItem(item: StreamInfoItem): Map<String, Any?>? {
        val pageUrl = sanitizeHttpsUrl(item.url) ?: return null
        val videoId = extractVideoId(pageUrl) ?: return null
        val title = (item.name ?: "").trim().ifEmpty { "Untitled" }
        val uploader = (item.uploaderName ?: "").trim().ifEmpty { "Unknown Channel" }
        val durationSec = item.duration.coerceAtLeast(0L).toInt()
        val thumbnail = pickBestThumbnail(item.thumbnails)
        val uploaderUrl = sanitizeHttpsUrl(item.uploaderUrl)
        val isLive = item.streamType == StreamType.LIVE_STREAM ||
            item.streamType == StreamType.AUDIO_LIVE_STREAM

        return mapOf(
            "id" to videoId,
            "title" to title,
            "channel" to uploader,
            "artist" to uploader,
            "artistUrl" to uploaderUrl,
            "duration" to durationSec,
            "thumbnail" to thumbnail,
            "videoUrl" to pageUrl,
            "webpageUrl" to pageUrl,
            "isLive" to isLive,
        )
    }

    private fun pickBestThumbnail(images: List<Image>): String? {
        var bestUrl: String? = null
        var bestWidth = -1
        for (image in images) {
            val url = sanitizeHttpsUrl(image.url) ?: continue
            val width = image.width
            if (width in 320..640) {
                return url
            }
            if (width > bestWidth) {
                bestWidth = width
                bestUrl = url
            }
        }
        return bestUrl
    }

    private fun extractVideoId(url: String): String? {
        val patterns = listOf(
            Regex("[?&]v=([a-zA-Z0-9_-]{11})"),
            Regex("youtu\\.be/([a-zA-Z0-9_-]{11})"),
            Regex("/shorts/([a-zA-Z0-9_-]{11})"),
            Regex("/embed/([a-zA-Z0-9_-]{11})"),
        )
        for (pattern in patterns) {
            val match = pattern.find(url)
            if (match != null) return match.groupValues[1]
        }
        return null
    }

    private fun sanitizeHttpsUrl(raw: String?): String? {
        if (raw == null) return null
        val trimmed = raw.trim()
        if (trimmed.isEmpty()) return null
        return when {
            trimmed.startsWith("https://") -> trimmed
            trimmed.startsWith("http://") -> "https://" + trimmed.removePrefix("http://")
            else -> null
        }
    }

    private fun runAsync(result: MethodChannel.Result, block: () -> Any?) {
        executor.execute {
            try {
                val payload = block()
                mainHandler.post { result.success(payload) }
            } catch (e: LiveStreamException) {
                mainHandler.post {
                    result.error(
                        "LIVE_STREAM",
                        e.message ?: "Live streams are not supported.",
                        null,
                    )
                }
            } catch (e: NoAudioStreamException) {
                mainHandler.post {
                    result.error(
                        "NO_AUDIO_STREAM",
                        e.message ?: "No audio-only stream is available for this track.",
                        null,
                    )
                }
            } catch (e: ReCaptchaException) {
                mainHandler.post {
                    result.error(
                        "RATE_LIMITED",
                        "YouTube temporarily requested verification. Please try again later.",
                        null,
                    )
                }
            } catch (e: SignInConfirmNotBotException) {
                mainHandler.post {
                    result.error(
                        "RATE_LIMITED",
                        "YouTube temporarily rate-limited requests. Please try again later.",
                        null,
                    )
                }
            } catch (e: HttpResponseException) {
                val msg = e.message ?: ""
                val isRateLimited = msg.contains("429")
                val code = if (isRateLimited) "RATE_LIMITED" else "NETWORK_ERROR"
                val message = if (isRateLimited) {
                    "YouTube rate-limited requests (HTTP 429). Please try again shortly."
                } else {
                    msg.ifEmpty { "Network error while contacting YouTube." }
                }
                mainHandler.post { result.error(code, message, null) }
            } catch (e: AgeRestrictedContentException) {
                mainHandler.post {
                    result.error(
                        "UNAVAILABLE",
                        "This song is age-restricted and unavailable.",
                        null,
                    )
                }
            } catch (e: PrivateContentException) {
                mainHandler.post {
                    result.error(
                        "UNAVAILABLE",
                        "This video is private and unavailable.",
                        null,
                    )
                }
            } catch (e: PaidContentException) {
                mainHandler.post {
                    result.error(
                        "UNAVAILABLE",
                        "This track requires paid access and is unavailable.",
                        null,
                    )
                }
            } catch (e: YoutubeMusicPremiumContentException) {
                mainHandler.post {
                    result.error(
                        "UNAVAILABLE",
                        "This track requires YouTube Music Premium and is unavailable.",
                        null,
                    )
                }
            } catch (e: GeographicRestrictionException) {
                mainHandler.post {
                    result.error(
                        "UNAVAILABLE",
                        "This track is not available in your region.",
                        null,
                    )
                }
            } catch (e: UnsupportedContentInCountryException) {
                mainHandler.post {
                    result.error(
                        "UNAVAILABLE",
                        "This track is not available in your country.",
                        null,
                    )
                }
            } catch (e: AccountTerminatedException) {
                mainHandler.post {
                    result.error(
                        "UNAVAILABLE",
                        "This channel is no longer available.",
                        null,
                    )
                }
            } catch (e: ContentNotSupportedException) {
                mainHandler.post {
                    result.error(
                        "UNAVAILABLE",
                        "This content format is not supported.",
                        null,
                    )
                }
            } catch (e: ContentNotAvailableException) {
                mainHandler.post {
                    result.error(
                        "UNAVAILABLE",
                        e.message ?: "This track is unavailable on YouTube.",
                        null,
                    )
                }
            } catch (e: UnknownHostException) {
                mainHandler.post {
                    result.error(
                        "NO_INTERNET",
                        "No internet connection while contacting YouTube.",
                        null,
                    )
                }
            } catch (e: ConnectException) {
                mainHandler.post {
                    result.error(
                        "NO_INTERNET",
                        "Could not connect to YouTube. Check your internet connection.",
                        null,
                    )
                }
            } catch (e: NoRouteToHostException) {
                mainHandler.post {
                    result.error(
                        "NO_INTERNET",
                        "No internet connection while contacting YouTube.",
                        null,
                    )
                }
            } catch (e: IOException) {
                mainHandler.post {
                    result.error(
                        "NETWORK_ERROR",
                        e.message ?: "Network error while contacting YouTube.",
                        null,
                    )
                }
            } catch (e: ExtractionException) {
                mainHandler.post {
                    result.error(
                        "EXTRACTION_ERROR",
                        e.message ?: "Could not parse YouTube data.",
                        null,
                    )
                }
            } catch (e: Exception) {
                mainHandler.post {
                    result.error(
                        "NEWPIPE_ERROR",
                        e.message ?: "Unexpected NewPipeExtractor error.",
                        null,
                    )
                }
            }
        }
    }

    fun dispose() {
        executor.shutdown()
    }
}
