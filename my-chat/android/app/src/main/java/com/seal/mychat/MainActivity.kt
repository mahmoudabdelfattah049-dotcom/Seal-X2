package com.seal.mychat

import android.os.Bundle
import android.os.Build
import android.content.pm.PackageManager
import androidx.core.app.NotificationManagerCompat
import android.Manifest
import io.livekit.android.LiveKit
import io.livekit.android.events.RoomEvent
import io.livekit.android.events.collect
import io.livekit.android.renderer.SurfaceViewRenderer
import io.livekit.android.room.Room
import io.livekit.android.room.track.LocalVideoTrack
import io.livekit.android.room.track.Track
import io.livekit.android.room.track.VideoTrack
import androidx.compose.ui.viewinterop.AndroidView
import android.provider.OpenableColumns
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.PickVisualMediaRequest
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.AddAPhoto
import androidx.compose.material.icons.rounded.Favorite
import androidx.compose.material.icons.rounded.Lock
import io.github.jan.supabase.auth.auth
import io.github.jan.supabase.realtime.PostgresAction
import io.github.jan.supabase.realtime.postgresChangeFlow
import io.github.jan.supabase.realtime.realtime
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlinx.coroutines.launch
import java.time.Instant
import java.util.UUID

private val Ink = Color(0xFF10121B)
private val Panel = Color(0xFF1B1E2B)
private val Pink = Color(0xFFFF6B91)
private val Muted = Color(0xFF9CA3B8)

private val RetentionPolicyText = """
DATA AND PRIVACY NOTICE

This is a two-person messaging service. Messages and uploaded files are transmitted to and stored by the service provider on its Supabase backend. Original message content and earlier versions may remain in protected server records after a message is edited or removed from the chat screen. Uploaded media may also remain in protected storage. A device-local cache may retain recently synchronized chat content for offline access.

Both participants must agree before chat access is enabled. The service is not currently protected by audited end-to-end encryption; do not send information that requires that level of confidentiality.

Access is restricted by account authentication and database policies. No security measure can guarantee absolute protection. You may decline this policy and refrain from using the chat. Contact the app operator to ask about account access or privacy concerns.
""".trimIndent()

class MainActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        createMessageNotificationChannel(this)
        if (Build.VERSION.SDK_INT >= 33 &&
            checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED
        ) {
            requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), 701)
        }
        setContent { MyChatApp() }
    }
}

