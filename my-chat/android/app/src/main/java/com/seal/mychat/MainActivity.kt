package com.seal.mychat

import android.os.Bundle
import android.media.MediaRecorder
import android.media.MediaPlayer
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
import androidx.compose.ui.draw.clip
import androidx.compose.ui.layout.ContentScale
import coil.compose.AsyncImage
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.AddAPhoto
import androidx.compose.material.icons.rounded.Favorite
import androidx.compose.material.icons.rounded.Lock
import androidx.compose.material.icons.rounded.Mic
import androidx.compose.material.icons.rounded.Stop
import androidx.compose.material.icons.rounded.Send
import androidx.compose.material.icons.rounded.AttachFile
import androidx.compose.material.icons.rounded.PlayArrow
import androidx.compose.material.icons.rounded.Pause
import androidx.compose.material.icons.rounded.Call
import androidx.compose.material.icons.rounded.Videocam
import androidx.compose.material.icons.rounded.Refresh
import androidx.compose.material.icons.rounded.Key
import androidx.compose.material.icons.rounded.Palette
import androidx.compose.material.icons.rounded.Image
import androidx.compose.material.icons.rounded.Close
import io.github.jan.supabase.auth.auth
import io.github.jan.supabase.realtime.PostgresAction
import io.github.jan.supabase.realtime.channel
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
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.withContext
import kotlinx.coroutines.flow.merge
import java.io.File
import java.time.Instant
import java.util.UUID
import androidx.security.crypto.EncryptedSharedPreferences
import androidx.security.crypto.MasterKey

