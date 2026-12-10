package com.seal.mychat

import com.seal.mychat.BuildConfig
import io.github.jan.supabase.createSupabaseClient
import io.github.jan.supabase.gotrue.GoTrue
import io.github.jan.supabase.gotrue.auth
import io.github.jan.supabase.gotrue.providers.builtin.Anonymous
import io.github.jan.supabase.postgrest.Postgrest
import io.github.jan.supabase.postgrest.from
import io.github.jan.supabase.postgrest.rpc
import io.github.jan.supabase.storage.Storage
import io.github.jan.supabase.storage.storage
import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable

@Serializable
data class InviteClaim(
    @SerialName("p_code") val code: String,
    @SerialName("p_username") val username: String,
    @SerialName("p_avatar_path") val avatarPath: String? = null
)

@Serializable
data class ChatProfile(
    @SerialName("user_id") val userId: String,
    @SerialName("invite_id") val inviteId: Int,
    val username: String,
    @SerialName("avatar_path") val avatarPath: String? = null
)

object MyChatBackend {
    val client = createSupabaseClient(
        supabaseUrl = BuildConfig.SUPABASE_URL,
        supabaseKey = BuildConfig.SUPABASE_PUBLISHABLE_KEY
    ) {
        install(GoTrue)
        install(Postgrest)
        install(Storage)
    }

    suspend fun ensureAnonymousSession(): String {
        val existing = client.auth.currentSessionOrNull()
        if (existing != null) {
            val currentUser = client.auth.retrieveUserForCurrentSession()
            return currentUser.id
        }
        client.auth.signInAnonymously()
        return client.auth.retrieveUserForCurrentSession().id
    }

    suspend fun uploadAvatar(userId: String, bytes: ByteArray): String {
        val path = "$userId/profile/avatar-${System.currentTimeMillis()}.jpg"
        client.storage["mychat-private"].upload(path, bytes)
        return path
    }

    suspend fun claimInvite(code: String, username: String, avatarPath: String?) {
        client.postgrest.rpc(
            function = "mc_claim_invite",
            parameters = InviteClaim(code, username, avatarPath)
        )
    }

    suspend fun getProfile(userId: String): ChatProfile =
        client.from("mc_profiles").select {
            filter { eq("user_id", userId) }
        }.decodeSingle<ChatProfile>()
}