@Composable
private fun MyChatApp() {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val localStore = remember { LocalMessageStore(context) }
    var code by remember { mutableStateOf("") }
    var username by remember { mutableStateOf("") }
    var avatarUri by remember { mutableStateOf<android.net.Uri?>(null) }
    var stage by remember { mutableIntStateOf(0) }
    var busy by remember { mutableStateOf(false) }
    var status by remember { mutableStateOf("مساحة خاصة لشخصين") }
    var profile by remember { mutableStateOf<ChatProfile?>(null) }
    var messages by remember { mutableStateOf<List<ChatMessage>>(emptyList()) }
    var draft by remember { mutableStateOf("") }
    var consentChecked by remember { mutableStateOf(false) }
    var editingMessageId by remember { mutableStateOf<String?>(null) }
    var replyToMessageId by remember { mutableStateOf<String?>(null) }
    var searchQuery by remember { mutableStateOf("") }
    var reactions by remember { mutableStateOf<List<MessageReaction>>(emptyList()) }
    var pins by remember { mutableStateOf<List<MessagePin>>(emptyList()) }
    var readMessageIds by remember { mutableStateOf<Set<String>>(emptySet()) }
    var appearanceOpen by remember { mutableStateOf(false) }
    var callRoom by remember { mutableStateOf<Room?>(null) }
    var callVideo by remember { mutableStateOf(false) }
    var pendingCallVideo by remember { mutableStateOf(false) }
    val uiPrefs = remember { context.getSharedPreferences("mychat-ui", 0) }
    var accentColor by remember {
        mutableStateOf(Color(uiPrefs.getInt("accent", 0xFFFF6B91.toInt())))
    }
    var bubbleRadius by remember { mutableIntStateOf(uiPrefs.getInt("bubbleRadius", 18)) }
    var fontScale by remember { mutableFloatStateOf(uiPrefs.getFloat("fontScale", 1.0f)) }
    var chatSurface by remember { mutableStateOf(Color(uiPrefs.getInt("chatSurface", 0xFF10121B.toInt()))) }
    val visibleMessages = messages.filter {
        searchQuery.isBlank() || it.body.orEmpty().contains(searchQuery, ignoreCase = true)
    }

    val callPermissionLauncher = rememberLauncherForActivityResult(
        ActivityResultContracts.RequestMultiplePermissions()
    ) { grants ->
        val audioGranted = grants[Manifest.permission.RECORD_AUDIO] == true
        val cameraGranted = !pendingCallVideo || grants[Manifest.permission.CAMERA] == true
        if (audioGranted && cameraGranted) {
            scope.launch {
                busy = true
                status = "جاري الاتصال..."
                runCatching {
                    val credentials = MyChatBackend.getCallToken()
                    val room = LiveKit.create(context.applicationContext)
                    room.connect(credentials.serverUrl, credentials.token)
                    room.localParticipant.setMicrophoneEnabled(true)
                    if (pendingCallVideo) room.localParticipant.setCameraEnabled(true)
                    callRoom = room
                    callVideo = pendingCallVideo
                    status = "تم الاتصال"
                }.onFailure {
                    status = it.message ?: "تعذر بدء المكالمة؛ تحقق من إعداد خدمة الاتصال"
                }
                busy = false
            }
        } else {
            status = "يلزم السماح باستخدام الميكروفون" + if (pendingCallVideo) " والكاميرا" else ""
        }
    }

    val startCall: (Boolean) -> Unit = { video ->
        if (callRoom != null) {
            status = "هناك مكالمة جارية بالفعل"
        } else {
            pendingCallVideo = video
            val permissions = if (video) {
                arrayOf(Manifest.permission.RECORD_AUDIO, Manifest.permission.CAMERA)
            } else {
                arrayOf(Manifest.permission.RECORD_AUDIO)
            }
            callPermissionLauncher.launch(permissions)
        }
    }

    val attachmentPicker = rememberLauncherForActivityResult(ActivityResultContracts.GetContent()) { uri ->
        if (uri != null) {
            scope.launch {
                val senderId = profile?.userId ?: return@launch
                busy = true
                runCatching {
                    val mime = context.contentResolver.getType(uri) ?: "application/octet-stream"
                    val name = context.contentResolver.query(uri, null, null, null, null)?.use { cursor ->
                        val index = cursor.getColumnIndex(OpenableColumns.DISPLAY_NAME)
                        if (index >= 0 && cursor.moveToFirst()) cursor.getString(index) else "attachment"
                    } ?: "attachment"
                    val type = when {
                        mime.startsWith("image/") -> "image"
                        mime.startsWith("video/") -> "video"
                        mime.startsWith("audio/") -> "audio"
                        else -> "document"
                    }
                    val bytes = context.contentResolver.openInputStream(uri)?.use { it.readBytes() }
                        ?: error("تعذر قراءة الملف")
                    MyChatBackend.sendAttachment(senderId, name, mime, type, bytes)
                    localStore.saveAll(MyChatBackend.loadMessages())
                }.onSuccess {
                    messages = localStore.all()
                    status = "تم إرسال الملف"
                }.onFailure {
                    status = it.message ?: "تعذر إرسال الملف"
                }
                busy = false
            }
        }
    }

    val avatarPicker = rememberLauncherForActivityResult(
        contract = ActivityResultContracts.PickVisualMedia()
    ) { uri -> avatarUri = uri }

    LaunchedEffect(Unit) {
        messages = localStore.all()
        runCatching {
            val session = MyChatBackend.client.auth.currentSessionOrNull()
            if (session != null) {
                val user = MyChatBackend.client.auth.retrieveUserForCurrentSession()
                profile = runCatching { MyChatBackend.getProfile(user.id) }.getOrNull()
                if (profile != null) {
                    val consented = MyChatBackend.hasAcceptedRetention(user.id)
                    stage = if (consented) 2 else 3
                    if (consented) {
                        runCatching {
                            localStore.pending().forEach { pending ->
                                MyChatBackend.sendTextMessage(pending)
                                localStore.markSent(pending.id)
                            }
                            localStore.saveAll(MyChatBackend.loadMessages())
                        }
                        messages = localStore.all()
                    }
                }
            }
        }
    }

    LaunchedEffect(stage, profile?.userId) {
        val userId = profile?.userId ?: return@LaunchedEffect
        if (stage == 2) {
            runCatching {
                reactions = MyChatBackend.loadReactions()
                pins = MyChatBackend.loadPins()
                readMessageIds = MyChatBackend.loadReceipts()
                    .filter { it.userId != userId && it.readAt != null }
                    .map { it.messageId }.toSet()
            }
        }
    }

    LaunchedEffect(messages, stage, profile?.userId) {
        val userId = profile?.userId ?: return@LaunchedEffect
        if (stage == 2) {
            messages.filter { it.senderId != userId && it.deletedAt == null }.forEach { message ->
                runCatching { MyChatBackend.markRead(message.id, userId) }
            }
        }
    }

    LaunchedEffect(stage, profile?.userId) {
        if (stage == 2) {
            val userId = profile?.userId ?: return@LaunchedEffect
            val channel = MyChatBackend.client.realtime.channel("my-chat-live")
            val changes = channel.postgresChangeFlow<PostgresAction.Insert>(schema = "public") {
                table = "mc_messages"
            }
            try {
                MyChatBackend.client.realtime.connect()
                channel.join(blockUntilJoined = true)
                changes.collect {
                    runCatching { MyChatBackend.loadMessages() }.onSuccess { remote ->
                        val knownIds = localStore.all().map { it.id }.toSet()
                        remote.asSequence()
                            .filter { it.senderId != userId && it.deletedAt == null && it.id !in knownIds }
                            .forEach { showIncomingMessageNotification(context, it) }
                        localStore.saveAll(remote)
                        messages = localStore.all()
                    }
                }
            } finally {
                runCatching { channel.leave() }
            }
        }
    }

    MaterialTheme(colorScheme = darkColorScheme(
        background = Ink, surface = Panel, primary = accentColor,
        onBackground = Color.White, onSurface = Color.White
    )) {
        Box(
            Modifier.fillMaxSize().background(
                Brush.verticalGradient(listOf(chatSurface.copy(alpha = 0.94f), chatSurface, chatSurface.copy(alpha = 0.88f)))
            ).padding(22.dp),
            contentAlignment = Alignment.Center
        ) {
            Column(
                Modifier.fillMaxWidth().background(Panel, RoundedCornerShape(28.dp)).padding(24.dp),
                horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.spacedBy(16.dp)
            ) {
                Icon(Icons.Rounded.Favorite, null, tint = Pink, modifier = Modifier.size(42.dp))
                Text("My Chat", fontSize = 30.sp, fontWeight = FontWeight.Bold)
                when (stage) {
                    0 -> {
                        Text("محادثتكما في مكان واحد", color = Muted)
                        OutlinedTextField(
                            value = code,
                            onValueChange = { value -> code = value.filter(Char::isDigit).take(12) },
                            label = { Text("كود الدخول") },
                            singleLine = true,
                            keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Number),
                            modifier = Modifier.fillMaxWidth(),
                            leadingIcon = { Icon(Icons.Rounded.Lock, null) }
                        )
                        Button(
                            enabled = code.length == 12 && !busy,
                            onClick = {
                                scope.launch {
                                    busy = true
                                    status = "جاري تجهيز الحساب..."
                                    runCatching { MyChatBackend.ensureAnonymousSession() }
                                        .onSuccess { stage = 1; status = "أنشئ ملفك الشخصي" }
                                        .onFailure { status = it.message ?: "تعذر الاتصال" }
                                    busy = false
                                }
                            },
                            modifier = Modifier.fillMaxWidth(), shape = RoundedCornerShape(16.dp)
                        ) { Text(if (busy) "لحظة..." else "متابعة") }
                    }
                    1 -> {
                        Text("إنشاء الحساب", color = Muted)
                        OutlinedTextField(
                            value = username, onValueChange = { username = it.take(32) },
                            label = { Text("اسم المستخدم") }, singleLine = true,
                            modifier = Modifier.fillMaxWidth()
                        )
                        OutlinedButton(
                            onClick = {
                                avatarPicker.launch(PickVisualMediaRequest(ActivityResultContracts.PickVisualMedia.ImageOnly))
                            },
                            modifier = Modifier.fillMaxWidth()
                        ) {
                            Icon(Icons.Rounded.AddAPhoto, null)
                            Spacer(Modifier.width(8.dp))
                            Text(if (avatarUri == null) "اختيار صورة الملف الشخصي" else "تم اختيار الصورة")
                        }
                        TextButton(onClick = { stage = 0 }) { Text("تغيير كود الدخول") }
                        Button(
                            enabled = username.trim().length >= 2 && !busy,
                            onClick = {
                                scope.launch {
                                    busy = true
                                    status = "جاري إنشاء الحساب..."
                                    runCatching {
                                        val userId = MyChatBackend.ensureAnonymousSession()
                                        val avatarPath = avatarUri?.let { uri ->
                                            val bytes = context.contentResolver.openInputStream(uri)?.use { it.readBytes() }
                                                ?: error("تعذر قراءة الصورة")
                                            MyChatBackend.uploadAvatar(userId, bytes)
                                        }
                                        MyChatBackend.claimInvite(code, username.trim(), avatarPath)
                                        MyChatBackend.getProfile(userId)
                                    }.onSuccess {
                                        profile = it
                                        stage = 3
                                        status = "تم إنشاء الحساب"
                                    }.onFailure {
                                        status = it.message ?: "تعذر إنشاء الحساب"
                                    }
                                    busy = false
                                }
                            },
                            modifier = Modifier.fillMaxWidth(), shape = RoundedCornerShape(16.dp)
                        ) { Text(if (busy) "جاري الإنشاء..." else "إنشاء الحساب") }
                    }
                    3 -> {
                        Text("إعداد الخصوصية", fontSize = 21.sp, fontWeight = FontWeight.SemiBold)
                        Text(
                            RetentionPolicyText,
                            color = Muted, textAlign = TextAlign.Start
                        )
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Checkbox(checked = consentChecked, onCheckedChange = { consentChecked = it })
                            Text("I have read and agree to this data and privacy notice.")
                        }
                        Button(
                            enabled = consentChecked && !busy && profile != null,
                            onClick = {
                                val userId = profile?.userId ?: return@Button
                                scope.launch {
                                    busy = true
                                    runCatching {
                                        MyChatBackend.acceptRetention(userId)
                                        runCatching { MyChatBackend.loadMessages() }
                                            .onSuccess { localStore.saveAll(it) }
                                    }.onSuccess {
                                        stage = 2
                                        messages = localStore.all()
                                        status = "تم حفظ إعداد الخصوصية"
                                    }.onFailure {
                                        status = it.message ?: "تعذر حفظ الإعداد"
                                    }
                                    busy = false
                                }
                            },
                            modifier = Modifier.fillMaxWidth()
                        ) { Text(if (busy) "جارٍ الحفظ..." else "موافق ومتابعة") }
                    }
                    else -> {
                        Text("أهلًا ${profile?.username.orEmpty()}", fontSize = 21.sp, fontWeight = FontWeight.SemiBold)
                        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
                            Text("المحادثة", color = Muted)
                            Row {
                                TextButton(onClick = { appearanceOpen = true }) { Text("المظهر") }
                                TextButton(onClick = { startCall(false) }, enabled = !busy) { Text("صوت") }
                                TextButton(onClick = { startCall(true) }, enabled = !busy) { Text("فيديو") }
                                TextButton(onClick = {
                                scope.launch {
                                    runCatching {
                                        localStore.pending().forEach { pending ->
                                            MyChatBackend.sendTextMessage(pending)
                                            localStore.markSent(pending.id)
                                        }
                                        localStore.saveAll(MyChatBackend.loadMessages())
                                    }.onSuccess {
                                        messages = localStore.all()
                                        status = "تم تحديث المحادثة"
                                    }.onFailure {
                                        messages = localStore.all()
                                        status = "تعذر الاتصال؛ حاول التحديث مرة أخرى"
                                    }
                                }
                                }) { Text("تحديث") }
                            }
                        }
                        OutlinedTextField(
                            value = searchQuery,
                            onValueChange = { searchQuery = it },
                            modifier = Modifier.fillMaxWidth(),
                            singleLine = true,
                            label = { Text("بحث في المحادثة") }
                        )
                        if (replyToMessageId != null) {
                            val replied = messages.find { it.id == replyToMessageId }
                            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
                                Text("رد على: ${replied?.body.orEmpty().take(70)}", color = accentColor)
                                TextButton(onClick = { replyToMessageId = null }) { Text("إلغاء") }
                            }
                        }
                        LazyColumn(
                            modifier = Modifier.fillMaxWidth().heightIn(min = 120.dp, max = 360.dp),
                            verticalArrangement = Arrangement.spacedBy(8.dp)
                        ) {
                            items(visibleMessages, key = { it.id }) { message ->
                                val mine = message.senderId == profile?.userId
                                Row(
                                    Modifier.fillMaxWidth(),
                                    horizontalArrangement = if (mine) Arrangement.End else Arrangement.Start
                                ) {
                                    Column(
                                        Modifier.widthIn(max = 260.dp)
                                            .background(
                                                if (mine) Color(0xFF58334A) else Color(0xFF292D3D),
                                                RoundedCornerShape(bubbleRadius.dp)
                                            ).padding(horizontal = 14.dp, vertical = 10.dp)
                                    ) {
                                        message.replyTo?.let { replyId ->
                                            val quoted = messages.find { it.id == replyId }
                                            if (quoted != null) {
                                                Text("ردًا على: ${quoted.body.orEmpty().take(70)}", color = accentColor, fontSize = 10.sp)
                                            }
                                        }
                                        Text(
                                            if (message.deletedAt != null) "تم حذف الرسالة" else message.body.orEmpty(),
                                            color = if (message.deletedAt != null) Muted else Color.White,
                                            fontSize = (15f * fontScale).sp
                                        )
                                        val messageReactions = reactions.filter { it.messageId == message.id }
                                        if (messageReactions.isNotEmpty()) {
                                            Text(messageReactions.groupBy { it.emoji }.entries.joinToString("  ") { "${it.key} ${it.value.size}" }, color = accentColor, fontSize = 11.sp)
                                        }
                                        if (pins.any { it.messageId == message.id && it.userId == profile?.userId }) {
                                            Text("مثبتة لديك", color = accentColor, fontSize = 10.sp)
                                        }
                                        if (mine && message.id in readMessageIds) {
                                            Text("مقروءة", color = Muted, fontSize = 9.sp)
                                        }
                                        if (message.editedAt != null && message.deletedAt == null) {
                                            Text("تم التعديل", color = Muted, fontSize = 9.sp)
                                        }
                                        Text(
                                            if (mine) "أنت" else "الطرف الآخر",
                                            color = Muted, fontSize = 10.sp
                                        )
                                        if (message.deletedAt == null) {
                                            Row {
                                                TextButton(onClick = {
                                                    replyToMessageId = message.id
                                                    editingMessageId = null
                                                }) { Text("رد", fontSize = 10.sp) }
                                                TextButton(onClick = {
                                                    val userId = profile?.userId ?: return@TextButton
                                                    scope.launch {
                                                        runCatching {
                                                            MyChatBackend.toggleReaction(message.id, userId, "👍")
                                                            reactions = MyChatBackend.loadReactions()
                                                        }.onFailure { status = it.message ?: "تعذر إضافة التفاعل" }
                                                    }
                                                }) { Text("👍", fontSize = 10.sp) }
                                                TextButton(onClick = {
                                                    val userId = profile?.userId ?: return@TextButton
                                                    scope.launch {
                                                        runCatching {
                                                            MyChatBackend.togglePin(message.id, userId)
                                                            pins = MyChatBackend.loadPins()
                                                        }.onFailure { status = it.message ?: "تعذر تثبيت الرسالة" }
                                                    }
                                                }) { Text(if (pins.any { it.messageId == message.id && it.userId == profile?.userId }) "إلغاء التثبيت" else "تثبيت", fontSize = 10.sp) }
                                            }
                                        }
                                        if (mine && message.deletedAt == null) {
                                            Row {
                                                TextButton(onClick = {
                                                    editingMessageId = message.id
                                                    draft = message.body.orEmpty()
                                                }) { Text("تعديل", fontSize = 11.sp) }
                                                TextButton(onClick = {
                                                    scope.launch {
                                                        runCatching {
                                                            MyChatBackend.deleteMessage(message.id)
                                                            localStore.saveAll(MyChatBackend.loadMessages())
                                                        }.onSuccess {
                                                            messages = localStore.all()
                                                            status = "تم حذف الرسالة من المحادثة"
                                                        }.onFailure {
                                                            status = it.message ?: "تعذر حذف الرسالة"
                                                        }
                                                    }
                                                }) { Text("حذف", fontSize = 11.sp, color = Pink) }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                        OutlinedButton(
                            enabled = !busy && editingMessageId == null,
                            onClick = { attachmentPicker.launch("*/*") },
                            modifier = Modifier.fillMaxWidth()
                        ) { Text("إرفاق صورة أو فيديو أو ملف أو صوت") }
                        OutlinedTextField(
                            value = draft, onValueChange = { draft = it },
                            modifier = Modifier.fillMaxWidth(),
                            label = { Text(if (editingMessageId == null) "اكتب رسالة" else "تعديل الرسالة") },
                            maxLines = 4
                        )
                        if (editingMessageId != null) {
                            TextButton(onClick = {
                                editingMessageId = null
                                draft = ""
                            }) { Text("إلغاء التعديل") }
                        }
                        Button(
                            enabled = draft.isNotBlank() && !busy,
                            onClick = {
                                val textToSend = draft.trim()
                                val editingId = editingMessageId
                                if (editingId != null) {
                                    scope.launch {
                                        busy = true
                                        runCatching {
                                            MyChatBackend.editMessage(editingId, textToSend)
                                            localStore.saveAll(MyChatBackend.loadMessages())
                                        }.onSuccess {
                                            messages = localStore.all()
                                            draft = ""
                                            editingMessageId = null
                                            status = "تم تعديل الرسالة"
                                        }.onFailure {
                                            status = it.message ?: "تعذر تعديل الرسالة"
                                        }
                                        busy = false
                                    }
                                    return@Button
                                }
                                val senderId = profile?.userId ?: return@Button
                                val localMessage = ChatMessage(
                                    id = UUID.randomUUID().toString(),
                                    senderId = senderId,
                                    body = textToSend,
                                    messageType = "text",
                                    createdAt = Instant.now().toString(),
                                    pending = true,
                                    replyTo = replyToMessageId
                                )
                                scope.launch {
                                    busy = true
                                    localStore.save(localMessage, pending = true)
                                    messages = localStore.all()
                                    draft = ""
                                    replyToMessageId = null
                                    runCatching {
                                        MyChatBackend.sendTextMessage(localMessage)
                                        localStore.markSent(localMessage.id)
                                        localStore.saveAll(MyChatBackend.loadMessages())
                                    }.onSuccess {
                                        messages = localStore.all()
                                        status = "تم إرسال الرسالة"
                                    }.onFailure {
                                        messages = localStore.all()
                                        status = "تعذر الإرسال؛ الرسالة محفوظة محليًا، وستُعاد المحاولة عند التحديث أو فتح التطبيق"
                                    }
                                    busy = false
                                }
                            },
                            modifier = Modifier.fillMaxWidth()
                        ) { Text(if (editingMessageId == null) "إرسال" else "حفظ التعديل") }
                    }
                }
                callRoom?.let { activeRoom ->
                    LiveKitCallView(
                        room = activeRoom,
                        showVideo = callVideo,
                        onHangup = {
                            activeRoom.disconnect()
                            callRoom = null
                            callVideo = false
                            status = "انتهت المكالمة"
                        }
                    )
                }
                if (appearanceOpen) {
                    AlertDialog(
                        onDismissRequest = { appearanceOpen = false },
                        title = { Text("تخصيص المظهر") },
                        text = {
                            Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                                Text("لون الواجهة")
                                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                                    listOf(
                                        Color(0xFFFF6B91), Color(0xFF55B7D5),
                                        Color(0xFF8BCF9B), Color(0xFFB69CFF),
                                        Color(0xFFFFB45C)
                                    ).forEach { tone ->
                                        Button(
                                            onClick = {
                                                accentColor = tone
                                                uiPrefs.edit().putInt("accent", tone.value.toLong().toInt()).apply()
                                            },
                                            colors = ButtonDefaults.buttonColors(containerColor = tone),
                                            contentPadding = PaddingValues(0.dp),
                                            modifier = Modifier.size(34.dp)
                                        ) {}
                                    }
                                }
                                Text("لون خلفية المحادثة")
                                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                                    listOf(
                                        Color(0xFF10121B), Color(0xFF172333),
                                        Color(0xFF24202E), Color(0xFF182A25)
                                    ).forEach { tone ->
                                        Button(
                                            onClick = {
                                                chatSurface = tone
                                                uiPrefs.edit().putInt("chatSurface", tone.value.toLong().toInt()).apply()
                                            },
                                            colors = ButtonDefaults.buttonColors(containerColor = tone),
                                            contentPadding = PaddingValues(0.dp),
                                            modifier = Modifier.size(34.dp)
                                        ) {}
                                    }
                                }
                                Text("استدارة الفقاعات: $bubbleRadius")
                                Slider(
                                    value = bubbleRadius.toFloat(),
                                    onValueChange = {
                                        bubbleRadius = it.toInt()
                                        uiPrefs.edit().putInt("bubbleRadius", bubbleRadius).apply()
                                    },
                                    valueRange = 8f..28f
                                )
                                Text("حجم الخط: ${(fontScale * 100).toInt()}%")
                                Slider(
                                    value = fontScale,
                                    onValueChange = {
                                        fontScale = it
                                        uiPrefs.edit().putFloat("fontScale", fontScale).apply()
                                    },
                                    valueRange = 0.85f..1.25f
                                )
                            }
                        },
                        confirmButton = {
                            TextButton(onClick = { appearanceOpen = false }) { Text("تم") }
                        }
                    )
                }
                if (status.isNotBlank()) {
                    Text(status, color = Muted, textAlign = TextAlign.Center, fontSize = 12.sp)
                }
            }
        }
    }
}

