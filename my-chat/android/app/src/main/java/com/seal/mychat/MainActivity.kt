package com.seal.mychat

import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Favorite
import androidx.compose.material.icons.rounded.Lock
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp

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
    var code by remember { mutableStateOf("") }
    var username by remember { mutableStateOf("") }
    var stage by remember { mutableStateOf(0) }
    var status by remember { mutableStateOf("مساحة خاصة لشخصين") }

    MaterialTheme(colorScheme = darkColorScheme(
        background = Ink, surface = Panel, primary = Pink,
        onBackground = Color.White, onSurface = Color.White
    )) {
        Box(
            Modifier.fillMaxSize().background(
                Brush.verticalGradient(listOf(Color(0xFF25243A), Ink, Color(0xFF121724)))
            ).padding(24.dp),
            contentAlignment = Alignment.Center
        ) {
            Column(
                Modifier.fillMaxWidth().background(Panel, RoundedCornerShape(28.dp)).padding(24.dp),
                horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.spacedBy(16.dp)
            ) {
                Icon(Icons.Rounded.Favorite, null, tint = Pink, modifier = Modifier.size(42.dp))
                Text("My Chat", fontSize = 30.sp, fontWeight = FontWeight.Bold)
                Text("محادثتكما في مكان واحد", color = Muted, fontSize = 14.sp)
                if (stage == 0) {
                    OutlinedTextField(
                        value = code, onValueChange = { if (it.length <= 12) code = it.filter(Char::isDigit) },
                        label = { Text("كود الدخول") }, singleLine = true,
                        keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Number),
                        modifier = Modifier.fillMaxWidth(),
                        leadingIcon = { Icon(Icons.Rounded.Lock, null) }
                    )
                    Button(
                        onClick = { status = if (code.length == 12) "تم إدخال الكود — ربط التحقق قيد الإكمال" else "اكتب الكود المكوّن من 12 رقمًا" },
                        modifier = Modifier.fillMaxWidth(), shape = RoundedCornerShape(16.dp)
                    ) { Text("متابعة") }
                } else {
                    OutlinedTextField(value = username, onValueChange = { username = it },
                        label = { Text("اسم المستخدم") }, modifier = Modifier.fillMaxWidth())
                }
                Text(status, color = Muted, textAlign = TextAlign.Center, fontSize = 12.sp)
                Text("اتصال آمن • سجل محلي • مزامنة سحابية", color = Muted, fontSize = 11.sp)
            }
        }
    }
}
