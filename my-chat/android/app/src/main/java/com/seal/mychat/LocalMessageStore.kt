package com.seal.mychat

import android.content.ContentValues
import android.content.Context
import android.database.sqlite.SQLiteDatabase
import android.database.sqlite.SQLiteOpenHelper

class LocalMessageStore(context: Context) :
    SQLiteOpenHelper(context, "mychat-local.db", null, 4) {

    override fun onCreate(db: SQLiteDatabase) {
        db.execSQL("""
            CREATE TABLE cached_messages (
                id TEXT PRIMARY KEY NOT NULL,
                sender_id TEXT NOT NULL,
                body TEXT,
                message_type TEXT NOT NULL,
                created_at TEXT NOT NULL,
                pending INTEGER NOT NULL DEFAULT 0,
                deleted_at TEXT,
                edited_at TEXT,
                reply_to TEXT
            )
        """.trimIndent())
        db.execSQL("CREATE INDEX cached_messages_created_idx ON cached_messages(created_at)")
    }

    override fun onUpgrade(db: SQLiteDatabase, oldVersion: Int, newVersion: Int) {
        if (oldVersion < 2) db.execSQL("ALTER TABLE cached_messages ADD COLUMN deleted_at TEXT")
        if (oldVersion < 3) db.execSQL("ALTER TABLE cached_messages ADD COLUMN edited_at TEXT")
        if (oldVersion < 4) db.execSQL("ALTER TABLE cached_messages ADD COLUMN reply_to TEXT")
    }

    @Synchronized
    fun save(message: ChatMessage, pending: Boolean = message.pending) {
        val values = ContentValues().apply {
            put("id", message.id)
            put("sender_id", message.senderId)
            put("body", LocalMessageCrypto.encrypt(message.body))
            put("message_type", message.messageType)
            put("created_at", message.createdAt)
            put("pending", if (pending) 1 else 0)
            put("deleted_at", message.deletedAt)
            put("edited_at", message.editedAt)
            put("reply_to", message.replyTo)
        }
        writableDatabase.insertWithOnConflict(
            "cached_messages", null, values, SQLiteDatabase.CONFLICT_REPLACE
        )
    }

    @Synchronized
    fun saveAll(messages: List<ChatMessage>) {
        writableDatabase.beginTransaction()
        try {
            messages.forEach { save(it, pending = false) }
            writableDatabase.setTransactionSuccessful()
        } finally {
            writableDatabase.endTransaction()
        }
    }

    @Synchronized
    fun all(): List<ChatMessage> {
        val result = mutableListOf<ChatMessage>()
        readableDatabase.rawQuery(
            "SELECT id,sender_id,body,message_type,created_at,pending,deleted_at,edited_at,reply_to FROM cached_messages ORDER BY created_at ASC",
            null
        ).use { cursor ->
            while (cursor.moveToNext()) {
                result += ChatMessage(
                    id = cursor.getString(0),
                    senderId = cursor.getString(1),
                    body = if (cursor.isNull(2)) null else LocalMessageCrypto.decrypt(cursor.getString(2)),
                    messageType = cursor.getString(3),
                    createdAt = cursor.getString(4),
                    pending = cursor.getInt(5) == 1,
                    deletedAt = if (cursor.isNull(6)) null else cursor.getString(6),
                    editedAt = if (cursor.isNull(7)) null else cursor.getString(7),
                    replyTo = if (cursor.isNull(8)) null else cursor.getString(8)
                )
            }
        }
        return result
    }

    @Synchronized
    fun pending(): List<ChatMessage> = all().filter { it.pending }

    @Synchronized
    fun markSent(id: String) {
        writableDatabase.update(
            "cached_messages",
            ContentValues().apply { put("pending", 0) },
            "id = ?",
            arrayOf(id)
        )
    }
}