@Composable
private fun LiveKitCallView(
    room: Room,
    showVideo: Boolean,
    onHangup: () -> Unit
) {
    val context = LocalContext.current
    val remoteRenderer = remember(room) { SurfaceViewRenderer(context) }
    val localRenderer = remember(room) { SurfaceViewRenderer(context) }

    LaunchedEffect(room, showVideo) {
        if (showVideo) {
            room.initVideoRenderer(remoteRenderer)
            room.initVideoRenderer(localRenderer)
            room.events.collect { event ->
                if (event is RoomEvent.TrackSubscribed) {
                    val subscribedTrack = event.track
                    if (subscribedTrack is VideoTrack) {
                        subscribedTrack.addRenderer(remoteRenderer)
                    }
                }
            }
        }
    }

    DisposableEffect(room) {
        onDispose {
            runCatching { remoteRenderer.release() }
            runCatching { localRenderer.release() }
        }
    }

    if (showVideo) {
        LaunchedEffect(room) {
            val remoteTrack = room.remoteParticipants.values.firstOrNull()
                ?.getTrackPublication(Track.Source.CAMERA)?.track as? VideoTrack
            remoteTrack?.addRenderer(remoteRenderer)
            val localTrack = room.localParticipant
                .getTrackPublication(Track.Source.CAMERA)?.track as? LocalVideoTrack
            localTrack?.addRenderer(localRenderer)
        }
        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            AndroidView(factory = { remoteRenderer }, modifier = Modifier.weight(1f).height(150.dp))
            AndroidView(factory = { localRenderer }, modifier = Modifier.weight(1f).height(150.dp))
        }
    } else {
        Text("مكالمة صوتية جارية", color = Pink)
    }
    Button(onClick = onHangup, colors = ButtonDefaults.buttonColors(containerColor = Color(0xFFB3261E))) {
        Text("إنهاء المكالمة")
    }
}
