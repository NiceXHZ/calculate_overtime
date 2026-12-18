package com.liu.overtime

import android.app.Application
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.drawable.AdaptiveIconDrawable
import androidx.test.core.app.ApplicationProvider
import org.junit.Assert.*
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [28, 35])
class LauncherIconTest {
    @Test fun clockIsCenteredAndInsideCircularMask() {
        val app = ApplicationProvider.getApplicationContext<Application>()
        val icon = app.getDrawable(R.drawable.ic_launcher) as AdaptiveIconDrawable
        if (android.os.Build.VERSION.SDK_INT >= 33) assertNotNull(icon.monochrome)
        val bitmap = Bitmap.createBitmap(256, 256, Bitmap.Config.ARGB_8888)
        icon.setBounds(0, 0, 256, 256)
        icon.draw(Canvas(bitmap))
        val ink = (0 until 256).filter { x ->
            val color = bitmap.getPixel(x, 128)
            Color.alpha(color) == 255 && Color.green(color) < 140
        }
        assertTrue("Clock spans ${ink.first()}..${ink.last()}", ink.first() in 46..60 && ink.last() in 196..210)
        assertTrue(128 in ink)
    }
}
