package com.liu.overtime.ui

import android.content.ClipData
import android.content.ContentResolver
import android.content.ContentValues
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.net.Uri
import android.os.Build
import android.provider.MediaStore
import android.view.View.MeasureSpec
import android.view.ViewGroup
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.Image
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.IosShare
import androidx.compose.material.icons.outlined.AddPhotoAlternate
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.platform.ComposeView
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import androidx.core.content.FileProvider
import androidx.core.view.drawToBitmap
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import java.io.File

@Composable
internal fun ReportPreview(report: ReportMonth, dismiss: () -> Unit) {
    val context = LocalContext.current
    val root = LocalView.current.rootView as ViewGroup
    val scheme = MaterialTheme.colorScheme
    val scope = rememberCoroutineScope()
    val name = "加班月报-${report.month}.png"
    val gallery = Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q
    var image by remember { mutableStateOf<Bitmap?>(null) }
    var busy by remember { mutableStateOf(false) }
    var saved by remember { mutableStateOf(false) }
    var error by remember { mutableStateOf<String?>(null) }

    LaunchedEffect(report, scheme) {
        try {
            image = renderReport(root, report, scheme)
        } catch (_: Exception) {
            error = "无法生成图片，请稍后重试。"
        }
    }

    fun output(share: Boolean, destination: Uri? = null) {
        val bitmap = image ?: return
        if (busy) return
        busy = true
        error = null
        scope.launch {
            try {
                if (share) {
                    val intent = withContext(Dispatchers.IO) { reportShareIntent(context, bitmap, name) }
                    context.startActivity(Intent.createChooser(intent, "分享月报图片"))
                } else {
                    withContext(Dispatchers.IO) { saveReportPng(context.contentResolver, bitmap, name, destination) }
                    saved = true
                }
            } catch (cancelled: CancellationException) {
                throw cancelled
            } catch (_: Exception) {
                error = if (share) "无法分享图片，请稍后重试。" else "保存失败，请再试一次。"
            } finally {
                busy = false
            }
        }
    }
    val picker = rememberLauncherForActivityResult(ActivityResultContracts.CreateDocument("image/png")) {
        if (it != null) output(false, it)
    }

    Dialog(onDismissRequest = { if (!busy) dismiss() }, properties = DialogProperties(usePlatformDefaultWidth = false)) {
        Surface(Modifier.widthIn(max = 600.dp).fillMaxWidth().fillMaxHeight(.95f), shape = RoundedCornerShape(24.dp)) {
            Column {
                Box(Modifier.fillMaxWidth().padding(horizontal = 12.dp), contentAlignment = Alignment.Center) {
                    TextButton(dismiss, Modifier.align(Alignment.CenterStart), enabled = !busy) { Text("关闭") }
                    Text("月报图片", style = MaterialTheme.typography.titleMedium)
                }
                Box(Modifier.weight(1f).fillMaxWidth(), contentAlignment = Alignment.TopCenter) {
                    val bitmap = image
                    if (bitmap != null) {
                        Column(Modifier.verticalScroll(rememberScrollState()).padding(16.dp)) {
                            Image(bitmap.asImageBitmap(), "${report.title}加班月报图片，包含指标、月历、月度一瞥和每周加班",
                                Modifier.fillMaxWidth().aspectRatio(bitmap.width.toFloat() / bitmap.height)
                                    .clip(RoundedCornerShape(16.dp)))
                        }
                    } else if (error == null) {
                        CircularProgressIndicator(Modifier.align(Alignment.Center))
                    }
                }
                error?.let { Text(it, Modifier.padding(12.dp), color = MaterialTheme.colorScheme.error) }
                if (image != null) {
                    FlowRow(Modifier.fillMaxWidth().padding(12.dp), horizontalArrangement = Arrangement.spacedBy(12.dp),
                        maxItemsInEachRow = if (LocalDensity.current.fontScale >= 1.4f) 1 else 2) {
                        FilledTonalButton({
                            if (gallery) output(false) else picker.launch(name)
                        }, Modifier.weight(1f), enabled = !busy && !saved, contentPadding = PaddingValues(8.dp)) {
                            Icon(Icons.Outlined.AddPhotoAlternate, null, Modifier.size(18.dp))
                            Spacer(Modifier.width(6.dp))
                            Text(when {
                                saved -> if (gallery) "已保存到照片" else "已保存"
                                gallery -> "保存到照片"
                                else -> "保存图片"
                            })
                        }
                        Button({ output(true) }, Modifier.weight(1f), enabled = !busy) {
                            Icon(Icons.Outlined.IosShare, null, Modifier.size(18.dp))
                            Spacer(Modifier.width(6.dp))
                            Text("分享")
                        }
                    }
                }
            }
        }
    }
}

