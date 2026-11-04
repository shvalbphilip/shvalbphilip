package com.philip.roomtv.ui

import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.RepeatMode
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.tween
import androidx.compose.animation.core.FastOutSlowInEasing
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.CompositingStrategy
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.scale
import androidx.compose.ui.graphics.drawscope.translate
import androidx.compose.ui.graphics.drawscope.withTransform
import androidx.compose.ui.graphics.vector.PathParser

fun svgPath(d: String): Path = PathParser().parsePathString(d).toPath()

fun hex(rgb: Long, alpha: Float = 1f) = Color(rgb or 0xFF000000).copy(alpha = alpha)

private object ScenePaths {
    val m1 = svgPath("M0 590 C 120 560 170 515 240 505 C 320 495 370 560 450 545 C 530 530 570 440 660 425 C 760 410 800 530 900 540 C 1000 550 1050 470 1130 445 C 1220 418 1270 400 1340 430 C 1420 465 1470 545 1570 530 C 1660 516 1720 470 1790 490 C 1850 508 1890 535 1920 530 V1080 H0Z")
    val m2 = svgPath("M0 680 C 130 640 220 610 330 625 C 450 642 500 690 620 680 C 740 670 790 600 900 600 C 1020 600 1080 680 1200 675 C 1320 670 1370 595 1490 605 C 1610 615 1680 670 1780 655 C 1840 646 1890 650 1920 655 V1080 H0Z")
    val m3 = svgPath("M0 760 C 150 720 260 700 390 720 C 520 740 610 770 740 745 C 860 722 960 700 1090 725 C 1220 750 1310 770 1450 740 C 1590 710 1740 720 1920 745 V1080 H0Z")
    val m4 = svgPath("M0 850 C 300 790 520 830 760 810 C 1040 788 1280 845 1520 815 C 1680 795 1810 815 1920 800 V1080 H0Z")
    val m5 = svgPath("M0 950 C 400 900 800 960 1200 925 C 1500 900 1760 930 1920 915 V1080 H0Z")
    val seaGlint = svgPath("M1210 620h120v6h-120zM1190 650h160v6h-160zM1220 684h110v7h-110zM1170 720h200v7h-200zM1200 760h140v8h-140z")
    val seaShore = svgPath("M0 600 C 240 585 470 590 660 600 Z")
    val treeA = svgPath("M60 0 L96 90 H78 L112 180 H88 L120 280 V340 H0 V280 L32 180 H8 L42 90 H24Z")
    val treeB = svgPath("M85 0 L136 120 H110 L158 240 H124 L170 370 V460 H0 V370 L46 240 H12 L60 120 H34Z")
    val treeC = svgPath("M115 0 L184 160 H150 L214 320 H168 L230 480 V600 H0 V480 L62 320 H16 L80 160 H46Z")
}

/**
 * A full-screen landscape: "mountains", "sea" or "forest". It is drawn once into a texture and then only
 * composited. The prototype's 70-second mist drift is left out: redrawing the gradients every frame took this
 * TV to about 14 frames a second, and a 120px drift over 70 seconds is not visible.
 */
@Composable
fun Scene(name: String, modifier: Modifier = Modifier.fillMaxSize()) {
    if (name == "photo") { PhotoScene(photoOfDay(), modifier); return }
    val dx = 0f
    Canvas(modifier.graphicsLayer { compositingStrategy = CompositingStrategy.Offscreen }) {
        scale(size.width / 1920f, size.height / 1080f, pivot = Offset.Zero) {
            when (name) {
                "sea" -> sea(dx)
                "forest" -> forest()
                else -> mountains(dx)
            }
        }
    }
}

// A soft, blurred ellipse of mist, drawn as a gradient so no real blur is needed on the TV.
private fun DrawScope.fog(cx: Float, cy: Float, rx: Float, ry: Float, color: Color, alpha: Float) {
    withTransform({ translate(cx, cy); scale(1f, ry / rx, pivot = Offset.Zero) }) {
        val r = rx * 1.25f
        drawCircle(Brush.radialGradient(0f to color.copy(alpha = alpha), 0.55f to color.copy(alpha = alpha), 1f to Color.Transparent, center = Offset.Zero, radius = r), r, Offset.Zero)
    }
}

private fun DrawScope.mountains(dx: Float) {
    drawRect(Brush.verticalGradient(0f to hex(0x14213d), .42f to hex(0x31466e), .62f to hex(0x8a7a8c), .72f to hex(0xd9a283), startY = 0f, endY = 1080f), size = Size(1920f, 1080f))
    drawPath(ScenePaths.m1, hex(0x7a7f9a))
    val mist = hex(0xe9cdbb)
    fog(700f + dx, 590f, 900f, 70f, mist, .22f)
    fog(1500f + dx, 620f, 700f, 60f, mist, .18f)
    drawPath(ScenePaths.m2, hex(0x4b5575))
    fog(1000f + dx, 700f, 1100f, 55f, mist, .14f)
    drawPath(ScenePaths.m3, hex(0x2a3450))
    drawPath(ScenePaths.m4, hex(0x161f33))
    drawPath(ScenePaths.m5, hex(0x0c1321))
}