private val Ink = Color(0xFF10121B)
private val Panel = Color(0xFF1B1E2B)
private val Pink = Color(0xFFFF6B91)
private val Muted = Color(0xFF9CA3B8)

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
    var attachments by remember { mutableStateOf<List<ChatAttachment>>(emptyList()) }
    var downloadPayload by remember { mutableStateOf<ByteArray?>(null) }
    var draft by remember { mutableStateOf("") }
    var accountCodeDialog by remember { mutableStateOf(false) }
    var voiceRecorder by remember { mutableStateOf<MediaRecorder?>(null) }
    var voiceFile by remember { mutableStateOf<File?>(null) }
    var isRecordingVoice by remember { mutableStateOf(false) }
    var accountCodeInput by remember { mutableStateOf("") }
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
    var chatSurface by remember { mutableStateOf(Color(uiPrefs.getInt("chatSurface", Color.White.value.toLong().toInt()))) }
    var backgroundImagePath by remember { mutableStateOf(uiPrefs.getString("backgroundImagePath", null)) }
    val messageListState = rememberLazyListState()
    val visibleMessages = messages.filter {
        searchQuery.isBlank() || it.body.orEmpty().contains(searchQuery, ignoreCase = true)
    }

    val voicePermissionLauncher = rememberLauncherForActivityResult(
        ActivityResultContracts.RequestPermission()
    ) { granted ->
        if (granted) {
            runCatching {
                val (recorder, file) = beginVoiceRecording(context)
                voiceRecorder = recorder
                voiceFile = file
                isRecordingVoice = true
                status = "جاري تسجيل الرسالة الصوتية… اضغط إيقاف عند الانتهاء"
            }.onFailure { status = it.message ?: "تعذر بدء التسجيل" }
        } else {
            status = "اسمح باستخدام الميكروفون لتسجيل رسالة صوتية"
        }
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
                    val bytes = readAttachmentInput(context, uri)
                    MyChatBackend.sendAttachment(senderId, name, mime, type, bytes)
                    localStore.saveAll(MyChatBackend.loadMessages())
                    attachments = MyChatBackend.loadAttachments()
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

    val documentSaveLauncher = rememberLauncherForActivityResult(
        ActivityResultContracts.CreateDocument("*/*")
    ) { uri ->
        val bytes = downloadPayload
        downloadPayload = null
        if (uri != null && bytes != null) {
            scope.launch {
                runCatching {
                    withContext(Dispatchers.IO) {
                        context.contentResolver.openOutputStream(uri)?.use { it.write(bytes) }
                            ?: error("تعذر فتح مكان حفظ الملف")
                    }
                }.onSuccess {
                    status = "تم حفظ الملف على الجهاز"
                }.onFailure {
                    status = it.message ?: "تعذر حفظ الملف"
                }
            }
        }
    }

    val saveAttachment: (ChatAttachment, String) -> Unit = { attachment, fileName ->
        scope.launch {
            runCatching {
                val bytes = cachedAttachmentBytes(context, attachment)
                downloadPayload = bytes
                documentSaveLauncher.launch(fileName.ifBlank { "attachment" })
            }.onFailure {
                status = it.message ?: "تعذر تنزيل المرفق"
            }
        }
    }

    val wallpaperPicker = rememberLauncherForActivityResult(ActivityResultContracts.GetContent()) { uri ->
        if (uri != null) {
            scope.launch {
                runCatching {
                    val target = File(context.filesDir, "chat-wallpaper/background-${System.currentTimeMillis()}.img")
                    target.parentFile?.mkdirs()
                    withContext(Dispatchers.IO) {
                        context.contentResolver.openInputStream(uri)?.use { input ->
                            target.outputStream().use { output -> input.copyTo(output) }
                        } ?: error("تعذر قراءة الصورة")
                    }
                    backgroundImagePath = target.absolutePath
                    uiPrefs.edit().putString("backgroundImagePath", target.absolutePath).apply()
                }.onFailure { status = it.message ?: "تعذر تعيين الخلفية" }
            }
        }
    }

    val avatarPicker = rememberLauncherForActivityResult(
        contract = ActivityResultContracts.PickVisualMedia()
    ) { uri -> avatarUri = uri }

    LaunchedEffect(Unit) {
        messages = localStore.all()
        runCatching {
            MyChatBackend.client.auth.awaitInitialization()
            var userId = MyChatBackend.client.auth.currentUserOrNull()?.id
            val savedCode = AccountCodeVault.read(context)
            if (userId == null && !savedCode.isNullOrBlank()) {
                userId = MyChatBackend.ensureAnonymousSession()
                check(MyChatBackend.recoverInvite(savedCode)) {
                    "تعذر استعادة الحساب بالكود المحفوظ؛ استخدم كود الحساب يدويًا"
                }
            }
            if (userId != null) {
                profile = MyChatBackend.getProfile(userId)
                stage = 2
                accountCodeInput = savedCode.orEmpty()
                localStore.pending().forEach { pending ->
                    runCatching { MyChatBackend.sendTextMessage(pending); localStore.markSent(pending.id) }
                }
                runCatching {
                    localStore.saveAll(MyChatBackend.loadMessages())
                    attachments = MyChatBackend.loadAttachments()
                }
                messages = localStore.all()
            }
        }.onFailure {
            status = it.message ?: "تعذر استعادة تسجيل الدخول؛ يمكنك إعادة المحاولة"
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
                attachments = MyChatBackend.loadAttachments()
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
            val channel = MyChatBackend.client.realtime.channel("my-chat-live") {}
            val messageChanges = channel.postgresChangeFlow<PostgresAction>(schema = "public") {
                table = "mc_messages"
            }
            val attachmentChanges = channel.postgresChangeFlow<PostgresAction>(schema = "public") {
                table = "mc_attachments"
            }
            val changes = merge(messageChanges, attachmentChanges)
            try {
                MyChatBackend.client.realtime.connect()
                channel.subscribe(blockUntilSubscribed = true)
                changes.collect {
                    // The attachment row is inserted immediately after its message row.
                    delay(350)
                    runCatching {
                        val remote = MyChatBackend.loadMessages()
                        val remoteAttachments = MyChatBackend.loadAttachments()
                        val knownIds = localStore.all().map { it.id }.toSet()
                        remote.asSequence()
                            .filter { it.senderId != userId && it.deletedAt == null && it.id !in knownIds }
                            .forEach { showIncomingMessageNotification(context, it) }
                        localStore.saveAll(remote)
                        messages = localStore.all()
                        attachments = remoteAttachments
                    }.onFailure {
                        status = "تعذر تحديث المحادثة؛ تحقق من الاتصال ثم أعد فتحها"
                    }
                }
            } finally {
                runCatching { MyChatBackend.client.realtime.removeChannel(channel) }
            }
        }
    }

    LaunchedEffect(messages.size, stage) {
        if (stage == 2 && messages.isNotEmpty()) messageListState.animateScrollToItem(messages.lastIndex)
    }

    MaterialTheme(colorScheme = lightColorScheme(
        background = Color.White, surface = Color.White, primary = Color(0xFF128C7E),
        onBackground = Color(0xFF18212B), onSurface = Color(0xFF18212B)
    )) {
        Box(
            Modifier.fillMaxSize().background(Color.White),
            contentAlignment = Alignment.TopCenter
        ) {
            if (!backgroundImagePath.isNullOrBlank()) {
                AsyncImage(
                    model = File(backgroundImagePath!!),
                    contentDescription = "خلفية المحادثة",
                    contentScale = ContentScale.Crop,
                    modifier = Modifier.fillMaxSize()
                )
            }
            Column(
                Modifier.fillMaxSize().background(
                    if (backgroundImagePath.isNullOrBlank()) Color.White else Color.White.copy(alpha = 0.18f)
                ),
                horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.spacedBy(0.dp)
            ) {
                if (stage != 2) {
                    Icon(Icons.Rounded.Favorite, null, tint = Pink, modifier = Modifier.padding(top = 36.dp).size(38.dp))
                    Text("My Chat", fontSize = 28.sp, fontWeight = FontWeight.Bold, modifier = Modifier.padding(top = 8.dp, bottom = 18.dp))
                }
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
                                    runCatching {
                                        val userId = MyChatBackend.ensureAnonymousSession()
                                        val recovered = MyChatBackend.recoverInvite(code)
                                        if (recovered) {
                                            profile = MyChatBackend.getProfile(userId)
                                            AccountCodeVault.save(context, code)
                                            stage = 2
                                            localStore.saveAll(MyChatBackend.loadMessages())
                                            attachments = MyChatBackend.loadAttachments()
                                            messages = localStore.all()
                                            status = "مرحبًا بعودتك ${profile?.username.orEmpty()}"
                                        } else {
                                            stage = 1
                                            status = "أنشئ ملفك الشخصي"
                                        }
                                    }.onFailure { status = it.message ?: "تعذر الاتصال" }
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
                                        AccountCodeVault.save(context, code)
                                        stage = 2
                                        runCatching {
                                            localStore.saveAll(MyChatBackend.loadMessages())
                                            attachments = MyChatBackend.loadAttachments()
                                            messages = localStore.all()
                                        }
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
                    else -> {
                        Row(
                            Modifier.fillMaxWidth().background(Color.White.copy(alpha = 0.96f)).padding(horizontal = 10.dp, vertical = 6.dp),
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(8.dp)
                        ) {
                            Box(Modifier.size(42.dp).background(accentColor.copy(alpha = 0.18f), RoundedCornerShape(50)), contentAlignment = Alignment.Center) {
                                Icon(Icons.Rounded.Favorite, null, tint = accentColor, modifier = Modifier.size(22.dp))
                            }
                            Column(Modifier.weight(1f)) {
                                Text(profile?.username.orEmpty(), color = Color(0xFF18212B), fontSize = 16.sp, fontWeight = FontWeight.SemiBold, maxLines = 1)
                                Text("محادثة خاصة", color = Color(0xFF128C7E), fontSize = 11.sp)
                            }
                            IconButton(onClick = { accountCodeDialog = true }) { Icon(Icons.Rounded.Key, "كود حسابي", tint = Muted) }
                            IconButton(onClick = { appearanceOpen = true }) { Icon(Icons.Rounded.Palette, "المظهر", tint = Muted) }
                            IconButton(onClick = { startCall(false) }, enabled = !busy) { Icon(Icons.Rounded.Call, "مكالمة صوتية", tint = Muted) }
                            IconButton(onClick = { startCall(true) }, enabled = !busy) { Icon(Icons.Rounded.Videocam, "مكالمة فيديو", tint = Muted) }
                            IconButton(onClick = {
                                scope.launch {
                                    runCatching {
                                        localStore.pending().forEach { pending ->
                                            MyChatBackend.sendTextMessage(pending)
                                            localStore.markSent(pending.id)
                                        }
                                        localStore.saveAll(MyChatBackend.loadMessages())
                                        attachments = MyChatBackend.loadAttachments()
                                    }.onSuccess {
                                        messages = localStore.all()
                                        status = "تم تحديث المحادثة"
                                    }.onFailure {
                                        messages = localStore.all()
                                        status = "تعذر الاتصال؛ حاول التحديث مرة أخرى"
                                    }
                                }
                            }) { Icon(Icons.Rounded.Refresh, "تحديث", tint = Muted) }
                        }
                        if (searchQuery.isNotBlank()) {
                            OutlinedTextField(
                                value = searchQuery,
                                onValueChange = { searchQuery = it },
                                modifier = Modifier.fillMaxWidth().padding(horizontal = 12.dp, vertical = 4.dp),
                                singleLine = true,
                                label = { Text("بحث في المحادثة") }
                            )
                        }
                        if (replyToMessageId != null) {
                            val replied = messages.find { it.id == replyToMessageId }
                            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
                                Text("رد على: ${replied?.body.orEmpty().take(70)}", color = accentColor)
                                TextButton(onClick = { replyToMessageId = null }) { Text("إلغاء") }
                            }
                        }
                        LazyColumn(
                            state = messageListState,
                            modifier = Modifier.fillMaxWidth().weight(1f).padding(horizontal = 10.dp, vertical = 8.dp),
                            verticalArrangement = Arrangement.spacedBy(8.dp)
                        ) {
                            items(visibleMessages, key = { it.id }) { message ->
                                val mine = message.senderId == profile?.userId
                                Row(
                                    Modifier.fillMaxWidth(),
                                    horizontalArrangement = if (mine) Arrangement.End else Arrangement.Start
                                ) {
                                    Column(
                                        Modifier.widthIn(max = 340.dp).fillMaxWidth(0.86f)
                                            .background(
                                                if (mine) Color(0xFFD9FDD3) else Color(0xFFF1F3F5),
                                                RoundedCornerShape(topStart = 18.dp, topEnd = 18.dp, bottomStart = if (mine) 18.dp else 5.dp, bottomEnd = if (mine) 5.dp else 18.dp)
                                            ).padding(horizontal = 14.dp, vertical = 10.dp)
                                    ) {
                                        message.replyTo?.let { replyId ->
                                            val quoted = messages.find { it.id == replyId }
                                            if (quoted != null) {
                                                Text("ردًا على: ${quoted.body.orEmpty().take(70)}", color = accentColor, fontSize = 10.sp)
                                            }
                                        }
                                        if (message.deletedAt != null) {
                                            Text("تم حذف الرسالة", color = Muted, fontSize = (15f * fontScale).sp)
                                        } else if (message.messageType == "text" || message.messageType == "system") {
                                            Text(message.body.orEmpty(), color = Color(0xFF18212B), fontSize = (16f * fontScale).sp, modifier = Modifier.fillMaxWidth())
                                        } else {
                                            val attachment = attachments.firstOrNull {
                                                it.messageId == message.id && it.deletedAt == null
                                            }
                                            if (attachment != null) {
                                                AttachmentMessageView(
                                                    attachment = attachment,
                                                    fileName = message.body.orEmpty(),
                                                    onDownload = { saveAttachment(attachment, message.body.orEmpty()) }
                                                )
                                            } else {
                                                Text(
                                                    "المرفق: ${message.body.orEmpty()}\nجاري تحميل بيانات الملف...",
                                                    color = Muted,
                                                    fontSize = 12.sp
                                                )
                                            }
                                        }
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
                                        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.End) {
                                            Text(
                                                if (mine && message.id in readMessageIds) "✓✓" else if (mine) "✓" else "",
                                                color = if (message.id in readMessageIds) Color(0xFF80D7FF) else Muted,
                                                fontSize = 9.sp
                                            )
                                        }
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
                        Row(
                            Modifier.fillMaxWidth()
                                .background(Color.White.copy(alpha = 0.98f))
                                .padding(horizontal = 6.dp, vertical = 6.dp),
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(4.dp)
                        ) {
                            IconButton(
                                enabled = !busy && editingMessageId == null && !isRecordingVoice,
                                onClick = { attachmentPicker.launch("*/*") }
                            ) {
                                Icon(Icons.Rounded.AttachFile, "إرفاق ملف", tint = Color(0xFF53616B))
                            }
                            OutlinedTextField(
                                value = draft,
                                onValueChange = { draft = it },
                                modifier = Modifier.weight(1f),
                                placeholder = { Text("اكتب رسالة…", color = Color(0xFF7A858F)) },
                                maxLines = 4,
                                shape = RoundedCornerShape(24.dp),
                                colors = OutlinedTextFieldDefaults.colors(
                                    focusedTextColor = Color(0xFF18212B),
                                    unfocusedTextColor = Color(0xFF18212B),
                                    focusedBorderColor = Color(0xFF128C7E),
                                    unfocusedBorderColor = Color(0xFFB8C1C8),
                                    cursorColor = Color(0xFF128C7E),
                                    focusedContainerColor = Color.White,
                                    unfocusedContainerColor = Color.White
                                )
                            )
                            IconButton(
                                enabled = !busy,
                                onClick = {
                                    if (!isRecordingVoice) {
                                        voicePermissionLauncher.launch(Manifest.permission.RECORD_AUDIO)
                                    } else {
                                        val recorder = voiceRecorder
                                        val file = voiceFile
                                        voiceRecorder = null
                                        isRecordingVoice = false
                                        runCatching {
                                            recorder?.stop()
                                            recorder?.release()
                                            require(file != null && file.exists() && file.length() > 0) { "التسجيل فارغ" }
                                            scope.launch {
                                                busy = true
                                                runCatching {
                                                    val bytes = withContext(Dispatchers.IO) { file.readBytes() }
                                                    val senderId = profile?.userId ?: error("الحساب غير جاهز")
                                                    MyChatBackend.sendAttachment(senderId, "رسالة صوتية.m4a", "audio/mp4", "audio", bytes)
                                                    localStore.saveAll(MyChatBackend.loadMessages())
                                                    attachments = MyChatBackend.loadAttachments()
                                                    messages = localStore.all()
                                                    file.delete()
                                                }.onSuccess { status = "تم إرسال الرسالة الصوتية" }
                                                    .onFailure { status = it.message ?: "تعذر إرسال الرسالة الصوتية" }
                                                busy = false
                                            }
                                        }.onFailure {
                                            runCatching { recorder?.release() }
                                            file?.delete()
                                            status = it.message ?: "تعذر إنهاء التسجيل"
                                        }
                                    }
                                }
                            ) {
                                Icon(
                                    if (isRecordingVoice) Icons.Rounded.Stop else Icons.Rounded.Mic,
                                    if (isRecordingVoice) "إيقاف وإرسال التسجيل" else "تسجيل رسالة صوتية",
                                    tint = if (isRecordingVoice) Color(0xFFD64545) else Color(0xFF128C7E)
                                )
                            }
                            IconButton(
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
                                            }.onFailure { status = it.message ?: "تعذر تعديل الرسالة" }
                                            busy = false
                                        }
                                    } else {
                                        val senderId = profile?.userId ?: return@IconButton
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
                                                status = "تعذر الإرسال؛ الرسالة محفوظة محليًا"
                                            }
                                            busy = false
                                        }
                                    }
                                }
                            ) {
                                Icon(Icons.Rounded.Send, "إرسال الرسالة", tint = Color.White,
                                    modifier = Modifier.background(Color(0xFF128C7E), RoundedCornerShape(50.dp)).padding(9.dp))
                            }
                        }
                        if (isRecordingVoice) Icons.Rounded.Stop else Icons.Rounded.Mic,
                                        if (isRecordingVoice) "إيقاف وإرسال التسجيل" else "تسجيل رسالة صوتية",
                                        tint = if (isRecordingVoice) Color(0xFFFF6B6B) else accentColor
                                    )
                                }
                            } else {
                                IconButton(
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
                                                }.onFailure { status = it.message ?: "تعذر تعديل الرسالة" }
                                                busy = false
                                            }
                                        } else {
                                            val senderId = profile?.userId ?: return@IconButton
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
                                                    status = "تعذر الإرسال؛ الرسالة محفوظة محليًا"
                                                }
                                                busy = false
                                            }
                                        }
                                    }
                                ) { Icon(Icons.Rounded.Send, "إرسال", tint = accentColor) }
                        }
                        if (isRecordingVoice) {
                            Text("● جاري تسجيل رسالة صوتية — اضغط زر الإيقاف لإرسالها", color = Color(0xFFFF7777), fontSize = 12.sp, modifier = Modifier.padding(bottom = 4.dp))
                        }
                        if (editingMessageId != null) {
                            TextButton(onClick = {
                                editingMessageId = null
                                draft = ""
                            }) { Text("إلغاء التعديل") }
                        }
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
                if (accountCodeDialog) {
                    AlertDialog(
                        onDismissRequest = { accountCodeDialog = false },
                        title = { Text("كود حسابك") },
                        text = {
                            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                                val savedCode = AccountCodeVault.read(context)
                                if (savedCode != null) {
                                    Text("احتفظ بهذا الكود؛ يمكنك استخدامه لاستعادة حسابك على هاتف آخر.")
                                    Text(savedCode, color = Pink, fontSize = 22.sp, fontWeight = FontWeight.Bold)
                                } else {
                                    Text("أدخل كود الدعوة الأصلي لحفظه على هذا الهاتف. ستحتاج إليه عند الانتقال لهاتف آخر.")
                                    OutlinedTextField(
                                        value = accountCodeInput,
                                        onValueChange = { accountCodeInput = it.filter(Char::isDigit).take(12) },
                                        label = { Text("كود الدخول المكوّن من 12 رقمًا") },
                                        keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Number),
                                        singleLine = true
                                    )
                                }
                            }
                        },
                        confirmButton = {
                            TextButton(onClick = {
                                if (AccountCodeVault.read(context) == null && accountCodeInput.length == 12) {
                                    AccountCodeVault.save(context, accountCodeInput)
                                }
                                accountCodeDialog = false
                            }) { Text(if (AccountCodeVault.read(context) == null) "حفظ" else "تم") }
                        },
                        dismissButton = {
                            TextButton(onClick = { accountCodeDialog = false }) { Text("إغلاق") }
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
                                Text("الخلفية الافتراضية: بيضاء")
                                OutlinedButton(onClick = { wallpaperPicker.launch("image/*") }, modifier = Modifier.fillMaxWidth()) {
                                    Icon(Icons.Rounded.Image, null)
                                    Spacer(Modifier.width(8.dp))
                                    Text("اختيار صورة من الجهاز")
                                }
                                if (!backgroundImagePath.isNullOrBlank()) {
                                    TextButton(onClick = {
                                        backgroundImagePath = null
                                        uiPrefs.edit().remove("backgroundImagePath").apply()
                                    }) { Icon(Icons.Rounded.Close, null); Text("إزالة الصورة والعودة للأبيض") }
                                }
                                Text("لون خلفية احتياطي")
                                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                                    listOf(
                                        Color.White, Color(0xFFF4F7F8),
                                        Color(0xFFFFF8F0), Color(0xFFF0F5FF)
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
                    Text(status, color = Color(0xFF59656F), textAlign = TextAlign.Center, fontSize = 12.sp, modifier = Modifier.fillMaxWidth().background(Color.White.copy(alpha = 0.94f)).padding(vertical = 3.dp))
                }
            }
        }
    }
}


