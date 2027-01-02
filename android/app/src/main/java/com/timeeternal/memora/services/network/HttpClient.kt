package com.timeeternal.memora.services.network

import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext
import okhttp3.MediaType.Companion.toMediaType
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.RequestBody.Companion.asRequestBody
import okhttp3.RequestBody.Companion.toRequestBody
import java.io.File
import java.io.IOException
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.CopyOnWriteArrayList
import java.util.concurrent.TimeUnit

/**
 * Standardized timeout profiles across fast real-time voice routing, standard API calls,
 * multimodal photo vision, and user-configured BYOK upstream completions.
 */
enum class ApiTimeoutProfile(val connectSec: Long, val readSec: Long) {
    FAST_REALTIME(connectSec = 5L, readSec = 7L),
    PHOTO_VISION(connectSec = 8L, readSec = 16L),
    STANDARD(connectSec = 10L, readSec = 20L),
    AI_ENRICH(connectSec = 12L, readSec = 20L),
    BYOK_COMPLETION(connectSec = 10L, readSec = 25L)
}

/**
 * Canonical Memora API path registry (1:1 parity with HarmonyOS MemoraEndpoints).
 */
object MemoraEndpoints {
    const val AUTH_SMS_SEND = "/v1/auth/sms/send"
    const val AUTH_SMS_VERIFY = "/v1/auth/sms/verify"
    const val ACCOUNT = "/v1/account"

    const val SPACES = "/v1/spaces"
    const val SPACES_JOIN = "/v1/spaces/join"
    const val LINKS = "/v1/links"
    const val MEMORIES = "/v1/memories"
    const val ASSETS = "/v1/assets"
    const val ASSETS_PRESIGN_UPLOAD = "/v1/assets/presign-upload"
    const val RECOMMENDATIONS_CONTEXT = "/v1/recommendations/context"

    const val AI_FREE_EXTRACT = "/v1/ai/free-extract"
    const val AI_ENRICH_MOTIVATION = "/v1/ai/enrich-motivation"
    const val AI_ROUTE_INTENT = "/v1/ai/route-intent"
    const val AI_ANALYZE_PHOTO = "/v1/ai/analyze-photo"
    const val GEO_RESOLVE_POI = "/v1/geo/resolve-poi"
    const val CHAT_COMPLETIONS = "/chat/completions"
}

data class HttpRequestContext(
    val url: String,
    val method: String,
    val hasJsonBody: Boolean,
    val accessToken: String?,
    val headers: Map<String, String>
)

/**
 * Composable request interceptor seam for auth header resolution, client telemetry tags,
 * or test instrumentation without coupling transport callers to header mutation details.
 */
fun interface HttpRequestInterceptor {
    fun intercept(context: HttpRequestContext): HttpRequestContext
}

/**
 * Deep thread-safe bounded LRU + TTL cache with single-flight coroutine deduplication.
 * - Coalesces N concurrent calls for the same key into 1 upstream network execution.
 * - Never caches thrown exceptions; evicts oldest entries when exceeding [maxEntries].
 */
class BoundedSingleFlightCache<K : Any, V>(
    private val maxEntries: Int = 64,
    private val defaultTtlMs: Long = 60_000L,
    private val clockMs: () -> Long = System::currentTimeMillis
) {
    private data class CacheEntry<V>(val value: V, val expiresAtMs: Long)

    private val mutex = Mutex()
    private val store = object : LinkedHashMap<K, CacheEntry<V>>(16, 0.75f, true) {
        override fun removeEldestEntry(eldest: MutableMap.MutableEntry<K, CacheEntry<V>>?): Boolean =
            size > maxEntries
    }
    private val inFlight = HashMap<K, CompletableDeferred<V>>()

    suspend fun getOrFetch(
        key: K,
        ttlMs: Long = defaultTtlMs,
        loader: suspend () -> V
    ): V {
        var existingDeferred: CompletableDeferred<V>? = null
        var ownedDeferred: CompletableDeferred<V>? = null

        mutex.withLock {
            val now = clockMs()
            val cached = store[key]
            if (cached != null) {
                if (cached.expiresAtMs > now) {
                    return cached.value
                }
                store.remove(key)
            }
            val active = inFlight[key]
            if (active != null) {
                existingDeferred = active
            } else {
                val created = CompletableDeferred<V>()
                inFlight[key] = created
                ownedDeferred = created
            }
        }

        existingDeferred?.let { return it.await() }

        val deferred = ownedDeferred!!
        return try {
            val loaded = loader()
            mutex.withLock {
                if (ttlMs > 0L) {
                    store[key] = CacheEntry(loaded, clockMs() + ttlMs)
                }
                inFlight.remove(key)
            }
            deferred.complete(loaded)
            loaded
        } catch (t: Throwable) {
            mutex.withLock {
                inFlight.remove(key)
            }
            deferred.completeExceptionally(t)
            throw t
        }
    }

    suspend fun invalidate(key: K) {
        mutex.withLock {
            store.remove(key)
        }
    }

    suspend fun invalidateWhere(predicate: (K) -> Boolean) {
        mutex.withLock {
            val iter = store.keys.iterator()
            while (iter.hasNext()) {
                if (predicate(iter.next())) {
                    iter.remove()
                }
            }
        }
    }

    suspend fun clear() {
        mutex.withLock {
            store.clear()
        }
    }

    suspend fun size(): Int = mutex.withLock { store.size }
}

