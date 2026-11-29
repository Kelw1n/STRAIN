package com.texasprogram.app

import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.*
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import com.texasprogram.app.ui.*

class LensCheckActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        setContent {
            val backdrop = rememberTabBackdrop()
            var tab by remember { mutableStateOf(MainTabItem.TODAY) }
            var commits by remember { mutableIntStateOf(0) }
            Box(Modifier.fillMaxSize(), contentAlignment = Alignment.BottomCenter) {
                Canvas(Modifier.fillMaxSize().then(backdrop.source())) {
                    drawRect(Color.Black)
                    drawRect(Color.LightGray, Offset(size.width * 0.20f, 0f), Size(size.width * 0.58f, size.height))
                    drawLine(Color.Gray, Offset(0f, size.height - 60), Offset(size.width, size.height - 170), 5f)
                }
                Text("${tab.name} / $commits", modifier = Modifier.align(Alignment.Center))
                LiquidGlassTabBar(tab, { tab = it; commits++ }, backdrop = backdrop, badges = setOf(MainTabItem.COMMUNITY))
            }
        }
    }
}
