package com.masroofi.masroofi_ai

import android.content.Context
import android.view.View
import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.snap
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsPressedAsState
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.platform.ComposeView
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.font.Font
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.StandardMessageCodec
import io.flutter.plugin.platform.PlatformView
import io.flutter.plugin.platform.PlatformViewFactory

internal class ComposeNavigationFactory(
    private val messenger: BinaryMessenger,
) : PlatformViewFactory(StandardMessageCodec.INSTANCE) {
    override fun create(context: Context, viewId: Int, args: Any?): PlatformView =
        ComposeNavigationView(context, MethodChannel(messenger, "$viewType/$viewId"), args)

    companion object {
        const val viewType = "masroofi/compose_navigation"
    }
}

internal data class NavigationStyle(
    val selected: Int = 0,
    val dark: Boolean = false,
    val rtl: Boolean = true,
    val reducedMotion: Boolean = false,
    val canType: Boolean = false,
) {
    companion object {
        fun from(value: Any?, fallback: NavigationStyle = NavigationStyle()): NavigationStyle {
            val args = value as? Map<*, *> ?: return fallback
            return NavigationStyle(
                selected = (args["selected"] as? Int)?.takeIf { it in 0..3 } ?: fallback.selected,
                dark = args["dark"] as? Boolean ?: fallback.dark,
                rtl = args["rtl"] as? Boolean ?: fallback.rtl,
                reducedMotion = args["reducedMotion"] as? Boolean ?: fallback.reducedMotion,
                canType = args["canType"] as? Boolean ?: fallback.canType,
            )
        }
    }
}

private class ComposeNavigationView(
    context: Context,
    private val channel: MethodChannel,
    args: Any?,
) : PlatformView {
    private var style by mutableStateOf(NavigationStyle.from(args))
    private val view = ComposeView(context).apply {
        id = View.generateViewId()
        setContent {
            MasroofiNavigation(
                style = style,
                select = { channel.invokeMethod("select", it) },
                voice = { channel.invokeMethod("voice", null) },
                type = { channel.invokeMethod("type", null) },
            )
        }
    }

    init {
        channel.setMethodCallHandler { call, result ->
            if (call.method == "update") {
                style = NavigationStyle.from(call.arguments, style)
                result.success(null)
            } else {
                result.notImplemented()
            }
        }
    }

    override fun getView(): View = view

    override fun dispose() {
        channel.setMethodCallHandler(null)
        view.disposeComposition()
    }
}

private val Mint = Color(0xFF58DCC1)
private val OnMint = Color(0xFF102C25)
private val CompactBar = RoundedCornerShape(23.dp)
private val Destinations = listOf(
    "الرئيسية" to R.drawable.nav_home,
    "السجل" to R.drawable.nav_ledger,
    "التقارير" to R.drawable.nav_reports,
    "أموالي" to R.drawable.nav_wallet,
)

@Composable
private fun MasroofiNavigation(
    style: NavigationStyle,
    select: (Int) -> Unit,
    voice: () -> Unit,
    type: () -> Unit,
) {
    val colors = if (style.dark) {
        darkColorScheme(
            primary = Mint, onPrimary = OnMint,
            surface = Color(0xFF162125), outlineVariant = Color(0xFF293A3E),
            onSurfaceVariant = Color(0xFF9BB1AE), background = Color(0xFF0D1518),
        )
    } else {
        lightColorScheme(
            primary = Color(0xFF087761), onPrimary = Color.White,
            surface = Color.White, outlineVariant = Color(0xFFD8E4DF),
            onSurfaceVariant = Color(0xFF526D68), background = Color(0xFFF3F7F5),
        )
    }
    val assets = LocalContext.current.assets
    val font = remember(assets) {
        FontFamily(
            Font("flutter_assets/assets/fonts/Cairo-Regular.ttf", assets, FontWeight.Normal),
            Font("flutter_assets/assets/fonts/Cairo-Bold.ttf", assets, FontWeight.Bold),
        )
    }
    CompositionLocalProvider(
        LocalLayoutDirection provides if (style.rtl) LayoutDirection.Rtl else LayoutDirection.Ltr,
    ) {
        MaterialTheme(colorScheme = colors) {
            Box(Modifier.fillMaxSize()) {
                Surface(
                    modifier = Modifier.align(Alignment.BottomCenter).fillMaxWidth().height(66.dp),
                    shape = CompactBar,
                    color = colors.surface,
                    border = androidx.compose.foundation.BorderStroke(1.dp, colors.outlineVariant),
                ) {
                    Row(
                        Modifier.fillMaxSize().padding(horizontal = 4.dp),
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        Destinations.forEachIndexed { index, (label, icon) ->
                            if (index == 2) Box(Modifier.width(64.dp))
                            Destination(
                                modifier = Modifier.weight(1f).height(64.dp),
                                label = label, icon = icon, font = font,
                                selected = index == style.selected, reducedMotion = style.reducedMotion,
                                onClick = { select(index) },
                            )
                        }
                    }
                }
                VoiceButton(
                    modifier = Modifier.align(Alignment.TopCenter).padding(top = 1.dp),
                    reducedMotion = style.reducedMotion,
                    onClick = voice,
                    onLongClick = if (style.canType) type else null,
                )
            }
        }
    }
}

