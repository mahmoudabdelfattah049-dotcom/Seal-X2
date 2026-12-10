package com.seal.mychat

import android.Manifest
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.ContextCompat

private const val MESSAGE_CHANNEL_ID = "my_chat_messages"

fun createMessageNotificationChannel(context: Context) {
    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
        val channel = NotificationChannel(
            MESSAGE_CHANNEL_ID,
            "رسائل My Chat",
            NotificationManager.IMPORTANCE_HIGH
        ).apply {
            description = "إشعارات الرسائل الجديدة"
        }
        context.getSystemService(NotificationManager::class.java)
            .createNotificationChannel(channel)
    }
}

fun showIncomingMessageNotification(context: Context, message: ChatMessage) {
    if (Build.VERSION.SDK_INT >= 33 &&
        ContextCompat.checkSelfPermission(context, Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED
    ) return

    val openApp = PendingIntent.getActivity(
        context,
        702,
        Intent(context, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP
        },
        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
    )

    val text = when (message.messageType) {
        "image" -> "صورة جديدة"
        "video" -> "فيديو جديد"
        "audio" -> "رسالة صوتية جديدة"
        "document" -> "ملف جديد"
        else -> "وصلتك رسالة جديدة"
    }

    val notification = NotificationCompat.Builder(context, MESSAGE_CHANNEL_ID)
        .setSmallIcon(android.R.drawable.ic_dialog_email)
        .setContentTitle("My Chat")
        .setContentText(text)
        .setCategory(NotificationCompat.CATEGORY_MESSAGE)
        .setPriority(NotificationCompat.PRIORITY_HIGH)
        .setAutoCancel(true)
        .setContentIntent(openApp)
        .build()

    NotificationManagerCompat.from(context).notify(message.id.hashCode(), notification)
}
