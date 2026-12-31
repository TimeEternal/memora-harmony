package com.timeeternal.memora.config

import com.timeeternal.memora.BuildConfig

object AppConfig {
    val SERVER_BASE_URL: String = BuildConfig.MEMORA_SERVER_BASE_URL.trim().trimEnd('/')
    val AWS_REGION: String = BuildConfig.MEMORA_AWS_REGION.trim()
    const val DEFAULT_PROACTIVE_PUSH_CAP: Int = 3

    fun isServerConfigured(): Boolean =
        SERVER_BASE_URL.startsWith("https://") &&
            !SERVER_BASE_URL.contains("example.invalid") &&
            SERVER_BASE_URL.length > 10
}
