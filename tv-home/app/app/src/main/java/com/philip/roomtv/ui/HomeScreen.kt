package com.philip.roomtv.ui

import android.graphics.Bitmap
import android.graphics.BlurMaskFilter
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Image
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.State
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.drawWithCache
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.draw.scale
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.BlendMode
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.CompositingStrategy
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.TransformOrigin
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import com.philip.roomtv.APP_BY_ID
import com.philip.roomtv.RoomTv
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.launch

// Dock geometry in design pixels. Tiles are 40% bigger than the first design (158x95), so the row of ten
// no longer fits across the screen: it glides sideways as focus moves, with the next tile peeking in.
private const val TILE_W = 220
private const val TILE_H = 132
private const val PITCH = 244
private const val LEFT = 80
private const val TOP = 124          // headroom above the cards, so the lifted card and its halo are never cut
private const val DOCK_H = TOP + TILE_H + 62
private const val FADE = 120f        // soft fade where the row runs off a screen edge

@Composable
fun BoxScope.HomeScreen(s: RoomTv) {
    val wx = s.weather()
    if (s.showWx && !s.offline) {
        val on = s.zone == "wx"
        val ink = if (on) Nt.OnFocus else Nt.Ink
        Row(
            Modifier.offset(84.dp, 42.dp).scale(focusScale(on, 1.03f)).surface(32.dp, focusColor(on, Color.Transparent, 180), edge = false)
                .padding(start = 12.dp, top = 12.dp, bottom = 12.dp, end = 34.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(30.dp)
        ) {
            Txt(wx.temp, 200, weight = 300, display = true, ls = -.04f, lh = 1f, tnum = true, color = ink, oneLine = true)
            Column {
                Txt(wx.city, 64, weight = 700, ls = -.01f, lh = 1.05f, color = ink, oneLine = true)
                Txt(wx.cond, 34, weight = 500, color = ink, modifier = Modifier.padding(top = 8.dp), oneLine = true)
                Txt(wx.hl, 30, weight = 500, color = if (on) ink else Nt.Soft, modifier = Modifier.padding(top = 2.dp), oneLine = true)
            }
        }
    }

    Column(Modifier.align(Alignment.TopEnd).padding(top = 54.dp, end = 96.dp), horizontalAlignment = Alignment.End) {
        Txt(s.clockText(), 110, weight = 300, display = true, ls = -.03f, lh = 1f, tnum = true, oneLine = true)
        Txt(s.dateText(), 29, weight = 500, modifier = Modifier.padding(top = 6.dp), oneLine = true)
    }

    // The dock runs to both screen edges, so tiles can glide off under them.
    Column(Modifier.align(Alignment.BottomStart).padding(bottom = 56.dp).fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(18.dp)) {
        val focused = if (s.zone == "apps") s.dock.getOrNull(s.ai)?.let { APP_BY_ID[it] } else null
        if (s.tb("shelfOn") && focused != null) {
            Column(Modifier.padding(start = LEFT.dp)) {
                Txt(focused.where, 24, color = Nt.Soft)
                Txt(focused.name, 96, weight = 500, display = true, ls = -.03f, lh = 1f)
            }
        }
        Dock(s)
    }
    TopBar(s)

    if (s.helper) Monkey(asleep = false, modifier = Modifier.align(Alignment.BottomEnd).padding(end = 96.dp, bottom = 44.dp).size(68.dp))
}

@Composable
private fun Dock(s: RoomTv) {
    val items = s.dockItems()
    val maxScroll = (LEFT + items.size * PITCH - 24 - 1920 + LEFT).coerceAtLeast(0)
    val target = (LEFT + s.ai * PITCH + TILE_W + 60 - 1920).coerceIn(0, maxScroll).toFloat()
    val scroll = animateFloatAsState(target, spring(dampingRatio = 0.8f, stiffness = 180f), label = "dockScroll")
    val focusOn = s.zone == "apps"
    Box(
        Modifier.fillMaxWidth().height(DOCK_H.dp).clipToBounds()
            // Fade the row out at an edge only where tiles really continue past it.
            .graphicsLayer { compositingStrategy = CompositingStrategy.Offscreen }
            .drawWithContent {
                drawContent()
                val w = size.width
                val unit = w / 1920f
                val left = (scroll.value / FADE).coerceIn(0f, 1f) * FADE * unit
                val right = ((maxScroll - scroll.value) / FADE).coerceIn(0f, 1f) * FADE * unit
                drawRect(
                    Brush.horizontalGradient(
                        0f to (if (left > 1f) Color.Transparent else Color.Black),
                        (left / w) to Color.Black,
                        (1f - right / w) to Color.Black,
                        1f to (if (right > 1f) Color.Transparent else Color.Black)
                    ),
                    blendMode = BlendMode.DstIn
                )
            }
    ) {
        items.forEachIndexed { i, id ->
            val spread = if (!focusOn || i == s.ai) 0 else if (i < s.ai) -1 else 1
            val apart = animateFloatAsState(spread * 38f, spring(dampingRatio = 0.6f, stiffness = 260f), label = "apart")
            Box(
                Modifier.size(TILE_W.dp, DOCK_H.dp)
                    .graphicsLayer { translationX = (LEFT + i * PITCH).dp.toPx() - scroll.value.dp.toPx() + apart.value.dp.toPx() }
            ) {
                BannerCard(s, id, on = focusOn && s.ai == i, w = TILE_W.dp, h = TILE_H.dp, top = TOP.dp, badge = if (i < 9 && id != "all") (i + 1).toString() else null, moving = s.moving && s.ai == i)
            }
        }
    }
}

/** A soft warm halo, blurred once into a bitmap and then only drawn: a live blur cost this TV most of its frame time. */
private fun haloBitmap(w: Int, h: Int, radius: Float, blur: Float): Pair<ImageBitmap, Float> {
    val pad = blur * 2.2f
    val bmp = Bitmap.createBitmap((w + 2 * pad).toInt(), (h + 2 * pad).toInt(), Bitmap.Config.ARGB_8888)
    val paint = android.graphics.Paint(android.graphics.Paint.ANTI_ALIAS_FLAG).apply {
        color = 0xFFFFE9C4.toInt()
        maskFilter = BlurMaskFilter(blur, BlurMaskFilter.Blur.NORMAL)
    }
    android.graphics.Canvas(bmp).drawRoundRect(pad, pad, pad + w, pad + h, radius, radius, paint)
    return bmp.asImageBitmap() to pad
}

/**
 * One app tile with its real banner: the dock and All apps both use it. Focus lifts it with a bouncy spring,
 * tilts it in from the side focus came from, sweeps a band of light across it and wraps it in a warm halo.
 */
@Composable
fun BannerCard(s: RoomTv, id: String, on: Boolean, w: Dp, h: Dp, top: Dp, badge: String?, moving: Boolean = false) {
    val app = APP_BY_ID[id]
    val name = app?.name ?: "All apps"
    val banner = remember(id) { app?.let { s.sys.banner(it.pkg) } }
    val pop = animateFloatAsState(if (on) 1f else 0f, spring(dampingRatio = 0.5f, stiffness = 320f), label = "pop")
    val tilt = remember { Animatable(0f) }
    val sweep = remember { Animatable(1f) }
    LaunchedEffect(on) {
        if (on) {
            tilt.snapTo(s.dockDir * 5f)
            sweep.snapTo(0f)
            coroutineScope {
                launch { tilt.animateTo(0f, spring(dampingRatio = 0.32f, stiffness = 170f)) }
                launch { sweep.animateTo(1f, tween(900)) }
            }
        }
    }
    val radius = 22.dp
    val shape = RoundedCornerShape(radius)
    val ink = if (on) Nt.OnFocus else Nt.Ink
    Box(Modifier.width(w).height(top + h + 62.dp)) {
        Box(
            Modifier
                .offset(y = top)
                .size(w, h)
                .graphicsLayer {
                    val p = pop.value
                    transformOrigin = TransformOrigin(0.5f, 0.85f)
                    val sc = 1f + 0.3f * p
                    scaleX = sc; scaleY = sc
                    translationY = -34.dp.toPx() * p
                    rotationZ = tilt.value
                }
                .drawWithCache {
                    val (halo, pad) = haloBitmap(size.width.toInt(), size.height.toInt(), radius.toPx(), 26.dp.toPx())
                    onDrawBehind {
                        val p = pop.value.coerceIn(0f, 1f)
                        if (p > 0.01f) drawImage(halo, Offset(-pad, -pad + 12.dp.toPx() * p), alpha = 0.55f * p)
                    }
                }
                .drawBehind {
                    if (moving) {
                        val g = 10.dp.toPx()
                        drawRoundRect(
                            Nt.Focus, Offset(-g, -g), Size(size.width + 2 * g, size.height + 2 * g), CornerRadius(30.dp.toPx()),
                            style = Stroke(4.dp.toPx(), pathEffect = PathEffect.dashPathEffect(floatArrayOf(14f, 9f)))
                        )
                    }
                }
                .surface(radius, focusColor(on, Nt.Glass, 120))
                .drawWithContent {
                    drawContent()
                    val t = sweep.value
                    if (t < 1f) {
                        val x = -size.width * 0.6f + (size.width * 2.2f) * t
                        drawRect(
                            Brush.linearGradient(
                                listOf(Color.Transparent, Color.White.copy(alpha = 0.55f), Color.Transparent),
                                start = Offset(x, 0f), end = Offset(x + size.width * 0.5f, size.height)
                            )
                        )
                    }
                },
            contentAlignment = Alignment.Center
        ) {
            when {
                banner != null -> Image(banner, null, Modifier.fillMaxSize().clip(shape), contentScale = ContentScale.Crop)
                id == "movies" -> LineIcon("film", ink, Modifier.size(56.dp))
                else -> Txt(app?.mono ?: "+", 46, weight = 700, display = true, ls = -.03f, color = ink, oneLine = true)
            }
            if (badge != null && banner == null) Txt(badge, 22, color = ink, modifier = Modifier.align(Alignment.TopStart).padding(start = 12.dp, top = 8.dp).alpha(.8f))
        }
        Txt(
            name, 26, lh = 1.1f, align = TextAlign.Center, oneLine = true,
            color = if (on) Nt.Ink else Nt.Soft,
            modifier = Modifier.width(w).offset(y = top + h + 22.dp)
        )
    }
}
