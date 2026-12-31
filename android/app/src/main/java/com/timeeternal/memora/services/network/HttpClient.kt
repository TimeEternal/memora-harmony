package com.timeeternal.memora.services.network

import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import okhttp3.MediaType.Companion.toMediaType
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.RequestBody.Companion.asRequestBody
import okhttp3.RequestBody.Companion.toRequestBody
import java.io.File
import java.io.IOException
import java.util.concurrent.TimeUnit

object HttpClient {
    private val JSON_MEDIA_TYPE = "application/json; charset=utf-8".toMediaType()

    val sharedClient: OkHttpClient by lazy {
        OkHttpClient.Builder()
            .connectTimeout(10, TimeUnit.SECONDS)
            .readTimeout(25, TimeUnit.SECONDS)
            .writeTimeout(25, TimeUnit.SECONDS)
            .build()
    }

    fun normalizeBaseUrl(rawUrl: String): String = rawUrl.trim().trimEnd('/')

    suspend fun requestText(
        url: String,
        method: String = "GET",
        accessToken: String? = null,
        extraHeaders: Map<String, String> = emptyMap(),
        bodyJson: String? = null,
        expectedStatus: Int = 200,
        errorPrefix: String = "HTTP_ERROR",
        connectTimeoutSec: Long = 10,
        readTimeoutSec: Long = 20
    ): String = withContext(Dispatchers.IO) {
        val client = if (connectTimeoutSec == 10L && readTimeoutSec == 25L) {
            sharedClient
        } else {
            sharedClient.newBuilder()
                .connectTimeout(connectTimeoutSec, TimeUnit.SECONDS)
                .readTimeout(readTimeoutSec, TimeUnit.SECONDS)
                .build()
        }

        val reqBuilder = Request.Builder().url(url)
        val hasBody = !bodyJson.isNullOrEmpty()
        if (hasBody) {
            reqBuilder.header("Content-Type", "application/json")
        }
        if (!accessToken.isNullOrEmpty()) {
            reqBuilder.header("Authorization", "Bearer $accessToken")
        }
        extraHeaders.forEach { (k, v) -> reqBuilder.header(k, v) }

        when (method.uppercase()) {
            "GET" -> reqBuilder.get()
            "POST" -> reqBuilder.post((bodyJson ?: "{}").toRequestBody(JSON_MEDIA_TYPE))
            "PUT" -> reqBuilder.put((bodyJson ?: "{}").toRequestBody(JSON_MEDIA_TYPE))
            "DELETE" -> if (hasBody) reqBuilder.delete(bodyJson!!.toRequestBody(JSON_MEDIA_TYPE)) else reqBuilder.delete()
            else -> reqBuilder.method(method, bodyJson?.toRequestBody(JSON_MEDIA_TYPE))
        }

        client.newCall(reqBuilder.build()).execute().use { resp ->
            val body = resp.body?.string().orEmpty()
            if (resp.code != expectedStatus && !(expectedStatus == 200 && resp.code in 200..299)) {
                throw IOException("${errorPrefix}_${resp.code}")
            }
            body
        }
    }

    suspend fun uploadFileToPresignedUrl(
        file: File,
        uploadUrl: String,
        mimeType: String = "image/jpeg"
    ): Boolean = withContext(Dispatchers.IO) {
        if (!file.exists()) return@withContext false
        val req = Request.Builder()
            .url(uploadUrl)
            .put(file.asRequestBody(mimeType.toMediaType()))
            .build()
        runCatching {
            sharedClient.newCall(req).execute().use { resp -> resp.isSuccessful }
        }.getOrDefault(false)
    }

    suspend fun downloadToFile(url: String, destFile: File): Boolean = withContext(Dispatchers.IO) {
        if (url.isBlank() || !url.startsWith("https://")) return@withContext false
        runCatching {
            val req = Request.Builder().url(url).get().build()
            sharedClient.newCall(req).execute().use { resp ->
                if (!resp.isSuccessful) return@withContext false
                val bytes = resp.body?.bytes() ?: return@withContext false
                if (bytes.isEmpty()) return@withContext false
                destFile.parentFile?.mkdirs()
                destFile.writeBytes(bytes)
                true
            }
        }.getOrDefault(false)
    }
}
