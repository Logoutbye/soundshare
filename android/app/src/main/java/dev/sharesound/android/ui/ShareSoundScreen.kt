package dev.sharesound.android.ui

import android.content.Intent
import android.provider.Settings
import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.animateContentSize
import androidx.compose.animation.core.spring
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.scaleIn
import androidx.compose.animation.scaleOut
import androidx.compose.animation.slideInVertically
import androidx.compose.animation.slideOutVertically
import androidx.compose.animation.togetherWith
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.LocalContentColor
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Slider
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TopAppBar
import androidx.compose.material3.TopAppBarDefaults
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import dev.sharesound.android.Output
import dev.sharesound.android.R
import dev.sharesound.android.ShareState

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun ShareSoundScreen(onStart: () -> Unit, onStop: () -> Unit) {
    val s by ShareState.state.collectAsStateWithLifecycle()
    var showInfo by remember { mutableStateOf(false) }

    Scaffold(
        containerColor = MaterialTheme.colorScheme.background,
        topBar = {
            TopAppBar(
                title = {},
                actions = {
                    IconButton(onClick = { showInfo = true }) {
                        Icon(painterResource(R.drawable.ic_info), contentDescription = "About ShareSound")
                    }
                },
                colors = TopAppBarDefaults.topAppBarColors(containerColor = Color.Transparent),
            )
        },
        bottomBar = {
            Box(
                Modifier
                    .background(MaterialTheme.colorScheme.background)
                    .navigationBarsPadding()
                    .padding(horizontal = 20.dp, vertical = 12.dp),
            ) {
                ShareButton(
                    starting = s.starting,
                    sharing = s.sharing,
                    enabled = !s.starting && (s.sharing || s.canStart),
                    onClick = if (s.sharing) onStop else onStart,
                )
            }
        },
    ) { padding ->
        LazyColumn(
            contentPadding = PaddingValues(
                start = 20.dp, end = 20.dp,
                top = padding.calculateTopPadding(),
                bottom = padding.calculateBottomPadding() + 8.dp,
            ),
            verticalArrangement = Arrangement.spacedBy(10.dp),
        ) {
            item {
                Column(
                    Modifier.fillMaxWidth().padding(bottom = 16.dp),
                    horizontalAlignment = Alignment.CenterHorizontally,
                ) {
                    AnimatedLogo(
                        Modifier
                            .size(128.dp)
                            .shadow(16.dp, RoundedCornerShape(30.dp), clip = false)
                            .clip(RoundedCornerShape(30.dp))
                            .semantics { contentDescription = "ShareSound logo" },
                    )
                    Spacer(Modifier.height(14.dp))
                    Text("ShareSound", style = MaterialTheme.typography.headlineMedium, fontWeight = FontWeight.SemiBold)
                    AnimatedContent(
                        targetState = if (s.sharing) "Sharing audio" else "Listen with me",
                        transitionSpec = { fadeIn() togetherWith fadeOut() },
                        label = "subtitle",
                    ) { text ->
                        Text(text, style = MaterialTheme.typography.bodyLarge, color = MaterialTheme.colorScheme.onSurfaceVariant)
                    }
                }
            }

            item {
                Row(
                    Modifier.fillMaxWidth().padding(start = 4.dp, end = 4.dp, top = 8.dp),
                    horizontalArrangement = Arrangement.SpaceBetween,
                ) {
                    Text("Output", style = MaterialTheme.typography.labelLarge, color = MaterialTheme.colorScheme.onSurfaceVariant)
                    Text(
                        when {
                            s.sharing -> "${s.selected.size} sharing"
                            s.selected.size < 2 -> "Choose 2 or more"
                            else -> "${s.selected.size} selected"
                        },
                        style = MaterialTheme.typography.labelLarge, color = MaterialTheme.colorScheme.onSurfaceVariant,
                    )
                }
            }

            if (s.outputs.isEmpty()) {
                item {
                    Text(
                        "Connect headphones or speakers.",
                        style = MaterialTheme.typography.bodyLarge,
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                        modifier = Modifier.fillMaxWidth().padding(vertical = 28.dp),
                        textAlign = androidx.compose.ui.text.style.TextAlign.Center,
                    )
                }
            }
            items(s.outputs, key = { it.id }) { output ->
                val isCurrent = output.id == s.currentId
                OutputRow(
                    modifier = Modifier.animateItem(),
                    output = output,
                    selected = output.id in s.selected,
                    locked = isCurrent,
                    enabled = !s.starting,
                    volume = if (isCurrent) s.systemVolume else (s.volumes[output.id] ?: 0.5f),
                    onToggle = { ShareState.toggle(output.id) },
                    onVolume = { v ->
                        if (isCurrent) ShareState.setSystemVolume(v) else ShareState.setVolume(output.id, v)
                    },
                )
            }

            items(s.inactive, key = { "inactive-" + it.address }) { device ->
                val context = LocalContext.current
                Surface(
                    modifier = Modifier.fillMaxWidth().animateItem(),
                    shape = RoundedCornerShape(28.dp),
                    color = MaterialTheme.colorScheme.surfaceContainer.copy(alpha = 0.6f),
                    onClick = {
                        context.startActivity(
                            Intent(Settings.ACTION_BLUETOOTH_SETTINGS).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
                        )
                    },
                ) {
                    Row(Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 14.dp), verticalAlignment = Alignment.CenterVertically) {
                        Box(Modifier.size(46.dp).clip(CircleShape).background(MaterialTheme.colorScheme.surfaceVariant), contentAlignment = Alignment.Center) {
                            Icon(painterResource(R.drawable.ic_bluetooth), null, tint = MaterialTheme.colorScheme.onSurfaceVariant)
                        }
                        Column(Modifier.weight(1f).padding(horizontal = 14.dp)) {
                            Text(device.name, style = MaterialTheme.typography.titleMedium, maxLines = 1, color = MaterialTheme.colorScheme.onSurfaceVariant)
                            Text("Phone plays to one Bluetooth device · tap to switch", style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.onSurfaceVariant)
                        }
                    }
                }
            }

            item {
                AnimatedVisibility(
                    visible = s.message != null,
                    enter = fadeIn() + slideInVertically { -it / 2 },
                    exit = fadeOut() + slideOutVertically { -it / 2 },
                ) {
                    Surface(
                        shape = MaterialTheme.shapes.medium,
                        color = MaterialTheme.colorScheme.errorContainer,
                        contentColor = MaterialTheme.colorScheme.onErrorContainer,
                    ) {
                        Text(
                            s.message ?: "",
                            style = MaterialTheme.typography.bodyMedium,
                            modifier = Modifier.fillMaxWidth().padding(16.dp),
                        )
                    }
                }
            }
        }
    }

    if (showInfo) {
        ModalBottomSheet(
            onDismissRequest = { showInfo = false },
            sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true),
        ) { InfoSheet() }
    }
}

