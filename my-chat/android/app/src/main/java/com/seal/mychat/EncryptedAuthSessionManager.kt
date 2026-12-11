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
 * Persists the Supabase auth session using Android Keystore-backed encrypted preferences.
 * The refresh token is never written to plain-text storage or logs.
 */
class EncryptedAuthSessionManager(context: Context) : SessionManager {
    private val preferences = EncryptedSharedPreferences.create(
        context.applicationContext,
        "mychat-auth-session",
        MasterKey.Builder(context.applicationContext)
            .setKeyScheme(MasterKey.KeyScheme.AES256_GCM)
            .build(),
        EncryptedSharedPreferences.PrefKeyEncryptionScheme.AES256_SIV,
        EncryptedSharedPreferences.PrefValueEncryptionScheme.AES256_GCM
    )

    private val json = Json {
        encodeDefaults = true
        ignoreUnknownKeys = true
    }

    override suspend fun saveSession(session: UserSession) {
        preferences.edit().putString(KEY_SESSION, json.encodeToString(session)).commit()
    }

    override suspend fun loadSession(): UserSession {
        val stored = runCatching { preferences.getString(KEY_SESSION, null) }
            .getOrElse {
                // A damaged/rotated Keystore entry must not trap the app on the login screen.
                runCatching { preferences.edit().clear().commit() }
                throw NoSessionFoundException()
            } ?: throw NoSessionFoundException()
        return runCatching { json.decodeFromString<UserSession>(stored) }
            .getOrElse {
                runCatching { preferences.edit().remove(KEY_SESSION).commit() }
                throw NoSessionFoundException()
            }
    }

    override suspend fun deleteSession() {
        runCatching { preferences.edit().remove(KEY_SESSION).commit() }
    }

    private companion object {
        const val KEY_SESSION = "supabase_user_session"
    }
}
