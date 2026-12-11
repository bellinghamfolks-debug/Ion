package com.basir.android.ui

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.defaultMinSize
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.selection.toggleable
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.CheckCircle
import androidx.compose.material.icons.filled.RadioButtonUnchecked
import androidx.compose.material.icons.filled.Warning
import androidx.compose.material.icons.filled.Info
import androidx.compose.material.icons.filled.Wifi
import androidx.compose.material.icons.filled.WifiOff
import androidx.compose.material.icons.filled.SignalCellularAlt
import androidx.compose.material3.Icon
import androidx.compose.material3.Switch
import androidx.compose.material3.SwitchDefaults
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp

/** The iPhone app's spacing (BasirSpacing). */
object Spacing { val xs = 4.dp; val s = 8.dp; val m = 12.dp; val l = 16.dp; val xl = 24.dp; val cardRadius = 16.dp }

/**
 * The iPhone's "glass surface": the surface colour, a hairline border, and a
 * thin accent edge on the leading side (hidden with high contrast, where the
 * border is thicker instead).
 */
@Composable
fun Modifier.glassSurface(radius: Dp = Spacing.cardRadius, padding: Dp = Spacing.l, accent: Color? = null): Modifier {
    val p = LocalPalette.current
    val shape = RoundedCornerShape(radius)
    return this.fillMaxWidth()
        .then(if (!p.dark && !p.high) Modifier.shadow(12.dp, shape, ambientColor = Color.Black.copy(0.06f), spotColor = Color.Black.copy(0.06f)) else Modifier)
        .clip(shape).background(p.surface)
        .border(if (p.high) 2.dp else 1.dp, p.stroke, shape)
        .padding(padding)
}

@Composable
fun BasirCard(modifier: Modifier = Modifier, accent: Color? = null, content: @Composable () -> Unit) {
    val p = LocalPalette.current
    Box(modifier.glassSurface(padding = 0.dp)) {
        Column(Modifier.fillMaxWidth().padding(Spacing.l), verticalArrangement = Arrangement.spacedBy(Spacing.m)) { content() }
        if (!p.high) {
            Box(Modifier.matchParentSize()) {
                Box(Modifier.align(Alignment.CenterStart).padding(vertical = 11.dp).width(3.dp).fillMaxHeight()
                    .clip(RoundedCornerShape(2.dp)).background((accent ?: p.cyan).copy(alpha = 0.85f)))
            }
        }
    }
}

/** A screen's main title (the iPhone's hero card): an icon tile and a title, with an optional subtitle. */
@Composable
fun ScreenTitle(text: String, subtitle: String? = null, icon: ImageVector? = null) {
    val p = LocalPalette.current
    Row(Modifier.fillMaxWidth().padding(vertical = Spacing.s), horizontalArrangement = Arrangement.spacedBy(Spacing.l),
        verticalAlignment = Alignment.CenterVertically) {
        if (icon != null) {
            Box(Modifier.size(54.dp).clip(RoundedCornerShape(16.dp)).background(p.cyan), contentAlignment = Alignment.Center) {
                Icon(icon, contentDescription = null, tint = p.onAccent, modifier = Modifier.size(28.dp))
            }
        }
        Column(verticalArrangement = Arrangement.spacedBy(Spacing.xs)) {
            Text(text, style = TextStyles.title2, color = p.primaryText, modifier = Modifier.semantics { heading() })
            if (!subtitle.isNullOrBlank()) Text(subtitle, style = TextStyles.callout, color = p.secondaryText)
        }
    }
}

/** A section heading above a group of cards (the iPhone's SectionHeading). */
@Composable
fun SectionTitle(text: String) {
    Text(text, style = TextStyles.title3, color = LocalPalette.current.primaryText,
        modifier = Modifier.padding(top = Spacing.s).semantics { heading() })
}

/** A heading inside a card, with its icon (the iPhone's GlassSectionTitle). */
@Composable
fun CardTitle(text: String, icon: ImageVector? = null) {
    val p = LocalPalette.current
    Row(Modifier.semantics(mergeDescendants = true) { heading() }, horizontalArrangement = Arrangement.spacedBy(8.dp),
        verticalAlignment = Alignment.CenterVertically) {
        if (icon != null) Icon(icon, contentDescription = null, tint = p.cyan, modifier = Modifier.size(20.dp))
        Text(text, style = TextStyles.headline, color = p.primaryText)
    }
}

@Composable
private fun ActionLabel(text: String, icon: ImageVector?, color: Color, style: TextStyle) {
    Row(horizontalArrangement = Arrangement.Center, verticalAlignment = Alignment.CenterVertically) {
        if (icon != null) { Icon(icon, contentDescription = null, tint = color, modifier = Modifier.size(20.dp)); Spacer(Modifier.width(8.dp)) }
        Text(text, style = style, color = color, textAlign = TextAlign.Center)
    }
}

