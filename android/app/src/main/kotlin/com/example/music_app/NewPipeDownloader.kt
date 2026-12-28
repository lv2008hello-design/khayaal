package com.example.music_app

import okhttp3.OkHttpClient
import okhttp3.RequestBody.Companion.toRequestBody
import org.schabi.newpipe.extractor.downloader.Downloader
import org.schabi.newpipe.extractor.downloader.Request
import org.schabi.newpipe.extractor.downloader.Response
import org.schabi.newpipe.extractor.exceptions.ReCaptchaException
import java.util.concurrent.TimeUnit

/**
 * OkHttp-backed [Downloader] implementation for NewPipeExtractor v0.27.1.
 */
class NewPipeDownloader private constructor() : Downloader() {
    companion object {
        const val DEFAULT_USER_AGENT =
            "Mozilla/5.0 (Windows NT 10.0; Win64; x64; rv:128.0) Gecko/20100101 Firefox/128.0"

        @Volatile
        private var instance: NewPipeDownloader? = null

        fun getInstance(): NewPipeDownloader {
            return instance ?: synchronized(this) {
                instance ?: NewPipeDownloader().also { instance = it }
            }
        }
    }

    private val client: OkHttpClient = OkHttpClient.Builder()
        .connectTimeout(15, TimeUnit.SECONDS)
        .readTimeout(20, TimeUnit.SECONDS)
        .writeTimeout(15, TimeUnit.SECONDS)
        .followRedirects(true)
        .followSslRedirects(true)
        .build()

    override fun execute(request: Request): Response {
        val httpMethod = request.httpMethod()
        val url = request.url()
        val headers = request.headers()
        val dataToSend = request.dataToSend()

        val body = dataToSend?.toRequestBody()
        val okRequestBuilder = okhttp3.Request.Builder()
            .url(url)
            .method(httpMethod, if (httpMethod == "POST" || httpMethod == "PUT") (body ?: ByteArray(0).toRequestBody()) else body)
            .header("User-Agent", DEFAULT_USER_AGENT)

        for ((headerName, values) in headers) {
            if (values.size > 1) {
                okRequestBuilder.removeHeader(headerName)
                for (value in values) {
                    okRequestBuilder.addHeader(headerName, value)
                }
            } else if (values.size == 1) {
                okRequestBuilder.header(headerName, values[0])
            }
        }

        client.newCall(okRequestBuilder.build()).execute().use { okResponse ->
            if (okResponse.code == 429) {
                throw ReCaptchaException("reCaptcha Challenge requested", url)
            }

            val responseBody = okResponse.body?.string()
            val responseHeaders = okResponse.headers.toMultimap()
            val latestUrl = okResponse.request.url.toString()

            return Response(
                okResponse.code,
                okResponse.message,
                responseHeaders,
                responseBody,
                latestUrl,
            )
        }
    }
}