// Attach only for measurement and drawing so the full page is independent of screen size and scroll position.
internal fun renderReport(root: ViewGroup, report: ReportMonth, scheme: ColorScheme): Bitmap {
    val view = ComposeView(root.context)
    view.setContent {
        MaterialTheme(colorScheme = scheme) {
            CompositionLocalProvider(LocalDensity provides Density(3f, 1f)) {
                Surface(color = scheme.background) {
                    Column(Modifier.padding(18.dp), verticalArrangement = Arrangement.spacedBy(15.dp)) {
                        AttendanceHeading("加班", "月报", report.title, "MONTHLY REPORT")
                        ReportContent(report, null)
                    }
                }
            }
        }
    }
    try {
        root.addView(view, 0, 0)
        view.measure(MeasureSpec.makeMeasureSpec(1260, MeasureSpec.EXACTLY), MeasureSpec.makeMeasureSpec(0, MeasureSpec.UNSPECIFIED))
        view.layout(0, 0, view.measuredWidth, view.measuredHeight)
        return view.drawToBitmap()
    } finally {
        root.removeView(view)
        view.disposeComposition()
    }
}

internal fun reportShareIntent(context: Context, bitmap: Bitmap, name: String): Intent {
    val dir = File(context.cacheDir, "reports").apply { mkdirs() }
    val expiry = System.currentTimeMillis() - 86_400_000L
    dir.listFiles()?.filter { it.lastModified() < expiry }?.forEach { it.delete() }
    val file = File.createTempFile(name.removeSuffix(".png") + "-", ".png", dir)
    file.outputStream().use { check(bitmap.compress(Bitmap.CompressFormat.PNG, 100, it)) }
    val uri = FileProvider.getUriForFile(context, "${context.packageName}.reports", file)
    return Intent(Intent.ACTION_SEND).apply {
        type = "image/png"
        clipData = ClipData.newRawUri(name, uri)
        putExtra(Intent.EXTRA_STREAM, uri)
        addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
    }
}

internal fun saveReportPng(resolver: ContentResolver, bitmap: Bitmap, name: String, destination: Uri?) {
    val uri = destination ?: run {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) error("请选择保存位置")
        val values = ContentValues().apply {
            put(MediaStore.Images.Media.DISPLAY_NAME, name)
            put(MediaStore.Images.Media.MIME_TYPE, "image/png")
            put(MediaStore.Images.Media.RELATIVE_PATH, "Pictures/加班月报")
            put(MediaStore.Images.Media.IS_PENDING, 1)
        }
        checkNotNull(resolver.insert(MediaStore.Images.Media.EXTERNAL_CONTENT_URI, values))
    }
    try {
        checkNotNull(resolver.openOutputStream(uri)).use { check(bitmap.compress(Bitmap.CompressFormat.PNG, 100, it)) }
        if (destination == null && Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            val values = ContentValues().apply { put(MediaStore.Images.Media.IS_PENDING, 0) }
            check(resolver.update(uri, values, null, null) > 0)
        }
    } catch (failure: Exception) {
        if (destination == null) resolver.delete(uri, null, null)
        throw failure
    }
}
