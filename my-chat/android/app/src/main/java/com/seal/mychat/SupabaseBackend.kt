package com.seal.mychat

import com.seal.mychat.BuildConfig
import io.github.jan.supabase.SupabaseClient
import android.content.Context
import io.github.jan.supabase.createSupabaseClient
import io.github.jan.supabase.auth.Auth
import io.github.jan.supabase.auth.auth
import io.github.jan.supabase.functions.Functions
import io.github.jan.supabase.functions.functions
import io.github.jan.supabase.postgrest.Postgrest
import io.github.jan.supabase.postgrest.from
import io.github.jan.supabase.postgrest.rpc
import io.github.jan.supabase.postgrest.postgrest
import io.github.jan.supabase.postgrest.query.Order
import io.github.jan.supabase.realtime.Realtime
import io.github.jan.supabase.storage.Storage
import io.github.jan.supabase.storage.storage
import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable
import io.ktor.client.call.body
import java.time.Instant
import java.util.UUID

@Serializable
data class CallTokenResponse(
    @SerialName("serverUrl") val serverUrl: String,
    val token: String,
    @SerialName("roomName") val roomName: String
)

@Serializable
data class InviteRecovery(@SerialName("p_code") val code: String)

@Serializable
data class InviteClaim(
    @SerialName("p_code") val code: String,
    @SerialName("p_username") val username: String,
    @SerialName("p_avatar_path") val avatarPath: String? = null
)

@Serializable
data class ChatMessage(
    val id: String,
    @SerialName("sender_id") val senderId: String,
    val body: String?,
    @SerialName("message_type") val messageType: String,
    @SerialName("created_at") val createdAt: String,
    @SerialName("deleted_at") val deletedAt: String? = null,
    @SerialName("edited_at") val editedAt: String? = null,
    @SerialName("reply_to") val replyTo: String? = null,
    @kotlinx.serialization.Transient val pending: Boolean = false
)

@Serializable
data class EditChatMessage(
    val body: String,
    @SerialName("edited_at") val editedAt: String
)

@Serializable
data class DeleteChatMessage(
    val body: String = "تم حذف الرسالة",
    @SerialName("deleted_at") val deletedAt: String
)

@Serializable
data class NewChatMessage(
    val id: String,
    @SerialName("sender_id") val senderId: String,
    val body: String,
    @SerialName("message_type") val messageType: String = "text",
    @SerialName("reply_to") val replyTo: String? = null
)

@Serializable
data class NewAttachment(
    @SerialName("message_id") val messageId: String,
    @SerialName("owner_id") val ownerId: String,
    @SerialName("object_path") val objectPath: String,
    @SerialName("mime_type") val mimeType: String,
    @SerialName("byte_size") val byteSize: Long
)

@Serializable
data class ChatAttachment(
    val id: String,
    @SerialName("message_id") val messageId: String,
    @SerialName("owner_id") val ownerId: String,
    @SerialName("object_path") val objectPath: String,
    @SerialName("mime_type") val mimeType: String,
    @SerialName("byte_size") val byteSize: Long,
    @SerialName("created_at") val createdAt: String,
    @SerialName("deleted_at") val deletedAt: String? = null
)

@Serializable
data class MessageReaction(
    @SerialName("message_id") val messageId: String,
    @SerialName("user_id") val userId: String,
    val emoji: String
)

@Serializable
data class NewMessagePin(
    @SerialName("message_id") val messageId: String,
    @SerialName("user_id") val userId: String
)

@Serializable
data class MessagePin(
    @SerialName("message_id") val messageId: String,
    @SerialName("user_id") val userId: String
)

@Serializable
data class MessageReceipt(
    @SerialName("message_id") val messageId: String,
    @SerialName("user_id") val userId: String,
    @SerialName("delivered_at") val deliveredAt: String? = null,
    @SerialName("read_at") val readAt: String? = null
)

@Serializable
data class ChatProfile(
    @SerialName("user_id") val userId: String,
    @SerialName("invite_id") val inviteId: Int,
    val username: String,
    @SerialName("avatar_path") val avatarPath: String? = null
)

object MyChatBackend {
    lateinit var client: SupabaseClient
        private set

    fun initialize(context: Context) {
        if (::client.isInitialized) return
        client = createSupabaseClient(
            supabaseUrl = BuildConfig.SUPABASE_URL,
            supabaseKey = BuildConfig.SUPABASE_PUBLISHABLE_KEY
        ) {
            install(Auth) {
                sessionManager = EncryptedAuthSessionManager(context.applicationContext)
                autoLoadFromStorage = true
                autoSaveToStorage = true
                alwaysAutoRefresh = true
                enableLifecycleCallbacks = true
            }
            install(Functions)
            install(Postgrest)
            install(Storage)
            install(Realtime)
        }
    }

    suspend fun ensureAnonymousSession(): String {
        client.auth.awaitInitialization()
        val existing = client.auth.currentSessionOrNull()
        if (existing != null) {
            return client.auth.currentUserOrNull()?.id ?: error("جلسة الدخول غير مكتملة")
        }
        client.auth.signInAnonymously()
        return client.auth.currentUserOrNull()?.id ?: error("تعذر استرجاع المستخدم بعد تسجيل الدخول")
    }

