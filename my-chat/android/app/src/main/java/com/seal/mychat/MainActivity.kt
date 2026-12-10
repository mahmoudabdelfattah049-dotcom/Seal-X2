package com.seal.mychat

import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.PickVisualMediaRequest
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.AddAPhoto
import androidx.compose.material.icons.rounded.Favorite
import androidx.compose.material.icons.rounded.Lock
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

private val Ink = Color(0xFF10121B)
private val Panel = Color(0xFF1B1E2B)
private val Pink = Color(0xFFFF6B91)
private val Muted = Color(0xFF9CA3B8)

class MainActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        setContent { MyChatApp() }
    }
}

@Composable
private fun MyChatApp() {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var code by remember { mutableStateOf("") }
    var username by remember { mutableStateOf("") }
    var avatarUri by remember { mutableStateOf<android.net.Uri?>(null) }
    var stage by remember { mutableIntStateOf(0) }
    var busy by remember { mutableStateOf(false) }
    var status by remember { mutableStateOf("مساحة خاصة لشخصين") }
    var profile by remember { mutableStateOf<ChatProfile?>(null) }

    val avatarPicker = rememberLauncherForActivityResult(
        contract = ActivityResultContracts.PickVisualMedia()
    ) { uri -> avatarUri = uri }

    LaunchedEffect(Unit) {
        runCatching {
            val session = MyChatBackend.client.auth.currentSessionOrNull()
            if (session != null) {
                val user = MyChatBackend.client.auth.retrieveUserForCurrentSession()
                profile = runCatching { MyChatBackend.getProfile(user.id) }.getOrNull()
                if (profile != null) stage = 2
            }
        }
    }

    MaterialTheme(colorScheme = darkColorScheme(
        background = Ink, surface = Panel, primary = Pink,
        onBackground = Color.White, onSurface = Color.White
    )) {
        Box(
            Modifier.fillMaxSize().background(
                Brush.verticalGradient(listOf(Color(0xFF25243A), Ink, Color(0xFF121724)))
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
                                        stage = 2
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
                        Text("أهلًا ${profile?.username.orEmpty()}", fontSize = 21.sp, fontWeight = FontWeight.SemiBold)
                        Text("تم حفظ جلسة الدخول على الجهاز.", color = Muted, textAlign = TextAlign.Center)
                        Text("واجهة المحادثة والمزامنة والاتصال غير مكتملة بعد.", color = Pink, textAlign = TextAlign.Center)
                    }
                }
                if (status.isNotBlank()) {
                    Text(status, color = Muted, textAlign = TextAlign.Center, fontSize = 12.sp)
                }
            }
        }
    }
}
