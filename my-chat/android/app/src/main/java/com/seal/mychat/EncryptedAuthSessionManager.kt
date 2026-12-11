package com.seal.mychat

import android.content.Context
import androidx.security.crypto.EncryptedSharedPreferences
import androidx.security.crypto.MasterKey
import io.github.jan.supabase.auth.SessionManager
import io.github.jan.supabase.auth.exception.NoSessionFoundException
import io.github.jan.supabase.auth.user.UserSession
import kotlinx.serialization.encodeToString
import kotlinx.serialization.decodeFromString
import kotlinx.serialization.json.Json

/**
 * Stores the Supabase session encrypted with an Android Keystore AES-GCM key.
 * A legacy EncryptedSharedPreferences store is migrated on first read.
 */
class EncryptedAuthSessionManager(context: Context) : SessionManager {
    private val appContext = context.applicationContext
    private val preferences = appContext.getSharedPreferences(
        "mychat-auth-session-v2",
        Context.MODE_PRIVATE
    )

    private val json = Json {
        encodeDefaults = true
        ignoreUnknownKeys = true
    }

    private fun legacyPreferences() = EncryptedSharedPreferences.create(
        appContext,
        "mychat-auth-session",
        MasterKey.Builder(appContext)
            .setKeyScheme(MasterKey.KeyScheme.AES256_GCM)
            .build(),
        EncryptedSharedPreferences.PrefKeyEncryptionScheme.AES256_SIV,
        EncryptedSharedPreferences.PrefValueEncryptionScheme.AES256_GCM
    )

    override suspend fun saveSession(session: UserSession) {
        val encoded = json.encodeToString(session)
        val encrypted = LocalMessageCrypto.encrypt(encoded)
            ?: error("تعذر تشفير جلسة تسجيل الدخول")
        check(preferences.edit().putString(KEY_SESSION, encrypted).commit()) {
            "تعذر حفظ جلسة تسجيل الدخول"
        }
    }

    override suspend fun loadSession(): UserSession {
        val current = runCatching { preferences.getString(KEY_SESSION, null) }.getOrNull()
        val encoded = if (!current.isNullOrBlank()) {
            runCatching { LocalMessageCrypto.decrypt(current) }.getOrNull()
        } else {
            val legacy = runCatching {
                legacyPreferences().getString(LEGACY_KEY_SESSION, null)
            }.getOrNull()
            if (!legacy.isNullOrBlank()) {
                runCatching {
                    val encrypted = LocalMessageCrypto.encrypt(legacy)
                        ?: error("تعذر ترحيل جلسة الدخول")
                    preferences.edit().putString(KEY_SESSION, encrypted).commit()
                }
                legacy
            } else null
        }

        if (encoded.isNullOrBlank()) {
            runCatching { preferences.edit().remove(KEY_SESSION).commit() }
            throw NoSessionFoundException()
        }

        return runCatching { json.decodeFromString<UserSession>(encoded) }
            .getOrElse {
                runCatching { preferences.edit().remove(KEY_SESSION).commit() }
                throw NoSessionFoundException()
            }
    }

    override suspend fun deleteSession() {
        runCatching { preferences.edit().remove(KEY_SESSION).commit() }
        runCatching { legacyPreferences().edit().remove(LEGACY_KEY_SESSION).commit() }
    }

    private companion object {
        const val KEY_SESSION = "supabase_user_session"
        const val LEGACY_KEY_SESSION = "supabase_user_session"
    }
}