private fun DrawScope.sea(dx: Float) {
    drawRect(Brush.verticalGradient(0f to hex(0x0f2342), .6f to hex(0x3a5f85), 1f to hex(0xe3b48f), startY = 0f, endY = 600f), size = Size(1920f, 600f))
    drawCircle(hex(0xf7e3c4), 62f, Offset(1270f, 470f))
    drawRect(Brush.verticalGradient(0f to hex(0x3f6e8c), 1f to hex(0x07121f), startY = 600f, endY = 1080f), Offset(0f, 600f), Size(1920f, 480f))
    translate(dx, 0f) { drawPath(ScenePaths.seaGlint, hex(0xf7e3c4, .55f)) }
    drawPath(ScenePaths.seaShore, hex(0x23405f))
}

// One row of trees, repeated like the SVG pattern: each tile is the tree path scaled by .62.
private fun DrawScope.trees(path: Path, tileW: Float, offsetX: Float, top: Float, solidTop: Float, color: Color) {
    val w = tileW * .62f
    var x = offsetX - w * kotlin.math.ceil(offsetX / w)
    while (x < 1920f) {
        withTransform({ translate(x, top); scale(.62f, .62f, pivot = Offset.Zero) }) { drawPath(path, color) }
        x += w
    }
    drawRect(color, Offset(0f, solidTop), Size(1920f, 1080f - solidTop))
}

private fun DrawScope.forest() {
    drawRect(Brush.verticalGradient(0f to hex(0x173330), .55f to hex(0x4c7a6a), .8f to hex(0xc9d3a9), startY = 0f, endY = 1080f), size = Size(1920f, 1080f))
    trees(ScenePaths.treeA, 120f, 0f, 390f, 600f, hex(0x6f9786))
    trees(ScenePaths.treeB, 170f, 40f, 430f, 715f, hex(0x35604f))
    trees(ScenePaths.treeC, 230f, -30f, 460f, 831f, hex(0x12281f))
}

/** The monkey helper. [asleep] closes its eyes, as on the slideshow. Drawn on a 100×100 grid. */
@Composable
fun Monkey(asleep: Boolean, modifier: Modifier) {
    val smile = remember { svgPath("M40 67q10 8 20 0") }
    val eyesShut = remember { svgPath("M31 45q7 6 14 0M55 45q7 6 14 0") }
    val sleepMouth = remember { svgPath("M44 68q6 4 12 0") }
    Canvas(modifier) {
        scale(size.width / 100f, size.height / 100f, pivot = Offset.Zero) {
            val fur = hex(0x74492b)
            val face = hex(0xeccba2)
            val ink = hex(0x20140d)
            drawCircle(fur, 13f, Offset(15f, 50f)); drawCircle(fur, 13f, Offset(85f, 50f))
            if (!asleep) { drawCircle(hex(0xd9a97a), 7f, Offset(15f, 50f)); drawCircle(hex(0xd9a97a), 7f, Offset(85f, 50f)) }
            drawCircle(fur, 38f, Offset(50f, 50f))
            drawCircle(face, 17f, Offset(37f, 44f)); drawCircle(face, 17f, Offset(63f, 44f))
            drawOval(face, Offset(24f, 47f), Size(52f, 34f))
            if (asleep) {
                drawPath(eyesShut, ink, style = Stroke(3.5f, cap = StrokeCap.Round))
                drawPath(sleepMouth, ink, style = Stroke(3f, cap = StrokeCap.Round))
            } else {
                drawOval(ink, Offset(33.5f, 38f), Size(9f, 14f)); drawOval(ink, Offset(57.5f, 38f), Size(9f, 14f))
                drawPath(smile, ink, style = Stroke(3f, cap = StrokeCap.Round))
            }
        }
    }
}

/** The weather icons from the forecast page, on a 24×24 grid. */
@Composable
fun WeatherIcon(kind: String, modifier: Modifier) {
    val moon = remember { svgPath("M20 14.5A8 8 0 1 1 9.5 4a6.5 6.5 0 0 0 10.5 10.5z") }
    val cloud = remember { svgPath("M7 18a4.5 4.5 0 0 1-.6-8.96A6 6 0 0 1 18 10.5 3.75 3.75 0 0 1 17.5 18z") }
    Canvas(modifier) {
        scale(size.width / 24f, size.height / 24f, pivot = Offset.Zero) {
            when (kind) {
                "cloud" -> drawPath(cloud, hex(0xcfd5de))
                "sun" -> drawCircle(hex(0xffc94a), 6f, Offset(12f, 12f))
                else -> drawPath(moon, hex(0xe9e4d4))
            }
        }
    }
}

@Suppress("unused")
private val linear = LinearEasing
