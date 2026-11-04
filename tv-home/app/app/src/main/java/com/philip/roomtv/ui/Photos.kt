package com.philip.roomtv.ui

import android.graphics.BitmapFactory
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.IntSize
import com.philip.roomtv.R
import java.util.Calendar

/** A bundled photo and who took it. All 14 are free under the Unsplash License (unsplash.com/license). */
data class Photo(val res: Int, val by: String)

val PHOTOS = listOf(
    Photo(R.drawable.photo_01, "Jonatan Pie"),        // unsplash.com/photos/e2MnKlEFcTg
    Photo(R.drawable.photo_02, "Sora Sagano"),        // unsplash.com/photos/Yw03138NokA
    Photo(R.drawable.photo_03, "Paul Pastourmatzis"), // unsplash.com/photos/KT3WlrL_bsg
    Photo(R.drawable.photo_04, "Dan Otis"),           // unsplash.com/photos/OYFHT4X5isg
    Photo(R.drawable.photo_05, "Wolfgang Hasselmann"),// unsplash.com/photos/pVr6wvUneMk
    Photo(R.drawable.photo_06, "Alan Bowman"),        // unsplash.com/photos/Jy8PdNvEp2w
    Photo(R.drawable.photo_07, "Finge Holden"),       // unsplash.com/photos/ur1CldF6mNw
    Photo(R.drawable.photo_08, "Ed Maughan"),         // unsplash.com/photos/EezLu2p93uM
    Photo(R.drawable.photo_09, "Luo Jin Hong"),       // unsplash.com/photos/ktpaoLtvrBM
    Photo(R.drawable.photo_10, "Jan Oblak"),          // unsplash.com/photos/_u6b920mhJ0
    Photo(R.drawable.photo_11, "Sergio Zhukov"),      // unsplash.com/photos/y40yp7zfK1Q
    Photo(R.drawable.photo_12, "Quentin Jeandel"),    // unsplash.com/photos/gbhGHf3Yku4
    Photo(R.drawable.photo_13, "ran liwen"),          // unsplash.com/photos/LaYnffOYRfQ
    Photo(R.drawable.photo_14, "Jonny Gios")          // unsplash.com/photos/8mTgxXVpGGI
)

/** Today's photo: the same one all day, the next one tomorrow, round all 14. */
fun photoOfDay(): Int {
    val c = Calendar.getInstance()
    val day = (c.timeInMillis + c.get(Calendar.ZONE_OFFSET) + c.get(Calendar.DST_OFFSET)) / 86_400_000L
    return (day % PHOTOS.size).toInt()
}

/** Decoded once each, at 16 bits a pixel (4 MB instead of 8 for a 1080p photo); only the two most recent are kept. */
private val cache = object : LinkedHashMap<Int, ImageBitmap>(4, .75f, true) {
    override fun removeEldestEntry(eldest: MutableMap.MutableEntry<Int, ImageBitmap>?) = size > 2
}

@Composable
private fun photoBitmap(i: Int): ImageBitmap {
    val ctx = LocalContext.current
    return remember(i) {
        cache.getOrPut(i) {
            val o = BitmapFactory.Options().apply { inPreferredConfig = android.graphics.Bitmap.Config.RGB_565 }
            BitmapFactory.decodeResource(ctx.resources, PHOTOS[i % PHOTOS.size].res, o).asImageBitmap()
        }
    }
}

/**
 * A full-screen photo, cropped to fill. A soft shade at the top and bottom keeps the clock, weather and dock
 * readable on any photo. The slideshow's slow drift scales this in a graphics layer, so the photo isn't redrawn.
 */
@Composable
fun PhotoScene(i: Int, modifier: Modifier = Modifier.fillMaxSize()) {
    val img = photoBitmap(i)
    Canvas(modifier) {
        val scale = maxOf(size.width / img.width, size.height / img.height)
        val w = img.width * scale
        val h = img.height * scale
        drawImage(img, dstOffset = IntOffset(((size.width - w) / 2).toInt(), ((size.height - h) / 2).toInt()), dstSize = IntSize(w.toInt(), h.toInt()))
        drawRect(Color(6, 9, 16, 40))
        drawRect(Brush.verticalGradient(listOf(Color(6, 9, 16, 150), Color.Transparent), endY = size.height * .38f))
        drawRect(Brush.verticalGradient(listOf(Color.Transparent, Color(6, 9, 16, 190)), startY = size.height * .52f))
    }
}