object HttpClient {
    private val JSON_MEDIA_TYPE = "application/json; charset=utf-8".toMediaType()
    private val derivedClients = ConcurrentHashMap<Pair<Long, Long>, OkHttpClient>(6)
    private val interceptors = CopyOnWriteArrayList<HttpRequestInterceptor>()

    val sharedClient: OkHttpClient by lazy {
        OkHttpClient.Builder()
            .connectTimeout(ApiTimeoutProfile.STANDARD.connectSec, TimeUnit.SECONDS)
            .readTimeout(ApiTimeoutProfile.STANDARD.readSec, TimeUnit.SECONDS)
            .writeTimeout(25, TimeUnit.SECONDS)
            .build()
    }

    fun normalizeBaseUrl(rawUrl: String): String = rawUrl.trim().trimEnd('/')

    fun registerInterceptor(interceptor: HttpRequestInterceptor) {
        interceptors.addIfAbsent(interceptor)
    }

    fun unregisterInterceptor(interceptor: HttpRequestInterceptor) {
        interceptors.remove(interceptor)
    }

    internal fun clientForTimeouts(connectTimeoutSec: Long, readTimeoutSec: Long): OkHttpClient {
        if (connectTimeoutSec == ApiTimeoutProfile.STANDARD.connectSec &&
            readTimeoutSec == ApiTimeoutProfile.STANDARD.readSec
        ) {
            return sharedClient
        }
        val key = connectTimeoutSec to readTimeoutSec
        return derivedClients.getOrPut(key) {
            sharedClient.newBuilder()
                .connectTimeout(connectTimeoutSec, TimeUnit.SECONDS)
                .readTimeout(readTimeoutSec, TimeUnit.SECONDS)
                .build()
        }
    }

    internal fun resolveRequestContext(
        url: String,
        method: String,
        accessToken: String?,
        extraHeaders: Map<String, String>,
        hasJsonBody: Boolean
    ): HttpRequestContext {
        val baseHeaders = LinkedHashMap<String, String>(extraHeaders.size + 3)
        if (hasJsonBody) {
            baseHeaders["Content-Type"] = "application/json"
        }
        if (!accessToken.isNullOrEmpty()) {
            baseHeaders["Authorization"] = "Bearer $accessToken"
        }
        baseHeaders.putAll(extraHeaders)

        var ctx = HttpRequestContext(
            url = url,
            method = method.uppercase(),
            hasJsonBody = hasJsonBody,
            accessToken = accessToken,
            headers = baseHeaders
        )
        for (interceptor in interceptors) {
            ctx = interceptor.intercept(ctx)
        }
        if (!ctx.accessToken.isNullOrEmpty() && "Authorization" !in ctx.headers) {
            val merged = LinkedHashMap(ctx.headers)
            merged["Authorization"] = "Bearer ${ctx.accessToken}"
            ctx = ctx.copy(headers = merged)
        }
        return ctx
    }

    suspend fun requestText(
        url: String,
        method: String = "GET",
        accessToken: String? = null,
        extraHeaders: Map<String, String> = emptyMap(),
        bodyJson: String? = null,
        expectedStatus: Int = 200,
        errorPrefix: String = "HTTP_ERROR",
        timeoutProfile: ApiTimeoutProfile
    ): String = requestText(
        url = url,
        method = method,
        accessToken = accessToken,
        extraHeaders = extraHeaders,
        bodyJson = bodyJson,
        expectedStatus = expectedStatus,
        errorPrefix = errorPrefix,
        connectTimeoutSec = timeoutProfile.connectSec,
        readTimeoutSec = timeoutProfile.readSec
    )

    suspend fun requestText(
        url: String,
        method: String = "GET",
        accessToken: String? = null,
        extraHeaders: Map<String, String> = emptyMap(),
        bodyJson: String? = null,
        expectedStatus: Int = 200,
        errorPrefix: String = "HTTP_ERROR",
        connectTimeoutSec: Long = ApiTimeoutProfile.STANDARD.connectSec,
        readTimeoutSec: Long = ApiTimeoutProfile.STANDARD.readSec
    ): String = withContext(Dispatchers.IO) {
        val client = clientForTimeouts(connectTimeoutSec, readTimeoutSec)
        val hasBody = !bodyJson.isNullOrEmpty()
        val resolved = resolveRequestContext(url, method, accessToken, extraHeaders, hasBody)

        val reqBuilder = Request.Builder().url(resolved.url)
        resolved.headers.forEach { (k, v) -> reqBuilder.header(k, v) }

        when (resolved.method) {
            "GET" -> reqBuilder.get()
            "POST" -> reqBuilder.post((bodyJson ?: "{}").toRequestBody(JSON_MEDIA_TYPE))
            "PUT" -> reqBuilder.put((bodyJson ?: "{}").toRequestBody(JSON_MEDIA_TYPE))
            "DELETE" -> if (hasBody) reqBuilder.delete(bodyJson!!.toRequestBody(JSON_MEDIA_TYPE)) else reqBuilder.delete()
            else -> reqBuilder.method(resolved.method, bodyJson?.toRequestBody(JSON_MEDIA_TYPE))
        }

        client.newCall(reqBuilder.build()).execute().use { resp ->
            val body = resp.body?.string().orEmpty()
            val statusMatches = resp.code == expectedStatus || (expectedStatus == 200 && resp.code in 200..299)
            if (!statusMatches) {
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