    suspend fun uploadAvatar(userId: String, bytes: ByteArray): String {
        val path = "$userId/profile/avatar-${System.currentTimeMillis()}.jpg"
        client.storage["mychat-private"].upload(path, bytes)
        return path
    }

    suspend fun claimInvite(code: String, username: String, avatarPath: String?) {
        client.postgrest.rpc("mc_claim_invite", InviteClaim(code, username, avatarPath))
    }

    suspend fun recoverInvite(code: String): Boolean =
        client.postgrest.rpc("mc_recover_invite", InviteRecovery(code)).decodeAs<Boolean>()

    suspend fun getProfile(userId: String): ChatProfile =
        client.from("mc_profiles").select {
            filter { eq("user_id", userId) }
        }.decodeSingle<ChatProfile>()


    suspend fun loadMessages(): List<ChatMessage> =
        client.from("mc_messages").select {
            order(column = "created_at", order = Order.DESCENDING)
            limit(count = 100)
        }.decodeList<ChatMessage>().reversed()

    suspend fun loadAttachments(): List<ChatAttachment> =
        client.from("mc_attachments").select {
            order(column = "created_at", order = Order.DESCENDING)
            limit(count = 100)
        }.decodeList<ChatAttachment>()

    suspend fun downloadAttachment(path: String): ByteArray =
        client.storage["mychat-private"].downloadAuthenticated(path)

    suspend fun sendTextMessage(message: ChatMessage) {
        client.from("mc_messages").upsert(
            NewChatMessage(message.id, message.senderId, message.body.orEmpty(), message.messageType, message.replyTo)
        ) {
            onConflict = "id"
        }
    }

    suspend fun sendAttachment(
        senderId: String,
        displayName: String,
        mimeType: String,
        messageType: String,
        bytes: ByteArray
    ) {
        require(bytes.isNotEmpty() && bytes.size <= 25 * 1024 * 1024) { "حجم الملف يجب ألا يتجاوز 25 ميجابايت" }
        val messageId = UUID.randomUUID().toString()
        val safeName = displayName
            .substringAfterLast('/')
            .substringAfterLast('\\')
            .filter { it.isLetterOrDigit() || it in " ._-()" }
            .take(100)
            .trim()
            .ifBlank { "attachment" }
        require(mimeType.length <= 160) { "نوع الملف غير صالح" }
        val path = "$senderId/media/$messageId-$safeName"
        client.storage["mychat-private"].upload(path, bytes)
        client.from("mc_messages").insert(
            NewChatMessage(messageId, senderId, safeName, messageType)
        )
        client.from("mc_attachments").insert(
            NewAttachment(messageId, senderId, path, mimeType, bytes.size.toLong())
        )
    }

    suspend fun editMessage(messageId: String, body: String) {
        client.from("mc_messages").update(
            EditChatMessage(body, Instant.now().toString())
        ) {
            filter { eq("id", messageId) }
        }
    }

    suspend fun deleteMessage(messageId: String) {
        client.from("mc_messages").update(
            DeleteChatMessage(deletedAt = Instant.now().toString())
        ) {
            filter { eq("id", messageId) }
        }
    }

    suspend fun loadReactions(): List<MessageReaction> =
        client.from("mc_reactions").select().decodeList<MessageReaction>()

    suspend fun toggleReaction(messageId: String, userId: String, emoji: String) {
        val existing = client.from("mc_reactions").select {
            filter {
                eq("message_id", messageId)
                eq("user_id", userId)
                eq("emoji", emoji)
            }
        }.decodeList<MessageReaction>()
        if (existing.isEmpty()) {
            client.from("mc_reactions").insert(MessageReaction(messageId, userId, emoji))
        } else {
            client.from("mc_reactions").delete {
                filter {
                    eq("message_id", messageId)
                    eq("user_id", userId)
                    eq("emoji", emoji)
                }
            }
        }
    }

    suspend fun loadPins(): List<MessagePin> =
        client.from("mc_message_pins").select().decodeList<MessagePin>()

    suspend fun togglePin(messageId: String, userId: String) {
        val existing = client.from("mc_message_pins").select {
            filter {
                eq("message_id", messageId)
                eq("user_id", userId)
            }
        }.decodeList<MessagePin>()
        if (existing.isEmpty()) {
            client.from("mc_message_pins").insert(NewMessagePin(messageId, userId))
        } else {
            client.from("mc_message_pins").delete {
                filter {
                    eq("message_id", messageId)
                    eq("user_id", userId)
                }
            }
        }
    }

    suspend fun loadReceipts(): List<MessageReceipt> =
        client.from("mc_message_receipts").select().decodeList<MessageReceipt>()

    suspend fun markRead(messageId: String, userId: String) {
        client.from("mc_message_receipts").upsert(
            MessageReceipt(
                messageId = messageId,
                userId = userId,
                deliveredAt = Instant.now().toString(),
                readAt = Instant.now().toString()
            )
        ) {
            onConflict = "message_id,user_id"
        }
    }

    suspend fun getCallToken(): CallTokenResponse =
        client.functions.invoke("my-chat-call-token").body<CallTokenResponse>()
}
