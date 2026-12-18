package com.liu.overtime

import android.content.Intent
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.net.Uri
import android.view.ViewGroup
import com.liu.overtime.ui.reportShareIntent
import com.liu.overtime.ui.saveReportPng
import java.io.File
import androidx.activity.ComponentActivity
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import com.liu.overtime.ui.ReportMonth
import com.liu.overtime.ui.overtimeColorScheme
import com.liu.overtime.ui.renderReport
import org.junit.Assert.*
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode
import java.time.YearMonth

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [35], qualifiers = "w360dp-h720dp-320dpi")
@GraphicsMode(GraphicsMode.Mode.NATIVE)
class MonthlyReportImageTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()

    @Test fun savesPngAndSharesOnlyTheGeneratedFileWithReadAccess() {
        val context = compose.activity
        val image = Bitmap.createBitmap(24, 42, Bitmap.Config.ARGB_8888)
        val target = File(context.cacheDir, "report-test.png")
        saveReportPng(context.contentResolver, image, target.name, Uri.fromFile(target))
        assertEquals(42, requireNotNull(BitmapFactory.decodeFile(target.path)).height)

        val intent = reportShareIntent(context, image, target.name)
        val uri = requireNotNull(intent.clipData?.getItemAt(0)?.uri)
        assertEquals("image/png", intent.type)
        assertEquals("content", uri.scheme)
        assertEquals("${context.packageName}.reports", uri.authority)
        assertEquals(Intent.FLAG_GRANT_READ_URI_PERMISSION, intent.flags)
        assertEquals(24, context.contentResolver.openInputStream(uri).use { requireNotNull(BitmapFactory.decodeStream(it)).width })
    }

    @Test fun rendersEntireSixWeekMonthAndRemovesTemporaryView() {
        val month = YearMonth.of(2026, 3)
        val report = ReportMonth(month, emptyList(), month.atDay(1), false)
        compose.setContent { androidx.compose.material3.Text("统计") }
        compose.runOnIdle {
            val root = compose.activity.window.decorView as ViewGroup
            val count = root.childCount
            val image = renderReport(root, report, overtimeColorScheme(false))
            assertEquals(count, root.childCount)
            assertEquals(1260, image.width)
            assertTrue(image.height > 3000)
            assertNotEquals(0, image.getPixel(0, image.height - 1))
        }
    }
}