/** The iPhone's PrimaryActionButton: accent fill, 18 corner radius, 52 high. */
@Composable
fun PrimaryButton(text: String, icon: ImageVector? = null, modifier: Modifier = Modifier, onClick: () -> Unit) {
    val p = LocalPalette.current
    val shape = RoundedCornerShape(18.dp)
    Box(modifier.fillMaxWidth().defaultMinSize(minHeight = 52.dp).clip(shape).background(p.cyan).border(1.dp, p.stroke, shape)
        .clickable(role = Role.Button, onClick = onClick).padding(vertical = 4.dp, horizontal = Spacing.m),
        contentAlignment = Alignment.Center) {
        ActionLabel(text, icon, p.onAccent, TextStyles.headline)
    }
}

/** The iPhone's SecondaryActionButton: a subtle fill, 14 corner radius, 44 high. */
@Composable
fun SecondaryButton(text: String, icon: ImageVector? = null, modifier: Modifier = Modifier, onClick: () -> Unit) {
    val p = LocalPalette.current
    val shape = RoundedCornerShape(14.dp)
    Box(modifier.fillMaxWidth().defaultMinSize(minHeight = 44.dp).clip(shape).background(p.subtleFill).border(1.dp, p.stroke, shape)
        .clickable(role = Role.Button, onClick = onClick).padding(vertical = 6.dp, horizontal = Spacing.m),
        contentAlignment = Alignment.Center) {
        ActionLabel(text, icon, p.primaryText, TextStyles.subheadline.copy(fontWeight = FontWeight.SemiBold))
    }
}

/** A compact action inside cards (the iPhone's CardActionButton). */
@Composable
fun CardActionButton(text: String, icon: ImageVector? = null, prominent: Boolean = false, modifier: Modifier = Modifier, onClick: () -> Unit) {
    val p = LocalPalette.current
    Box(modifier.defaultMinSize(minHeight = 44.dp).clip(RoundedCornerShape(12.dp))
        .background(if (prominent) p.cyan else p.cyan.copy(alpha = 0.10f))
        .clickable(role = Role.Button, onClick = onClick).padding(horizontal = 6.dp, vertical = 4.dp),
        contentAlignment = Alignment.Center) {
        ActionLabel(text, icon, if (prominent) p.onAccent else p.cyan, TextStyles.subheadline.copy(fontWeight = FontWeight.SemiBold))
    }
}

/** A switch whose whole row is one TalkBack element: label, state, toggle (the iPhone's toggle rows). */
@Composable
fun SettingSwitch(label: String, checked: Boolean, detail: String? = null, onChange: (Boolean) -> Unit) {
    val p = LocalPalette.current
    Row(
        Modifier.fillMaxWidth().defaultMinSize(minHeight = 48.dp)
            .toggleable(value = checked, role = Role.Switch, onValueChange = onChange)
            .semantics { stateDescription = if (checked) "مفعّل" else "متوقف" },
        verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(Spacing.m),
    ) {
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(4.dp)) {
            Text(label, style = TextStyles.body, color = p.primaryText)
            if (detail != null) Text(detail, style = TextStyles.footnote, color = p.secondaryText)
        }
        Switch(checked = checked, onCheckedChange = null, colors = SwitchDefaults.colors(
            checkedTrackColor = p.cyan, checkedThumbColor = Color.White, uncheckedThumbColor = Color.White,
            uncheckedTrackColor = p.subtleFill, uncheckedBorderColor = p.stroke, checkedBorderColor = p.cyan))
    }
}

@Composable
fun BodyText(text: String, muted: Boolean = false) {
    val p = LocalPalette.current
    Text(text, style = if (muted) TextStyles.footnote.copy(fontSize = 15.sp, lineHeight = 20.sp) else TextStyles.body,
        color = if (muted) p.secondaryText else p.primaryText)
}

/** The iPhone's InfoCard: an icon, a title and a sentence, read as one. */
@Composable
fun InfoCard(title: String, text: String, icon: ImageVector = Icons.Filled.Info) {
    val p = LocalPalette.current
    BasirCard(Modifier.semantics(mergeDescendants = true) {}) {
        Row(horizontalArrangement = Arrangement.spacedBy(13.dp)) {
            Icon(icon, contentDescription = null, tint = p.cyan, modifier = Modifier.size(26.dp))
            Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                Text(title, style = TextStyles.headline, color = p.primaryText)
                Text(text, style = TextStyles.subheadline, color = p.secondaryText)
            }
        }
    }
}

