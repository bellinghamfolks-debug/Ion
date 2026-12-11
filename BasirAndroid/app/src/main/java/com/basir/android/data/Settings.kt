package com.basir.android.data

import android.content.Context
import android.content.SharedPreferences
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.Base64
import com.basir.android.BuildConfig
import java.security.KeyStore
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

/** Preferences, and the server access key encrypted with the Android Keystore. */
class Settings(context: Context) {
    private val prefs: SharedPreferences = context.getSharedPreferences("basir", Context.MODE_PRIVATE)

    val serverUrl: String get() = BuildConfig.BASIR_SERVER_URL

    var clientToken: String?
        get() = prefs.getString("token", null)?.let { decrypt(it) }
        set(value) {
            prefs.edit().apply {
                if (value.isNullOrBlank()) remove("token") else putString("token", encrypt(value.trim()))
            }.apply()
        }

    val isConfigured get() = !clientToken.isNullOrBlank()

    var preferCompactResult: Boolean
        get() = prefs.getBoolean("prefer_compact_result", true)
        set(v) = prefs.edit().putBoolean("prefer_compact_result", v).apply()
    var skipBlankPages: Boolean
        get() = prefs.getBoolean("skip_blank_pages", true)
        set(v) = prefs.edit().putBoolean("skip_blank_pages", v).apply()
    var progressAnnouncements: Boolean
        get() = prefs.getBoolean("progress_announcements", true)
        set(v) = prefs.edit().putBoolean("progress_announcements", v).apply()
    var notificationsEnabled: Boolean
        get() = prefs.getBoolean("notifications", true)
        set(v) = prefs.edit().putBoolean("notifications", v).apply()
    var wifiOnly: Boolean
        get() = prefs.getBoolean("wifi_only", false)
        set(v) = prefs.edit().putBoolean("wifi_only", v).apply()
    var readerSpeechRate: Float
        get() = prefs.getFloat("reader_rate", 1.0f)
        set(v) = prefs.edit().putFloat("reader_rate", v).apply()
    var targetLanguage: String
        get() = prefs.getString("target_language", "en") ?: "en"
        set(v) = prefs.edit().putString("target_language", v).apply()
    var outputMode: OutputMode
        get() = runCatching { OutputMode.valueOf(prefs.getString("output_mode", "FULL")!!) }.getOrDefault(OutputMode.FULL)
        set(v) = prefs.edit().putString("output_mode", v.name).apply()

    var appLock: Boolean
        get() = prefs.getBoolean("app_lock", false)
        set(v) = prefs.edit().putBoolean("app_lock", v).apply()
    var tourSeen: Boolean
        get() = prefs.getBoolean("tour_seen", false)
        set(v) = prefs.edit().putBoolean("tour_seen", v).apply()
    /** Delete finished results after this many days (0 = keep). */
    var keepDays: Int
        get() = prefs.getInt("keep_days", 0)
        set(v) = prefs.edit().putInt("keep_days", v).apply()

    var translation: TranslationPrefs
        get() = runCatching { kotlinx.serialization.json.Json.decodeFromString(TranslationPrefs.serializer(), prefs.getString("translation", "")!!) }
            .getOrDefault(TranslationPrefs())
        set(v) = prefs.edit().putString("translation", kotlinx.serialization.json.Json.encodeToString(TranslationPrefs.serializer(), v)).apply()

    fun resetToRecommended() {
        prefs.edit().apply {
            listOf("prefer_compact_result", "skip_blank_pages", "progress_announcements", "notifications",
                "wifi_only", "reader_rate", "output_mode").forEach { remove(it) }
        }.apply()
    }

    private fun key(): SecretKey {
        val store = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
        (store.getKey(ALIAS, null) as? SecretKey)?.let { return it }
        val generator = KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, "AndroidKeyStore")
        generator.init(
            KeyGenParameterSpec.Builder(ALIAS, KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT)
                .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
                .build()
        )
        return generator.generateKey()
    }

    private fun encrypt(value: String): String {
        val cipher = Cipher.getInstance("AES/GCM/NoPadding").apply { init(Cipher.ENCRYPT_MODE, key()) }
        val sealed = cipher.iv + cipher.doFinal(value.toByteArray())
        return Base64.encodeToString(sealed, Base64.NO_WRAP)
    }

    private fun decrypt(stored: String): String? = runCatching {
        val bytes = Base64.decode(stored, Base64.NO_WRAP)
        val cipher = Cipher.getInstance("AES/GCM/NoPadding")
        cipher.init(Cipher.DECRYPT_MODE, key(), GCMParameterSpec(128, bytes.copyOfRange(0, 12)))
        String(cipher.doFinal(bytes.copyOfRange(12, bytes.size)))
    }.getOrNull()

    private companion object { const val ALIAS = "basir_token_key" }
}