@Composable
private fun ShareButton(starting: Boolean, sharing: Boolean, enabled: Boolean, onClick: () -> Unit) {
    val container by animateColorAsState(
        if (sharing) MaterialTheme.colorScheme.errorContainer else MaterialTheme.colorScheme.primary,
        label = "buttonColor",
    )
    val content by animateColorAsState(
        if (sharing) MaterialTheme.colorScheme.onErrorContainer else MaterialTheme.colorScheme.onPrimary,
        label = "buttonContent",
    )
    Button(
        onClick = onClick,
        enabled = enabled,
        modifier = Modifier.fillMaxWidth().height(60.dp),
        shape = RoundedCornerShape(30.dp),
        colors = ButtonDefaults.buttonColors(
            containerColor = container, contentColor = content,
            disabledContainerColor = MaterialTheme.colorScheme.surfaceVariant,
            disabledContentColor = MaterialTheme.colorScheme.onSurfaceVariant,
        ),
    ) {
        AnimatedContent(
            targetState = when {
                starting -> "Starting…"
                sharing -> "Stop Sharing"
                else -> "Start Sharing"
            },
            transitionSpec = {
                (fadeIn() + slideInVertically { it / 3 }) togetherWith (fadeOut() + slideOutVertically { -it / 3 })
            },
            label = "buttonLabel",
        ) { label ->
            Row(verticalAlignment = Alignment.CenterVertically) {
                if (label == "Starting…") {
                    CircularProgressIndicator(
                        Modifier.size(18.dp), strokeWidth = 2.dp, color = LocalContentColor.current,
                    )
                    Spacer(Modifier.size(10.dp))
                }
                Text(label, style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.SemiBold)
            }
        }
    }
}

