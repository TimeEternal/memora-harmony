package com.timeeternal.memora.services.auth

import com.timeeternal.memora.config.AppConfig
import com.timeeternal.memora.services.network.HttpClient
import com.timeeternal.memora.services.security.SecureVaultService
import kotlinx.serialization.Serializable
import kotlinx.serialization.encodeToString
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.intOrNull
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive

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

private const val VAULT_ACCESS_TOKEN = "memora_access_token"
private const val VAULT_REFRESH_TOKEN = "memora_refresh_token"
private const val VAULT_DEFAULT_SPACE = "memora_default_space_id"

class AuthService private constructor(private val serverBaseUrl: String) {
    companion object {
        val instance: AuthService by lazy { AuthService(HttpClient.normalizeBaseUrl(AppConfig.SERVER_BASE_URL)) }
        private val json = Json { ignoreUnknownKeys = true }
    }

    var accessToken: String = ""
        private set
    var refreshToken: String = ""
        private set
    var defaultSpaceId: String = ""
        private set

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

    private fun parseAuthBundle(raw: String, errorCode: String): AuthTokenBundle {
        val root = json.parseToJsonElement(raw).jsonObject
        val user = root["user"]?.jsonObject ?: throw IllegalStateException(errorCode)
        val token = root["accessToken"]?.jsonPrimitive?.content.orEmpty()
        if (token.isEmpty()) throw IllegalStateException(errorCode)
        return AuthTokenBundle(
            userId = user["userId"]?.jsonPrimitive?.content.orEmpty(),
            nickname = user["nickname"]?.jsonPrimitive?.content.orEmpty(),
            defaultSpaceId = root["defaultSpaceId"]?.jsonPrimitive?.content.orEmpty(),
            accessToken = token,
            refreshToken = root["refreshToken"]?.jsonPrimitive?.content.orEmpty()
        )
    }

    suspend fun sendSmsOtp(phoneE164: String): SmsSendResult {
        if (!AppConfig.isServerConfigured()) {
            throw IllegalStateException("SERVER_NOT_CONFIGURED")
        }
        val raw = HttpClient.requestText(
            url = "$serverBaseUrl/v1/auth/sms/send",
            method = "POST",
            bodyJson = json.encodeToString(SmsSendBody(phoneE164)),
            errorPrefix = "SMS_SEND_FAILED"
        )
        val obj = json.parseToJsonElement(raw).jsonObject
        val cooldown = obj["cooldownSeconds"]?.jsonPrimitive?.intOrNull?.takeIf { it > 0 } ?: 60
        val devCode = obj["devCode"]?.jsonPrimitive?.content
        return SmsSendResult(cooldown, devCode)
    }

    suspend fun verifySmsOtp(phoneE164: String, code: String): AuthTokenBundle {
        if (!AppConfig.isServerConfigured()) {
            throw IllegalStateException("SERVER_NOT_CONFIGURED")
        }
        val raw = HttpClient.requestText(
            url = "$serverBaseUrl/v1/auth/sms/verify",
            method = "POST",
            bodyJson = json.encodeToString(SmsVerifyBody(phoneE164, code)),
            errorPrefix = "SMS_VERIFY_FAILED"
        )
        val bundle = parseAuthBundle(raw, "SMS_VERIFY_INVALID_RESPONSE")
        persistSession(bundle)
        return bundle
    }

    fun signOutLocal() {
        accessToken = ""
        refreshToken = ""
        defaultSpaceId = ""
        SecureVaultService.removeSecret(VAULT_ACCESS_TOKEN)
        SecureVaultService.removeSecret(VAULT_REFRESH_TOKEN)
        SecureVaultService.removeSecret(VAULT_DEFAULT_SPACE)
    }

    suspend fun deleteAccount() {
        if (accessToken.isNotEmpty() && AppConfig.isServerConfigured()) {
            HttpClient.requestText(
                url = "$serverBaseUrl/v1/account",
                method = "DELETE",
                accessToken = accessToken,
                errorPrefix = "ACCOUNT_DELETE_FAILED"
            )
        }
        signOutLocal()
    }
}
