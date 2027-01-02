package com.timeeternal.memora.services.auth

import com.timeeternal.memora.config.AppConfig
import com.timeeternal.memora.services.network.HttpClient
import com.timeeternal.memora.services.network.HttpRequestInterceptor
import com.timeeternal.memora.services.network.MemoraEndpoints
import com.timeeternal.memora.services.security.SecureVaultService
import com.timeeternal.memora.services.storage.SyncService
import kotlinx.serialization.Serializable
import kotlinx.serialization.encodeToString
import kotlinx.serialization.json.Json

data class AuthTokenBundle(
    val userId: String,
    val nickname: String,
    val defaultSpaceId: String,
    val accessToken: String,
    val refreshToken: String
)

data class SmsSendResult(
    val cooldownSeconds: Int,
    val devCode: String? = null
)

@Serializable
private data class SmsSendBody(val phone: String)

@Serializable
private data class SmsVerifyBody(val phone: String, val code: String)

@Serializable
private data class SmsSendResponseDto(
    val cooldownSeconds: Int = 60,
    val devCode: String? = null
)

@Serializable
private data class AuthUserDto(
    val userId: String = "",
    val nickname: String = ""
)

@Serializable
private data class AuthBundleDto(
    val user: AuthUserDto? = null,
    val defaultSpaceId: String = "",
    val accessToken: String = "",
    val refreshToken: String = ""
)

private const val VAULT_ACCESS_TOKEN = "memora_access_token"
private const val VAULT_REFRESH_TOKEN = "memora_refresh_token"
private const val VAULT_DEFAULT_SPACE = "memora_default_space_id"

class AuthService private constructor(private val serverBaseUrl: String) {
    companion object {
        val instance: AuthService by lazy { AuthService(HttpClient.normalizeBaseUrl(AppConfig.SERVER_BASE_URL)) }
        private val json = Json { ignoreUnknownKeys = true }

        internal fun decodeAuthBundle(raw: String, errorCode: String): AuthTokenBundle {
            val dto = runCatching { json.decodeFromString<AuthBundleDto>(raw) }
                .getOrElse { throw IllegalStateException(errorCode) }
            val user = dto.user ?: throw IllegalStateException(errorCode)
            if (dto.accessToken.isEmpty()) throw IllegalStateException(errorCode)
            return AuthTokenBundle(
                userId = user.userId,
                nickname = user.nickname,
                defaultSpaceId = dto.defaultSpaceId,
                accessToken = dto.accessToken,
                refreshToken = dto.refreshToken
            )
        }
    }

    var accessToken: String = ""
        private set
    var refreshToken: String = ""
        private set
    var defaultSpaceId: String = ""
        private set

    private val serverAuthInterceptor = HttpRequestInterceptor { ctx ->
        if (serverBaseUrl.isEmpty() || !ctx.url.startsWith(serverBaseUrl)) {
            return@HttpRequestInterceptor ctx
        }
        val merged = LinkedHashMap(ctx.headers)
        merged.putIfAbsent("X-Memora-Client", "android")
        val resolvedToken = ctx.accessToken?.takeIf { it.isNotEmpty() } ?: accessToken.takeIf { it.isNotEmpty() }
        ctx.copy(accessToken = resolvedToken, headers = merged)
    }

    init {
        HttpClient.registerInterceptor(serverAuthInterceptor)
    }

    fun restoreSession(): Boolean {
        accessToken = SecureVaultService.getSecret(VAULT_ACCESS_TOKEN)
        refreshToken = SecureVaultService.getSecret(VAULT_REFRESH_TOKEN)
        defaultSpaceId = SecureVaultService.getSecret(VAULT_DEFAULT_SPACE)
        return accessToken.isNotEmpty()
    }

    fun isSignedIn(): Boolean = accessToken.isNotEmpty()

    private fun persistSession(bundle: AuthTokenBundle) {
        accessToken = bundle.accessToken
        refreshToken = bundle.refreshToken
        defaultSpaceId = bundle.defaultSpaceId
        SecureVaultService.setSecret(VAULT_ACCESS_TOKEN, bundle.accessToken)
        SecureVaultService.setSecret(VAULT_REFRESH_TOKEN, bundle.refreshToken)
        SecureVaultService.setSecret(VAULT_DEFAULT_SPACE, bundle.defaultSpaceId)
    }

    suspend fun sendSmsOtp(phoneE164: String): SmsSendResult {
        if (!AppConfig.isServerConfigured()) {
            throw IllegalStateException("SERVER_NOT_CONFIGURED")
        }
        val raw = HttpClient.requestText(
            url = "$serverBaseUrl${MemoraEndpoints.AUTH_SMS_SEND}",
            method = "POST",
            bodyJson = json.encodeToString(SmsSendBody(phoneE164)),
            errorPrefix = "SMS_SEND_FAILED"
        )
        val dto = json.decodeFromString<SmsSendResponseDto>(raw)
        val cooldown = dto.cooldownSeconds.takeIf { it > 0 } ?: 60
        return SmsSendResult(cooldown, dto.devCode)
    }

    suspend fun verifySmsOtp(phoneE164: String, code: String): AuthTokenBundle {
        if (!AppConfig.isServerConfigured()) {
            throw IllegalStateException("SERVER_NOT_CONFIGURED")
        }
        val raw = HttpClient.requestText(
            url = "$serverBaseUrl${MemoraEndpoints.AUTH_SMS_VERIFY}",
            method = "POST",
            bodyJson = json.encodeToString(SmsVerifyBody(phoneE164, code)),
            errorPrefix = "SMS_VERIFY_FAILED"
        )
        val bundle = decodeAuthBundle(raw, "SMS_VERIFY_INVALID_RESPONSE")
        persistSession(bundle)
        SyncService.instance.invalidateAllCaches()
        return bundle
    }

    fun signOutLocal() {
        accessToken = ""
        refreshToken = ""
        defaultSpaceId = ""
        SyncService.instance.invalidateAllCaches()
        SecureVaultService.removeSecret(VAULT_ACCESS_TOKEN)
        SecureVaultService.removeSecret(VAULT_REFRESH_TOKEN)
        SecureVaultService.removeSecret(VAULT_DEFAULT_SPACE)
    }

    suspend fun deleteAccount() {
        if (accessToken.isNotEmpty() && AppConfig.isServerConfigured()) {
            HttpClient.requestText(
                url = "$serverBaseUrl${MemoraEndpoints.ACCOUNT}",
                method = "DELETE",
                accessToken = accessToken,
                errorPrefix = "ACCOUNT_DELETE_FAILED"
            )
        }
        signOutLocal()
    }
}
