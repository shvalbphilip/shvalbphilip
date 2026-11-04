package com.philip.roomtv.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.requiredSize
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.text.ExperimentalTextApi
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.Font
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontVariation
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.em
import androidx.compose.ui.unit.sp
import com.philip.roomtv.R

/** Tokens from prototype/nature.css. Where nature.css and the older design system differ, nature.css wins. */
object Nt {
    val Ink = Color(0xFFF6F4EE)
    val Soft = Color(0xFFD6D9DE)
    val Glass = Color(10, 16, 28, 128)              // rgba(10,16,28,.5)
    val GlassStrong = Color(10, 16, 28, 122)        // was .74; lighter glass so the landscape shows through (approved 3 Nov)
    val Edge = Color(255, 255, 255, 51)             // rgba(255,255,255,.2)
    val Focus = Color(0xFFF6F4EE)
    val OnFocus = Color(0xFF101622)
    val Live = Color(0xFF7FE0A8)
    val Base = Color(0xFF101622)
    val Shade = Color(8, 12, 22, 128)               // rgba(8,12,22,.5)
    val ShadeSoft = Color(8, 12, 22, 87)            // rgba(8,12,22,.34)
    val Lit = Color(0xFF3F78D9)
    val SwitchOn = Color(0xFF2F9E68)
    val SwitchOnFocused = Color(0xFF17693F)
    val SwitchOff = Color(255, 255, 255, 66)        // rgba(255,255,255,.26)
    val SwitchOffFocused = Color(16, 22, 34, 77)    // rgba(16,22,34,.3)
    val Sheet = Color(14, 20, 32, 200)              // was solid #0E1420; now glass
    val CcTile = Color(18, 24, 38, 130)             // was .78
    val Track = Color(255, 255, 255, 56)            // rgba(255,255,255,.22)
    val TrackFocused = Color(16, 22, 34, 51)        // rgba(16,22,34,.2)
    val Hairline = Color(255, 255, 255, 26)         // rgba(255,255,255,.1)
}

@OptIn(ExperimentalTextApi::class)
private fun bricolage(w: Int) = Font(
    R.font.bricolage, FontWeight(w),
    variationSettings = FontVariation.Settings(FontVariation.weight(w), FontVariation.Setting("opsz", 96f))
)

@OptIn(ExperimentalTextApi::class)
private fun manrope(w: Int) = Font(R.font.manrope, FontWeight(w), variationSettings = FontVariation.Settings(FontVariation.weight(w)))

/** Bricolage Grotesque, set at its display optical size: almost every display use is 50px or larger. */
val Display = FontFamily(bricolage(300), bricolage(400), bricolage(500), bricolage(700))
val Ui = FontFamily(manrope(400), manrope(500), manrope(600), manrope(700))

/** One line or block of text, in canvas pixels. [ls] and [lh] are in em, like the CSS. */
@Composable
fun Txt(
    text: String,
    size: Int,
    modifier: Modifier = Modifier,
    weight: Int = 600,
    color: Color = Nt.Ink,
    display: Boolean = false,
    ls: Float = 0f,
    lh: Float? = null,
    tnum: Boolean = false,
    align: TextAlign = TextAlign.Start,
    oneLine: Boolean = false
) {
    BasicText(
        text = text,
        modifier = modifier,
        maxLines = if (oneLine) 1 else Int.MAX_VALUE,
        softWrap = !oneLine,
        overflow = TextOverflow.Clip,
        style = TextStyle(
            color = color,
            fontSize = size.sp,
            fontWeight = FontWeight(weight),
            fontFamily = if (display) Display else Ui,
            letterSpacing = ls.em,
            lineHeight = if (lh != null) lh.em else androidx.compose.ui.unit.TextUnit.Unspecified,
            fontFeatureSettings = if (tnum) "tnum" else null,
            textAlign = align
        )
    )
}

/**
 * The 1920×1080 design canvas, scaled to whatever the TV's real screen is. Inside it, 1.dp and 1.sp are one pixel
 * of the design, so every size from nature.css can be used as written.
 */
@Composable
fun DesignCanvas(content: @Composable BoxScope.() -> Unit) {
    BoxWithConstraints(Modifier.fillMaxSize().background(Color.Black), contentAlignment = Alignment.Center) {
        val px = with(LocalDensity.current) { minOf(maxWidth.toPx() / 1920f, maxHeight.toPx() / 1080f) }
        CompositionLocalProvider(LocalDensity provides Density(px, 1f)) {
            Box(Modifier.requiredSize(1920.dp, 1080.dp).clipToBounds().background(Nt.Base), content = content)
        }
    }
}