@Composable
private fun OutputRow(
    modifier: Modifier,
    output: Output,
    selected: Boolean,
    locked: Boolean,
    enabled: Boolean,
    volume: Float,
    onToggle: () -> Unit,
    onVolume: (Float) -> Unit,
) {
    val scheme = MaterialTheme.colorScheme
    var beforeMute by remember { mutableStateOf(0.5f) }
    val container by animateColorAsState(
        if (selected) scheme.primaryContainer else scheme.surfaceContainer, label = "rowColor",
    )
    val badge by animateColorAsState(if (selected) scheme.primary else scheme.surfaceVariant, label = "badge")
    val badgeIcon by animateColorAsState(if (selected) scheme.onPrimary else scheme.onSurfaceVariant, label = "badgeIcon")

    Surface(
        modifier = modifier.fillMaxWidth().animateContentSize(spring(stiffness = 500f)),
        shape = RoundedCornerShape(28.dp),
        color = container,
        contentColor = if (selected) scheme.onPrimaryContainer else scheme.onSurface,
    ) {
        Column {
            Row(
                Modifier
                    .fillMaxWidth()
                    .clickable(enabled = enabled && !locked, onClick = onToggle)
                    .padding(horizontal = 16.dp, vertical = 14.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Box(
                    Modifier.size(46.dp).clip(CircleShape).background(badge),
                    contentAlignment = Alignment.Center,
                ) {
                    Icon(painterResource(iconFor(output.kind)), contentDescription = null, tint = badgeIcon)
                }
                Column(Modifier.weight(1f).padding(horizontal = 14.dp)) {
                    Text(output.name, style = MaterialTheme.typography.titleMedium, maxLines = 1)
                    Text(
                        output.kind.label, style = MaterialTheme.typography.bodyMedium,
                        color = LocalContentColor.current.copy(alpha = 0.65f),
                    )
                }
                AnimatedVisibility(
                    visible = selected,
                    enter = scaleIn(spring(dampingRatio = 0.5f)) + fadeIn(),
                    exit = scaleOut() + fadeOut(),
                ) {
                    Box(Modifier.size(28.dp).clip(CircleShape).background(scheme.primary), contentAlignment = Alignment.Center) {
                        Icon(painterResource(R.drawable.ic_check), null, Modifier.size(18.dp), tint = scheme.onPrimary)
                    }
                }
                if (!selected) {
                    Box(Modifier.size(28.dp).clip(CircleShape).background(scheme.surfaceVariant.copy(alpha = 0.6f)))
                }
            }
            AnimatedVisibility(visible = selected) {
                Row(
                    Modifier.padding(start = 16.dp, end = 24.dp, bottom = 6.dp),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    // No mute on the current output: its volume is the phone volume, which drives everyone.
                    if (!locked) {
                        androidx.compose.material3.IconButton(onClick = {
                            if (volume > 0f) {
                                beforeMute = volume
                                onVolume(0f)
                            } else {
                                onVolume(beforeMute)
                            }
                        }) {
                            Icon(
                                painterResource(R.drawable.ic_speaker),
                                contentDescription = if (volume > 0f) "Mute" else "Unmute",
                                tint = LocalContentColor.current.copy(alpha = if (volume > 0f) 1f else 0.35f),
                            )
                        }
                    }
                    Slider(value = volume, onValueChange = onVolume, modifier = Modifier.weight(1f))
                }
            }
        }
    }
}

private fun iconFor(kind: Output.Kind) = when (kind) {
    Output.Kind.BLUETOOTH -> R.drawable.ic_bluetooth
    Output.Kind.USB -> R.drawable.ic_usb
    Output.Kind.HDMI -> R.drawable.ic_speaker
    Output.Kind.WIRED, Output.Kind.HEARING -> R.drawable.ic_headphones
}

@Composable
private fun InfoSheet() {
    Column(
        Modifier.padding(horizontal = 24.dp).padding(bottom = 32.dp).navigationBarsPadding(),
        verticalArrangement = Arrangement.spacedBy(14.dp),
    ) {
        Text("About ShareSound", style = MaterialTheme.typography.headlineSmall, fontWeight = FontWeight.SemiBold)
        InfoItem(
            "How it works",
            "Pick two or more outputs and tap Start Sharing. ShareSound copies the sound your apps " +
                "play and sends it to every selected output at once.",
        )
        InfoItem(
            "Volume",
            "Every selected output has its own slider. The one your phone is using moves with your " +
                "phone's volume buttons. The others control their own copy, up to 200%.",
        )
        InfoItem(
            "Permissions",
            "Android asks to “record or cast” the first time. ShareSound only uses the sound. " +
                "It never records your screen or microphone.",
        )
        InfoItem(
            "Good to know",
            "The extra outputs can play a fraction later than the first, especially over Bluetooth. " +
                "Some apps, like certain streaming services, don't allow their sound to be copied. " +
                "Many phones keep only one Bluetooth device active for media; the others show as " +
                "“Not active” and can't be shared to. Outputs that can't work together on your " +
                "phone are hidden automatically.",
        )
    }
}

@Composable
private fun InfoItem(title: String, body: String) {
    Column {
        Text(title, style = MaterialTheme.typography.titleMedium)
        Text(body, style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.onSurfaceVariant)
    }
}