private fun beginVoiceRecording(context: android.content.Context): Pair<MediaRecorder, File> {
    val file = File(context.cacheDir, "voice-${UUID.randomUUID()}.m4a")
    val recorder = if (Build.VERSION.SDK_INT >= 31) MediaRecorder(context) else MediaRecorder()
    recorder.setAudioSource(MediaRecorder.AudioSource.MIC)
    recorder.setOutputFormat(MediaRecorder.OutputFormat.MPEG_4)
    recorder.setAudioEncoder(MediaRecorder.AudioEncoder.AAC)
    recorder.setAudioEncodingBitRate(96000)
    recorder.setAudioSamplingRate(44100)
    recorder.setOutputFile(file.absolutePath)
    recorder.prepare()
    recorder.start()
    return recorder to file
}


private suspend fun readAttachmentInput(
    context: android.content.Context,
    uri: android.net.Uri
): ByteArray = withContext(Dispatchers.IO) {
    val output = java.io.ByteArrayOutputStream()
    val input = context.contentResolver.openInputStream(uri)
        ?: error("تعذر قراءة الملف")
    input.use { stream ->
        val buffer = ByteArray(8192)
        var total = 0
        while (true) {
            val count = stream.read(buffer)
            if (count < 0) break
            total += count
            require(total <= 25 * 1024 * 1024) {
                "حجم الملف يجب ألا يتجاوز 25 ميجابايت"
            }
            output.write(buffer, 0, count)
        }
    }
    output.toByteArray()
}

