package com.texasprogram.app.ui

import androidx.compose.material3.TextButton
import androidx.compose.runtime.*
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.sp
import com.texasprogram.app.BuildConfig

@Composable
internal fun StoreInfoCard(modifier: Modifier) {
    val social = com.texasprogram.app.service.SocialService
    var showPolicy by remember { mutableStateOf(false) }
    CardView(modifier) {
        SectionLabel("Версия")
        Text("STRAIN ${BuildConfig.VERSION_NAME} · RuStore", color = Theme.textSecondary, fontSize = 13.sp)
        Text("Обновления доступны в RuStore", color = Theme.textSecondary, fontSize = 13.sp)
        TextButton(onClick = { showPolicy = true }) {
            Text("Политика конфиденциальности", color = Theme.accent)
        }
        Text(rules, color = Theme.textSecondary, fontSize = 13.sp)
        social.blockedUsers().forEach { (id, name) ->
            TextButton(onClick = { social.setBlocked(id, name, false) }) {
                Text("Разблокировать @$name", color = Theme.accent)
            }
        }
    }
    if (showPolicy) PolicyDialog { showPolicy = false }
}
