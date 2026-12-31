package com.example.field_report_mvp

import android.app.AlertDialog
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Rect
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.view.PixelCopy
import java.io.ByteArrayOutputStream
import android.content.ActivityNotFoundException
import android.content.ClipData
import android.content.ComponentName
import android.content.Intent
import android.net.Uri
import android.text.Editable
import android.text.TextWatcher
import android.view.View
import android.view.ViewGroup
import android.webkit.WebView
import android.widget.ArrayAdapter
import android.widget.EditText
import android.widget.LinearLayout
import android.widget.ListView
import android.widget.TextView
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.Locale
import android.content.pm.PackageManager
import android.provider.Settings

class MainActivity : FlutterActivity() {
    companion object {
        private const val CHANNEL = "field_report/file_opener"
    }

    private fun createUpdateBackup(snapshot: String): File =
        UpdateBackup.create(File(applicationInfo.dataDir), filesDir, snapshot)

    @Suppress("DEPRECATION")
    private fun installVerifiedUpdate(apk: File, expectedVersion: Int): String {
        check(packageName == "com.example.field_report_mvp") { "Test app cannot install stable updates" }
        val allowed = File(cacheDir, "fieldone_updates").canonicalFile
        check(apk.canonicalFile.parentFile == allowed && apk.isFile &&
            apk.name == "FieldOne_BUILD${expectedVersion}_FINAL.apk") { "Invalid APK path" }
        val flags = if (Build.VERSION.SDK_INT >= 28)
                    PackageManager.GET_SIGNING_CERTIFICATES or PackageManager.GET_SIGNATURES
                    else PackageManager.GET_SIGNATURES
        val installed = packageManager.getPackageInfo(packageName, flags)
        val incoming = packageManager.getPackageArchiveInfo(apk.absolutePath, flags)
            ?: error("Invalid APK")
        fun version(info: android.content.pm.PackageInfo): Long =
            if (Build.VERSION.SDK_INT >= 28) info.longVersionCode else info.versionCode.toLong()
        check(incoming.packageName == packageName && version(incoming) == expectedVersion.toLong() &&
            version(incoming) > version(installed)) { "Package or version mismatch" }
        fun certificates(info: android.content.pm.PackageInfo): Set<String> {
            val signers = if (Build.VERSION.SDK_INT >= 28) info.signingInfo?.apkContentsSigners ?: info.signatures
                          else info.signatures
            return signers?.map { it.toCharsString() }?.toSet().orEmpty()
        }
        val currentCerts = certificates(installed)
        val incomingCerts = certificates(incoming)
        check(currentCerts.isNotEmpty() && currentCerts == incomingCerts) { "APK signing certificate mismatch" }
        if (Build.VERSION.SDK_INT >= 26 && !packageManager.canRequestPackageInstalls()) {
            startActivity(Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES, Uri.parse("package:$packageName")))
            return "permission_required"
        }
        val uri = FileProvider.getUriForFile(this, "$packageName.fileprovider", apk)
        startActivity(Intent(Intent.ACTION_VIEW).apply {
            setDataAndType(uri, "application/vnd.android.package-archive")
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        })
        return "installer_opened"
    }

    private data class OpenTarget(
        val label: String,
        val packageName: String,
        val className: String,
        val mimeType: String
    )

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger,
            "fieldone/map_capture").setMethodCallHandler { call, result ->
            if (call.method != "capture") {
                result.notImplemented()
                return@setMethodCallHandler
            }
            if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) {
                result.error("UNSUPPORTED_ANDROID", "Android 8.0 이상에서 지도를 캡처할 수 있습니다.", null)
                return@setMethodCallHandler
            }
            try {
                val x = call.argument<Int>("x") ?: 0
                val y = call.argument<Int>("y") ?: 0
                val width = call.argument<Int>("width") ?: 0
                val height = call.argument<Int>("height") ?: 0
                val decor = window.decorView
                if (width < 50 || height < 50 || width > 4096 || height > 4096 ||
                    x < 0 || y < 0 || x + width > decor.width || y + height > decor.height) {
                    result.error("BAD_RECT", "캡처 영역이 화면을 벗어났습니다.", null)
                    return@setMethodCallHandler
                }
                fun findWebView(view: View): WebView? {
                    if (view is WebView && view.width > 0 && view.height > 0) return view
                    if (view is ViewGroup) {
                        for (i in 0 until view.childCount) {
                            val found = findWebView(view.getChildAt(i))
                            if (found != null) return found
                        }
                    }
                    return null
                }
                fun isMostlyBlack(bmp: Bitmap): Boolean {
                    val stepX = maxOf(1, bmp.width / 8)
                    val stepY = maxOf(1, bmp.height / 8)
                    var nonBlack = 0
                    var px = stepX / 2
                    while (px < bmp.width) {
                        var py = stepY / 2
                        while (py < bmp.height) {
                            val c = bmp.getPixel(px, py)
                            if (Color.red(c) > 8 || Color.green(c) > 8 || Color.blue(c) > 8) {
                                nonBlack++
                                if (nonBlack >= 3) return false
                            }
                            py += stepY
                        }
                        px += stepX
                    }
                    return true
                }
                fun captureWebViewFallback(): ByteArray? {
                    val webView = findWebView(decor) ?: return null
                    val w = webView.width
                    val h = webView.height
                    if (w < 50 || h < 50) return null
                    val fb = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888)
                    return try {
                        val canvas = Canvas(fb)
                        webView.draw(canvas)
                        val out = ByteArrayOutputStream()
                        fb.compress(Bitmap.CompressFormat.PNG, 100, out)
                        out.toByteArray()
                    } finally {
                        fb.recycle()
                    }
                }
                val bitmap = Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888)
                PixelCopy.request(window, Rect(x, y, x + width, y + height), bitmap,
                    { code ->
                        if (code == PixelCopy.SUCCESS) {
                            try {
                                val bytes = if (isMostlyBlack(bitmap)) {
                                    captureWebViewFallback() ?: run {
                                        val out = ByteArrayOutputStream()
                                        bitmap.compress(Bitmap.CompressFormat.PNG, 100, out)
                                        out.toByteArray()
                                    }
                                } else {
                                    val out = ByteArrayOutputStream()
                                    bitmap.compress(Bitmap.CompressFormat.PNG, 100, out)
                                    out.toByteArray()
                                }
                                result.success(bytes)
                            } catch (e: Exception) {
                                result.error("ENCODE_FAILED", e.message, null)
                            } finally { bitmap.recycle() }
                        } else {
                            bitmap.recycle()
                            val fallbackBytes = captureWebViewFallback()
                            if (fallbackBytes != null) {
                                result.success(fallbackBytes)
                            } else {
                                result.error("PIXEL_COPY_FAILED", "PixelCopy result: $code", null)
                            }
                        }
                    }, Handler(Looper.getMainLooper()))
            } catch (e: Exception) {
                result.error("CAPTURE_FAILED", e.message, null)
            }
        }
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            CHANNEL
        ).setMethodCallHandler { call, result ->
            if (call.method == "getAppVersion") {
                try {
                    @Suppress("DEPRECATION")
                    val info = packageManager.getPackageInfo(packageName, 0)
                    @Suppress("DEPRECATION")
                    val build = if (android.os.Build.VERSION.SDK_INT >= 28) {
                        info.longVersionCode
                    } else {
                        info.versionCode.toLong()
                    }
                    result.success(mapOf(
                        "versionCode" to build,
                        "versionName" to (info.versionName ?: ""),
                        "packageName" to packageName
                    ))
                } catch (error: Exception) {
                    result.error("APP_VERSION_FAILED", error.message, null)
                }
                return@setMethodCallHandler
            }
            if (call.method == "backupBeforeUpdate") {
                val snapshot = call.argument<String>("preferencesJson")
                if (snapshot.isNullOrEmpty()) {
                    result.error("BACKUP_FAILED", "Missing survey snapshot", null)
                    return@setMethodCallHandler
                }
                Thread {
                    try {
                        val backup = createUpdateBackup(snapshot)
                        runOnUiThread { result.success(backup.absolutePath) }
                    } catch (e: Exception) {
                        runOnUiThread { result.error("BACKUP_FAILED", e.message, null) }
                    }
                }.start()
                return@setMethodCallHandler
            }
            if (call.method == "latestUpdateBackup") {
                val latest = File(filesDir, "fieldone_update_backups").listFiles()
                    ?.filter { it.isFile && it.name.startsWith("backup-") && it.extension == "zip" }
                    ?.maxByOrNull { it.lastModified() }
                result.success(latest?.absolutePath)
                return@setMethodCallHandler
            }
            if (call.method == "installUpdate") {
                try {
                    val path = call.argument<String>("path") ?: error("Missing APK")
                    val version = call.argument<Int>("versionCode") ?: error("Missing version")
                    result.success(installVerifiedUpdate(File(path), version))
                } catch (e: Exception) {
                    result.error("INSTALL_FAILED", e.message, null)
                }
                return@setMethodCallHandler
            }
            if (call.method == "openWebsite") {
                val rawUrl = call.argument<String>("url") ?: ""
                val webUri = Uri.parse(rawUrl)
                if (webUri.scheme != "https" ||
                    webUri.host != "fieldon-survey.vercel.app" ||
                    !webUri.userInfo.isNullOrEmpty()) {
                    result.error("INVALID_URL", "Only the official FieldOne website is allowed", null)
                    return@setMethodCallHandler
                }
                try {
                    startActivity(Intent(Intent.ACTION_VIEW, webUri))
                    result.success(null)
                } catch (error: Exception) {
                    result.error("BROWSER_FAILED", error.message ?: "No browser available", null)
                }
                return@setMethodCallHandler
            }
            if (call.method == "shareAttachments") {
                try {
                    val paths = call.argument<List<String>>( "paths") ?: emptyList()
                    if (paths.isEmpty()) throw IllegalArgumentException("첨부파일이 없습니다.")
                    val uris = ArrayList<Uri>()
                    for (path in paths) {
                        val file = File(path)
                        if (!file.exists() || file.length() == 0L) {
                            throw IllegalArgumentException("첨부파일이 없습니다: ${file.name}")
                        }
                        val shared = prepareFileForProvider(file)
                        uris.add(FileProvider.getUriForFile(this,
                            "${applicationContext.packageName}.fileprovider", shared))
                    }
                    val intent = Intent(if (uris.size == 1) Intent.ACTION_SEND
                        else Intent.ACTION_SEND_MULTIPLE).apply {
                        type = "application/octet-stream"
                        putExtra(Intent.EXTRA_SUBJECT, call.argument<String>("subject") ?: "현장조사 자료")
                        putExtra(Intent.EXTRA_TEXT, call.argument<String>("text") ?: "첨부 자료를 확인해 주세요.")
                        if (uris.size == 1) putExtra(Intent.EXTRA_STREAM, uris[0])
                        else putParcelableArrayListExtra(Intent.EXTRA_STREAM, uris)
                        addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                        clipData = ClipData.newRawUri("FieldOne document", uris.first()).apply {
                            for (i in 1 until uris.size) addItem(ClipData.Item(uris[i]))
                        }
                    }
                    startActivity(Intent.createChooser(intent,
                        call.argument<String>("title") ?: "이메일 앱 선택"))
                    result.success(mapOf("status" to "launched"))
                } catch (error: Exception) {
                    result.success(mapOf("status" to "error",
                        "message" to (error.message ?: "공유 화면을 열지 못했습니다.")))
                }
                return@setMethodCallHandler
            }
            if (call.method != "openWithChooser") {
                result.notImplemented()
                return@setMethodCallHandler
            }

            val path = call.argument<String>("path")
            val mimeType =
                call.argument<String>("mimeType")
                    ?: "application/octet-stream"
            val title =
                call.argument<String>("title")
                    ?: "파일을 열 앱 선택"

            if (path.isNullOrBlank()) {
                result.success(
                    mapOf(
                        "status" to "error",
                        "message" to "파일 경로가 없습니다."
                    )
                )
                return@setMethodCallHandler
            }

            val file = File(path)
            if (!file.exists()) {
                result.success(
                    mapOf(
                        "status" to "missing",
                        "message" to "생성된 파일을 찾을 수 없습니다."
                    )
                )
                return@setMethodCallHandler
            }

            try {
                // path_provider의 Documents 경로(app_flutter)는 Android
                // FileProvider의 files-path 밖에 있을 수 있다. 열기 전용
                // 사본을 cacheDir 아래로 복사하여 어떤 저장 경로에서도
                // 안전하게 content:// URI를 만들 수 있게 한다.
                val shareableFile = prepareFileForProvider(file)
                val uri = FileProvider.getUriForFile(
                    this,
                    "${applicationContext.packageName}.fileprovider",
                    shareableFile
                )
                launchSystemChooser(
                    uri = uri,
                    file = shareableFile,
                    requestedMimeType = mimeType,
                    title = title
                )
                result.success(mapOf("status" to "launched"))
            } catch (error: ActivityNotFoundException) {
                result.success(
                    mapOf(
                        "status" to "no_app",
                        "message" to
                            "이 파일을 열 수 있는 앱이 설치되어 있지 않습니다."
                    )
                )
            } catch (error: Exception) {
                result.success(
                    mapOf(
                        "status" to "error",
                        "message" to (
                            error.message
                                ?: "앱 선택창을 열지 못했습니다."
                            )
                    )
                )
            }
        }
    }

    private fun prepareFileForProvider(source: File): File {
        val sharedDirectory = File(cacheDir, "shared_documents")
        if (!sharedDirectory.exists() && !sharedDirectory.mkdirs()) {
            throw IllegalStateException("파일 열기용 임시 폴더를 만들지 못했습니다.")
        }
        val safeName = source.name
            .replace(Regex("""[\\/:*?"<>|]"""), "_")
            .ifBlank { "generated_document" }
        // Separate copies prevent a later export with the same name from
        // replacing an attachment still being read by another app.
        val sessionDirectory = File(sharedDirectory, java.util.UUID.randomUUID().toString())
        check(sessionDirectory.mkdirs()) { "파일 열기용 임시 폴더를 만들지 못했습니다." }
        val target = File(sessionDirectory, safeName)
        if (source.canonicalPath != target.canonicalPath) {
            source.inputStream().use { input ->
                target.outputStream().use { output ->
                    input.copyTo(output)
                }
            }
        }
        if (!target.exists() || target.length() <= 0L) {
            throw IllegalStateException("파일 열기용 사본을 만들지 못했습니다.")
        }
        return target
    }

    private fun candidateMimeTypes(
        requestedMimeType: String,
        fileName: String
    ): List<String> {
        val lowerName = fileName.lowercase(Locale.ROOT)
        val candidates = mutableListOf(requestedMimeType)

        if (lowerName.endsWith(".hwpx")) {
            candidates.addAll(
                listOf(
                    "application/hwp+zip",
                    "application/vnd.hancom.hwpx",
                    "application/x-hwp",
                    "application/haansofthwp",
                    "application/zip"
                )
            )
        }
        if (lowerName.endsWith(".xlsx")) {
            candidates.addAll(
                listOf(
                    "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet",
                    "application/vnd.ms-excel",
                    "application/zip"
                )
            )
        }

        candidates.add("application/octet-stream")
        candidates.add("*/*")
        return candidates.distinct()
    }

    private fun buildViewIntent(
        uri: Uri,
        mimeType: String,
        fileName: String
    ): Intent {
        return Intent(Intent.ACTION_VIEW).apply {
            setDataAndType(uri, mimeType)
            addCategory(Intent.CATEGORY_DEFAULT)
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            clipData = ClipData.newRawUri(fileName, uri)
        }
    }

    private fun queryOpenTargets(
        uri: Uri,
        file: File,
        requestedMimeType: String
    ): List<OpenTarget> {
        val targets = linkedMapOf<String, OpenTarget>()
        val mimeTypes = candidateMimeTypes(
            requestedMimeType,
            file.name
        )

        for (mimeType in mimeTypes) {
            val intent = buildViewIntent(uri, mimeType, file.name)
            val resolved = packageManager.queryIntentActivities(
                intent,
                android.content.pm.PackageManager.MATCH_DEFAULT_ONLY
            )
            for (info in resolved) {
                val activity = info.activityInfo ?: continue
                if (activity.packageName == packageName) continue
                val key = "${activity.packageName}/${activity.name}"
                if (targets.containsKey(key)) continue
                val label = info.loadLabel(packageManager)
                    ?.toString()
                    ?.trim()
                    .orEmpty()
                targets[key] = OpenTarget(
                    label = if (label.isEmpty()) {
                        activity.packageName
                    } else {
                        label
                    },
                    packageName = activity.packageName,
                    className = activity.name,
                    mimeType = mimeType
                )
            }
        }

        return targets.values.sortedBy {
            it.label.lowercase(Locale.getDefault())
        }
    }

    private fun showSearchableAppChooser(
        uri: Uri,
        file: File,
        requestedMimeType: String,
        title: String
    ) {
        val allTargets = queryOpenTargets(
            uri,
            file,
            requestedMimeType
        )

        if (allTargets.isEmpty()) {
            launchSystemChooser(
                uri,
                file,
                requestedMimeType,
                title
            )
            return
        }

        val filteredTargets = allTargets.toMutableList()
        val labels = filteredTargets.map { it.label }.toMutableList()
        val adapter = ArrayAdapter(
            this,
            android.R.layout.simple_list_item_1,
            labels
        )

        val search = EditText(this).apply {
            hint = "앱 이름 검색"
            isSingleLine = true
            setPadding(24, 12, 24, 12)
        }
        val countText = TextView(this).apply {
            text = "열 수 있는 앱 ${allTargets.size}개"
            setPadding(24, 8, 24, 8)
        }
        val listView = ListView(this).apply {
            this.adapter = adapter
        }
        val container = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(16, 8, 16, 8)
            addView(
                search,
                LinearLayout.LayoutParams(
                    ViewGroup.LayoutParams.MATCH_PARENT,
                    ViewGroup.LayoutParams.WRAP_CONTENT
                )
            )
            addView(
                countText,
                LinearLayout.LayoutParams(
                    ViewGroup.LayoutParams.MATCH_PARENT,
                    ViewGroup.LayoutParams.WRAP_CONTENT
                )
            )
            addView(
                listView,
                LinearLayout.LayoutParams(
                    ViewGroup.LayoutParams.MATCH_PARENT,
                    0,
                    1f
                )
            )
        }

        val dialog = AlertDialog.Builder(this)
            .setTitle(title)
            .setView(container)
            .setNegativeButton("취소", null)
            .setNeutralButton("시스템 선택창", null)
            .create()

        fun updateFilter(query: String) {
            val normalized = query.trim().lowercase(Locale.getDefault())
            filteredTargets.clear()
            filteredTargets.addAll(
                if (normalized.isEmpty()) {
                    allTargets
                } else {
                    allTargets.filter {
                        it.label.lowercase(Locale.getDefault())
                            .contains(normalized) ||
                            it.packageName.lowercase(Locale.ROOT)
                                .contains(normalized)
                    }
                }
            )
            labels.clear()
            labels.addAll(filteredTargets.map { it.label })
            adapter.notifyDataSetChanged()
            countText.text =
                "검색된 앱 ${filteredTargets.size}개 / 전체 ${allTargets.size}개"
        }

        search.addTextChangedListener(
            object : TextWatcher {
                override fun beforeTextChanged(
                    text: CharSequence?,
                    start: Int,
                    count: Int,
                    after: Int
                ) = Unit

                override fun onTextChanged(
                    text: CharSequence?,
                    start: Int,
                    before: Int,
                    count: Int
                ) {
                    updateFilter(text?.toString().orEmpty())
                }

                override fun afterTextChanged(text: Editable?) = Unit
            }
        )

        listView.setOnItemClickListener { _, _, position, _ ->
            val target = filteredTargets.getOrNull(position)
                ?: return@setOnItemClickListener
            val intent = buildViewIntent(
                uri,
                target.mimeType,
                file.name
            ).apply {
                component = ComponentName(
                    target.packageName,
                    target.className
                )
            }
            grantUriPermission(
                target.packageName,
                uri,
                Intent.FLAG_GRANT_READ_URI_PERMISSION
            )
            startActivity(intent)
            dialog.dismiss()
        }

        dialog.setOnShowListener {
            dialog.getButton(AlertDialog.BUTTON_NEUTRAL)
                .setOnClickListener {
                    launchSystemChooser(
                        uri,
                        file,
                        requestedMimeType,
                        title
                    )
                }
        }
        dialog.show()
    }

    private fun launchSystemChooser(
        uri: Uri,
        file: File,
        requestedMimeType: String,
        title: String
    ) {
        val mimeTypes = candidateMimeTypes(
            requestedMimeType,
            file.name
        )
        val viewIntent = buildViewIntent(
            uri,
            "*/*",
            file.name
        ).apply {
            putExtra(Intent.EXTRA_MIME_TYPES, mimeTypes.toTypedArray())
        }

        try {
            startActivity(Intent.createChooser(viewIntent, title))
        } catch (error: ActivityNotFoundException) {
            val shareIntent = Intent(Intent.ACTION_SEND).apply {
                type = "*/*"
                putExtra(Intent.EXTRA_STREAM, uri)
                putExtra(Intent.EXTRA_MIME_TYPES, mimeTypes.toTypedArray())
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                clipData = ClipData.newRawUri(file.name, uri)
            }
            startActivity(Intent.createChooser(shareIntent, title))
        }
    }
}