private suspend fun cachedAttachmentBytes(
    context: android.content.Context,
    attachment: ChatAttachment
): ByteArray {
    val cacheDirectory = File(context.filesDir, "mychat-media")
    val cacheName = attachment.id.filter { it.isLetterOrDigit() || it == '-' } + ".bin"
    val cacheFile = File(cacheDirectory, cacheName)
    if (cacheFile.isFile) {
        val cached = withContext(Dispatchers.IO) { cacheFile.readBytes() }
        if (cached.isNotEmpty() && cached.size.toLong() == attachment.byteSize) {
            return cached
        }
        withContext(Dispatchers.IO) { cacheFile.delete() }
    }

    val bytes = MyChatBackend.downloadAttachment(attachment.objectPath)
    require(bytes.isNotEmpty() && bytes.size.toLong() == attachment.byteSize) {
        "الملف الذي تم تنزيله غير مكتمل؛ أعد المحاولة"
    }
    withContext(Dispatchers.IO) {
        cacheDirectory.mkdirs()
        cacheFile.outputStream().use { it.write(bytes) }
    }
    return bytes
}

@Composable
private fun AttachmentMessageView(
    attachment: ChatAttachment,
    fileName: String,
    onDownload: () -> Unit
) {
    val context = LocalContext.current
    var imageBytes by remember(attachment.id) { mutableStateOf<ByteArray?>(null) }
    var loading by remember(attachment.id) { mutableStateOf(false) }
    var loadError by remember(attachment.id) { mutableStateOf<String?>(null) }
    var imageDecodeFailed by remember(attachment.id) { mutableStateOf(false) }
    var retryKey by remember(attachment.id) { mutableIntStateOf(0) }

    val audioScope = rememberCoroutineScope()
    var audioPlayer by remember(attachment.id) { mutableStateOf<MediaPlayer?>(null) }
    var audioPlaying by remember(attachment.id) { mutableStateOf(false) }
    DisposableEffect(attachment.id) {
        onDispose { runCatching { audioPlayer?.release() }; audioPlayer = null }
    }

    if (attachment.mimeType.startsWith("image/")) {
        LaunchedEffect(attachment.id, retryKey) {
            loading = true
            loadError = null
            imageDecodeFailed = false
            imageBytes = null
            runCatching { cachedAttachmentBytes(context, attachment) }
                .onSuccess { imageBytes = it }
                .onFailure { loadError = it.message ?: "تعذر تحميل الصورة" }
            loading = false
        }
        if (imageBytes != null && !imageDecodeFailed) {
            AsyncImage(
                model = imageBytes,
                contentDescription = fileName,
                contentScale = ContentScale.Fit,
                onError = {
                    imageDecodeFailed = true
                    loadError = "تعذر عرض الصورة؛ جرّب إعادة تحميلها"
                },
                modifier = Modifier
                    .fillMaxWidth()
                    .heightIn(min = 100.dp, max = 320.dp)
                    .clip(RoundedCornerShape(12.dp))
            )
        } else if (loading) {
            Box(
                Modifier.fillMaxWidth().height(130.dp),
                contentAlignment = Alignment.Center
            ) { CircularProgressIndicator(color = Pink) }
        } else {
            Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
                Text(loadError ?: "الصورة غير متاحة", color = Muted, fontSize = 12.sp)
                TextButton(onClick = { retryKey++ }) { Text("إعادة تحميل الصورة") }
            }
        }
        TextButton(onClick = onDownload) { Text("حفظ الصورة") }
    } else if (attachment.mimeType.startsWith("audio/")) {
        Row(
            Modifier.fillMaxWidth().background(Color(0x33202030), RoundedCornerShape(14.dp)).padding(10.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(10.dp)
        ) {
            IconButton(onClick = {
                if (audioPlaying) {
                    runCatching { audioPlayer?.pause() }
                    audioPlaying = false
                } else {
                    audioScope.launch {
                        runCatching {
                            val bytes = cachedAttachmentBytes(context, attachment)
                            val audioFile = File(context.cacheDir, "play-${attachment.id}.m4a")
                            withContext(Dispatchers.IO) { audioFile.writeBytes(bytes) }
                            runCatching { audioPlayer?.release() }
                            audioPlayer = MediaPlayer().apply {
                                setDataSource(audioFile.absolutePath)
                                setOnCompletionListener {
                                    audioPlaying = false
                                    runCatching { it.seekTo(0) }
                                }
                                prepare()
                                start()
                            }
                            audioPlaying = true
                        }.onFailure { loadError = it.message ?: "تعذر تشغيل الرسالة الصوتية" }
                    }
                }
            }) {
                Icon(if (audioPlaying) Icons.Rounded.Pause else Icons.Rounded.PlayArrow,
                    if (audioPlaying) "إيقاف مؤقت" else "تشغيل الرسالة الصوتية",
                    tint = Pink, modifier = Modifier.size(30.dp))
            }
            Column(Modifier.weight(1f)) {
                Text("رسالة صوتية", color = Color.White, fontWeight = FontWeight.SemiBold, fontSize = 14.sp)
                Text(fileName, color = Muted, fontSize = 11.sp)
                if (loadError != null) Text(loadError!!, color = Color(0xFFFF8A8A), fontSize = 10.sp)
            }
            TextButton(onClick = onDownload) { Text("تنزيل", color = Pink) }
        }
    } else {
        Column(
            Modifier.fillMaxWidth()
                .background(Color(0x33202030), RoundedCornerShape(10.dp))
                .padding(10.dp),
            verticalArrangement = Arrangement.spacedBy(5.dp)
        ) {
            Text(
                when {
                    attachment.mimeType.startsWith("video/") -> "فيديو"
                    attachment.mimeType.startsWith("audio/") -> "ملف صوتي"
                    else -> "ملف"
                },
                color = Pink,
                fontWeight = FontWeight.SemiBold,
                fontSize = 11.sp
            )
            Text(fileName.ifBlank { "مرفق" }, color = Color.White, fontSize = 13.sp)
            Text(
                String.format(java.util.Locale.getDefault(), "%.1f KB", attachment.byteSize / 1024.0),
                color = Muted,
                fontSize = 10.sp
            )
            TextButton(onClick = onDownload) { Text("تنزيل الملف") }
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


private object AccountCodeVault {
    private const val PREFS = "mychat-secure-account"
    private const val KEY = "invite_code"

    private fun prefs(context: android.content.Context) =
        EncryptedSharedPreferences.create(
            context,
            PREFS,
            MasterKey.Builder(context).setKeyScheme(MasterKey.KeyScheme.AES256_GCM).build(),
            EncryptedSharedPreferences.PrefKeyEncryptionScheme.AES256_SIV,
            EncryptedSharedPreferences.PrefValueEncryptionScheme.AES256_GCM
        )

    fun save(context: android.content.Context, code: String) {
        require(code.matches(Regex("[0-9]{12}"))) { "كود الحساب غير صالح" }
        prefs(context).edit().putString(KEY, code).apply()
    }

    fun read(context: android.content.Context): String? =
        runCatching { prefs(context).getString(KEY, null) }.getOrNull()
}