/** A full-width choice with a clear selected state (the iPhone's AccessibleSelectionRow). */
@Composable
fun SelectionRow(title: String, selected: Boolean, detail: String? = null, onClick: () -> Unit) {
    val p = LocalPalette.current
    val shape = RoundedCornerShape(14.dp)
    Row(Modifier.fillMaxWidth().clip(shape).background(if (selected) p.cyan.copy(alpha = 0.12f) else p.subtleFill)
        .border(1.dp, if (selected) p.cyan.copy(alpha = 0.75f) else p.stroke, shape)
        .clickable(role = Role.RadioButton, onClick = onClick)
        .semantics(mergeDescendants = true) { this.selected = selected; stateDescription = if (selected) "محدد" else "غير محدد" }
        .padding(12.dp), horizontalArrangement = Arrangement.spacedBy(12.dp)) {
        Icon(if (selected) Icons.Filled.CheckCircle else Icons.Filled.RadioButtonUnchecked, contentDescription = null,
            tint = if (selected) p.cyan else p.tertiaryText)
        Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
            Text(title, style = TextStyles.body.copy(fontWeight = if (selected) FontWeight.SemiBold else FontWeight.Normal), color = p.primaryText)
            if (!detail.isNullOrBlank()) Text(detail, style = TextStyles.footnote, color = p.secondaryText)
        }
    }
}

/** A message in a card (the iPhone's InlineMessage). */
@Composable
fun InlineMessage(text: String, isError: Boolean) {
    val p = LocalPalette.current
    val color = if (isError) p.danger else p.cyan
    Row(Modifier.glassSurface(radius = 18.dp, padding = 14.dp), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        Icon(if (isError) Icons.Filled.Warning else Icons.Filled.CheckCircle, contentDescription = null, tint = color)
        Text(text, style = TextStyles.subheadline.copy(fontWeight = FontWeight.Medium), color = color)
    }
}

/** A tile in the "Add a file" and tools grids (the iPhone's SourceTile). */
@Composable
fun SourceTile(title: String, detail: String, icon: ImageVector, modifier: Modifier = Modifier, onClick: () -> Unit) {
    val p = LocalPalette.current
    val shape = RoundedCornerShape(16.dp)
    Column(modifier.defaultMinSize(minHeight = 116.dp).clip(shape).background(p.surface).border(1.dp, p.stroke, shape)
        .clickable(role = Role.Button, onClickLabel = detail, onClick = onClick).padding(Spacing.l),
        verticalArrangement = Arrangement.spacedBy(Spacing.s)) {
        Icon(icon, contentDescription = null, tint = p.cyan, modifier = Modifier.size(26.dp))
        Text(title, style = TextStyles.headline, color = p.primaryText)
        Text(detail, style = TextStyles.footnote, color = p.secondaryText)
    }
}

/** Two tiles per row, as on the iPhone. */
@Composable
fun TileGrid(tiles: List<Triple<String, String, ImageVector>>, onClick: (Int) -> Unit) {
    Column(verticalArrangement = Arrangement.spacedBy(Spacing.m)) {
        tiles.chunked(2).forEachIndexed { row, pair ->
            Row(horizontalArrangement = Arrangement.spacedBy(Spacing.m)) {
                pair.forEachIndexed { i, (title, detail, icon) ->
                    SourceTile(title, detail, icon, Modifier.weight(1f).height(IntrinsicTileHeight)) { onClick(row * 2 + i) }
                }
                if (pair.size == 1) Spacer(Modifier.weight(1f))
            }
        }
    }
}

private val IntrinsicTileHeight = 132.dp

/** "متصل" / "غير متصل" in the top bar (the iPhone's NetworkStatusPill). */
@Composable
fun NetworkPill(connected: Boolean, wifi: Boolean, waitingForWifi: Boolean) {
    val p = LocalPalette.current
    val color = if (connected && !waitingForWifi) p.success else p.warning
    val label = when { !connected -> "غير متصل"; waitingForWifi -> "بانتظار Wi‑Fi"; else -> "متصل" }
    val icon = when { !connected -> androidx.compose.material.icons.Icons.Filled.WifiOff; wifi -> Icons.Filled.Wifi
        else -> Icons.Filled.SignalCellularAlt }
    Row(Modifier.clip(CircleShape).background(color.copy(alpha = 0.12f)).border(BorderStroke(1.dp, color.copy(alpha = 0.45f)), CircleShape)
        .semantics(mergeDescendants = true) {}.padding(horizontal = 10.dp, vertical = 6.dp),
        horizontalArrangement = Arrangement.spacedBy(4.dp), verticalAlignment = Alignment.CenterVertically) {
        Icon(icon, contentDescription = null, tint = color, modifier = Modifier.size(14.dp))
        Text(label, style = TextStyles.caption.copy(fontWeight = FontWeight.SemiBold), color = color)
    }
}

fun Modifier.asButton(label: String) = semantics { role = Role.Button }