@Composable
private fun Destination(
    modifier: Modifier,
    label: String,
    icon: Int,
    font: FontFamily,
    selected: Boolean,
    reducedMotion: Boolean,
    onClick: () -> Unit,
) {
    val colors = MaterialTheme.colorScheme
    val tint by animateColorAsState(
        if (selected) colors.primary else colors.onSurfaceVariant,
        animationSpec = if (reducedMotion) snap() else spring(),
        label = "destinationTint",
    )
    val indicator by animateFloatAsState(
        if (selected) 1f else 0f,
        animationSpec = if (reducedMotion) snap() else spring(),
        label = "destinationIndicator",
    )
    Column(
        modifier.clip(RoundedCornerShape(16.dp)).selectable(selected, role = Role.Tab, onClick = onClick),
        verticalArrangement = Arrangement.Center,
        horizontalAlignment = Alignment.CenterHorizontally,
    ) {
        Icon(painterResource(icon), contentDescription = null, Modifier.size(22.dp), tint = tint)
        Text(
            label, color = tint, fontFamily = font,
            fontWeight = if (selected) FontWeight.Bold else FontWeight.Normal,
            fontSize = 11.sp, lineHeight = 16.sp, maxLines = 1, overflow = TextOverflow.Ellipsis,
        )
        Box(Modifier.size(4.dp).graphicsLayer { alpha = indicator }.background(colors.primary, CircleShape))
    }
}

@Composable
private fun VoiceButton(
    modifier: Modifier,
    reducedMotion: Boolean,
    onClick: () -> Unit,
    onLongClick: (() -> Unit)?,
) {
    val colors = MaterialTheme.colorScheme
    val interaction = remember { MutableInteractionSource() }
    val pressed by interaction.collectIsPressedAsState()
    val scale by animateFloatAsState(
        if (pressed && !reducedMotion) 0.94f else 1f,
        animationSpec = if (reducedMotion) snap() else spring(stiffness = 650f),
        label = "micPress",
    )
    Box(
        modifier.size(61.dp).clip(CircleShape).combinedClickable(
            interactionSource = interaction, indication = null,
            role = Role.Button, onClick = onClick, onLongClick = onLongClick,
            onLongClickLabel = if (onLongClick != null) "الإدخال النصي" else null,
            hapticFeedbackEnabled = false,
        ),
        contentAlignment = Alignment.Center,
    ) {
        Box(
            Modifier.fillMaxSize().graphicsLayer { scaleX = scale; scaleY = scale }
                .background(colors.background, CircleShape)
                .border(1.dp, colors.primary.copy(alpha = 0.36f), CircleShape)
                .padding(5.dp).background(colors.primary, CircleShape),
            contentAlignment = Alignment.Center,
        ) {
            Icon(painterResource(R.drawable.nav_mic), "تسجيل صوتي", Modifier.size(26.dp), tint = colors.onPrimary)
        }
    }
}
