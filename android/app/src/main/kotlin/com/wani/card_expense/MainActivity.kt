package com.wani.card_expense

import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import kotlin.concurrent.thread
import androidx.core.content.FileProvider
import com.google.android.gms.common.moduleinstall.ModuleInstall
import com.google.android.gms.common.moduleinstall.ModuleInstallRequest
import com.google.mlkit.vision.documentscanner.GmsDocumentScannerOptions
import com.google.mlkit.vision.documentscanner.GmsDocumentScanning
import com.google.mlkit.vision.documentscanner.GmsDocumentScanningResult
import java.io.File

class MainActivity : FlutterActivity() {
    private var channel: MethodChannel? = null

    // 메시지 앱에서 공유받은 문자. Flutter 가 takeShared 로 가져간다.
    private val shared = ArrayList<String>()

    // 갤러리에서 공유받은 사진(content uri). Flutter 가 takeSharedPhotos 로 가져간다 (2.2.12)
    private val sharedPhotos = ArrayList<String>()

    // 미분류 알림을 눌러 열 화면. Flutter 가 takeOpenTarget 으로 가져간다.
    private var openTarget: String? = null

    // 문자 권한 요청 시각 (창 없이 바로 거부됐는지 보려고)
    private var smsAskedAt = 0L

    // 영수증 스캔 결과를 기다리는 Flutter 쪽 응답 (2.2.0)
    private var scanResult: MethodChannel.Result? = null

    // 사진 고르기 결과를 기다리는 Flutter 쪽 응답 (2.2.12 사진 줄여 보내기)
    private var pickResult: MethodChannel.Result? = null
    private var cameraFile: File? = null // 2.3.5: 고르기 창에서 카메라로 찍었을 때 저장할 곳 (cache/photos)

    // 알림 권한 요청 결과를 기다리는 Flutter 쪽 응답
    private var notificationResult: MethodChannel.Result? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        collectSharedPhotos(intent)
        collectShared(intent)
        collectOpenTarget(intent)
    }

    override fun onResume() {
        super.onResume()
        // 앱 업데이트 뒤 알림 감지 서비스 연결이 끊긴 채 남는 경우가 있다(2.1.7).
        // 알림 접근이 허용돼 있으면 앱을 열 때마다 다시 연결을 요청한다. 이미 연결돼 있으면 아무 일도 없다
        if (listenerEnabled()) CardNotificationListener.rebind(this)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        if (collectSharedPhotos(intent)) channel?.invokeMethod("onSharedPhotos", null)
        if (collectShared(intent)) channel?.invokeMethod("onShared", null)
        if (collectOpenTarget(intent)) channel?.invokeMethod("openTarget", null)
    }

    private fun collectOpenTarget(intent: Intent?): Boolean {
        // 최근 앱 목록에서 다시 열 때는 예전 인텐트가 그대로 오므로 무시한다
        if (intent == null || intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY != 0) return false
        val target = intent.getStringExtra(UnclassifiedReminder.EXTRA_OPEN) ?: return false
        intent.removeExtra(UnclassifiedReminder.EXTRA_OPEN)
        openTarget = target
        return true
    }

    /** 사진 공유(image 타입)면 사진 목록으로 받고 인텐트를 비운다. 글자 공유는 [collectShared] 가 그대로 처리 */
    private fun collectSharedPhotos(intent: Intent?): Boolean {
        if (intent == null || intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY != 0) return false
        if (intent.type?.startsWith("image/") != true) return false
        @Suppress("DEPRECATION")
        val uris: List<Uri> = when (intent.action) {
            Intent.ACTION_SEND -> listOfNotNull(intent.getParcelableExtra<Uri>(Intent.EXTRA_STREAM))
            Intent.ACTION_SEND_MULTIPLE -> intent.getParcelableArrayListExtra<Uri>(Intent.EXTRA_STREAM).orEmpty()
            else -> return false
        }
        intent.action = null
        sharedPhotos.addAll(uris.map { it.toString() })
        return uris.isNotEmpty()
    }

    private fun collectShared(intent: Intent?): Boolean {
        val texts = when (intent?.action) {
            Intent.ACTION_SEND -> listOfNotNull(intent.getCharSequenceExtra(Intent.EXTRA_TEXT)?.toString())
            Intent.ACTION_SEND_MULTIPLE ->
                intent.getCharSequenceArrayListExtra(Intent.EXTRA_TEXT)?.map { it.toString() }
                    ?: listOfNotNull(intent.getCharSequenceExtra(Intent.EXTRA_TEXT)?.toString())
            else -> emptyList()
        }
        // 같은 인텐트를 두 번 처리하지 않도록 비워 둔다. (화면 회전 등으로 다시 만들어질 때)
        intent?.action = null
        shared.addAll(texts.filter { it.isNotBlank() })
        return texts.isNotEmpty()
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val ch = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "card_expense/native")
        channel = ch
        CardSms.onNew = { ch.invokeMethod("onNewSms", null) }

        ch.setMethodCallHandler { call, result ->
            when (call.method) {
                "setSettings" -> {
                    CardSms.setSettings(this, call.argument<String>("digits"), call.argument<String>("sender"))
                    result.success(null)
                }
                "setUsage" -> {
                    CardSms.setUsage(this, call.argument<Boolean>("listener") ?: true, call.argument<Boolean>("sms") ?: true)
                    result.success(null)
                }
                "drainInbox" -> result.success(CardSms.drain(this))
                "takeShared" -> {
                    result.success(ArrayList(shared))
                    shared.clear()
                }
                "permissionStatus" -> {
                    val status = mutableMapOf<String, Boolean>(
                        "listener" to listenerEnabled(),
                    )
                    val granted = SmsInbox.smsPermissions.all {
                        checkSelfPermission(it) == PackageManager.PERMISSION_GRANTED
                    }
                    status["sms"] = granted
                    // 2.1.9: 마지막 요청이 권한 창도 안 뜨고 바로 거부로 끝났을 때만 영구 거부로 본다.
                    // (예전엔 '요청한 적 있음 + 설명 표시 안 함'으로 봤는데, 권한 창을 뒤로가기로 닫아도 그렇게 돼서
                    //  다시 누르면 창 대신 앱 정보로 가 버렸다)
                    status["smsBlocked"] = !granted && CardSms.smsSkipped(this)
                    result.success(status)
                }
                "requestSmsPermission" -> {
                    CardSms.markSmsRequested(this)
                    smsAskedAt = android.os.SystemClock.elapsedRealtime()
                    requestPermissions(SmsInbox.smsPermissions, 1)
                    result.success(null)
                }
                "readSmsInbox" -> {
                    // 기간 [from, to) 밀리초. 지난 문자 불러오기 화면에서 고른 날짜
                    val from = call.argument<Number>("from")?.toLong() ?: 0L
                    val to = call.argument<Number>("to")?.toLong() ?: System.currentTimeMillis()
                    thread {
                        try {
                            val map = SmsInbox.readInbox(this, from, to)
                            runOnUiThread {
                                result.success(map)
                            }
                        } catch (e: SecurityException) {
                            runOnUiThread { result.error("NO_PERMISSION", e.message, null) }
                        } catch (e: Exception) {
                            runOnUiThread { result.error("FAILED", e.message, null) }
                        }
                    }
                }
                "openNotificationAccessSettings" -> {
                    startActivity(Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS))
                    result.success(null)
                }
                "openAppSettings" -> {
                    openAppSettings()
                    result.success(null)
                }
                "cacheDir" -> result.success(cacheDir.absolutePath)
                // 앱 전용 저장 폴더 (등록한 서명 이미지, 2.2.0)
                "filesDir" -> result.success(filesDir.absolutePath)
                // 실험실 > 영수증 서명 보내기 (2.2.0): 문서 스캐너(촬영 또는 갤러리 → 자동 자르기) → JPEG 경로, 취소면 null
                "scanReceipt" -> scanReceipt(result)
                // 만든 PDF 를 메일 앱으로 (받는 사람·제목·첨부를 채워 연다). 메일 앱이 없으면 공유창
                "sendReceiptMail" -> {
                    val ok = sendReceiptMail(
                        call.argument<String>("path") ?: "",
                        call.argument<String>("to") ?: "",
                        call.argument<String>("subject") ?: "",
                    )
                    result.success(ok)
                }
                // 부가기능 > 사진 줄여 보내기 (2.2.12): 고르기 → 줄이기 → 메일 앱
                "pickPhotos" -> pickPhotos(result)
                "takeSharedPhotos" -> {
                    result.success(ArrayList(sharedPhotos))
                    sharedPhotos.clear()
                }
                "shrinkPhotos" -> {
                    val uris = call.argument<List<String>>("uris").orEmpty().map { Uri.parse(it) }
                    thread {
                        val out = try {
                            PhotoShrink.cleanOld(this)
                            PhotoShrink.shrinkAll(this, uris)
                        } catch (e: Throwable) {
                            runOnUiThread { result.error("SHRINK_FAILED", e.message, null) }
                            return@thread
                        }
                        runOnUiThread { result.success(out) }
                    }
                }
                "copyOriginalPhoto" -> {
                    val uri = Uri.parse(call.argument<String>("uri") ?: "")
                    val base = call.argument<String>("base") ?: System.currentTimeMillis().toString()
                    thread {
                        try {
                            val path = PhotoShrink.copyOriginal(this, uri, base)
                            runOnUiThread { result.success(path) }
                        } catch (e: Throwable) {
                            runOnUiThread { result.error("COPY_FAILED", e.message, null) }
                        }
                    }
                }
                "zipPhotos" -> {
                    val paths = call.argument<List<String>>("paths") ?: emptyList()
                    val name = call.argument<String>("name") ?: "photos.zip"
                    thread {
                        try {
                            val path = PhotoShrink.zip(this, paths, name)
                            runOnUiThread { result.success(path) }
                        } catch (e: Throwable) {
                            runOnUiThread { result.error("ZIP_FAILED", e.message, null) }
                        }
                    }
                }
                "sendFilesMail" -> {
                    val ok = sendMail(
                        call.argument<List<String>>("paths").orEmpty(),
                        call.argument<String>("to") ?: "",
                        call.argument<String>("subject") ?: "",
                        call.argument<String>("body"),
                        call.argument<String>("mime") ?: "image/*",
                    )
                    result.success(ok)
                }
                "syncReminder" -> {
                    val times = call.argument<List<Number>>("times").orEmpty().map { it.toLong() }
                    val dates = call.argument<List<Number>>("dates")?.map { it.toLong() } ?: times
                    UnclassifiedReminder.sync(this, times, dates, call.argument<Boolean>("enabled") ?: true)
                    result.success(null)
                }
                "takeOpenTarget" -> {
                    result.success(openTarget)
                    openTarget = null
                }
                "notificationsEnabled" -> result.success(UnclassifiedReminder.canNotify(this))
                "requestNotificationPermission" -> {
                    // 안드로이드 13 미만은 권한 창이 없다. 이미 허용됐으면 바로 답한다
                    if (Build.VERSION.SDK_INT < 33 ||
                        checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) == PackageManager.PERMISSION_GRANTED
                    ) {
                        result.success(UnclassifiedReminder.canNotify(this))
                    } else {
                        notificationResult?.success(false)
                        notificationResult = result
                        requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), REQUEST_NOTIFICATIONS)
                    }
                }
                // 스토어판 '버전 정보' (REQ-64): Play 인앱 업데이트. 누를 때만
                "playUpdateCheck" -> PlayUpdate.check(this) { result.success(it) }
                "playUpdateStart" -> PlayUpdate.start(this) { result.success(it) }
                "openPlayStore" -> {
                    PlayUpdate.openStore(this)
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        CardSms.onNew = null
        channel = null
        super.cleanUpFlutterEngine(flutterEngine)
    }

    /**
     * 사진 찍기 · 고르기: 갤러리 앱(ACTION_GET_CONTENT + 여러 장) 고르기 창에 카메라도 같이 (2.3.5).
     * 카메라는 ACTION_IMAGE_CAPTURE 로 cache/photos/camera_*.jpg 에 바로 저장 (CAMERA 권한을 선언하지 않아 권한 필요 없음).
     * 찍은 사진은 갤러리에 남지 않고 앱 캐시에만 있다가 하루 뒤 정리된다.
     */
    private fun pickPhotos(result: MethodChannel.Result) {
        pickResult?.success(emptyList<String>())
        pickResult = OnceResult(result)
        val pick = Intent(Intent.ACTION_GET_CONTENT).apply {
            type = "image/*"
            addCategory(Intent.CATEGORY_OPENABLE)
            putExtra(Intent.EXTRA_ALLOW_MULTIPLE, true)
        }
        val chooser = Intent.createChooser(pick, "사진 찍기 · 고르기")
        try {
            val dir = File(cacheDir, "photos").apply { mkdirs() }
            val f = File(dir, "camera_${System.currentTimeMillis()}.jpg")
            val uri = FileProvider.getUriForFile(this, "${packageName}.receipts", f)
            val camera = Intent(android.provider.MediaStore.ACTION_IMAGE_CAPTURE).apply {
                putExtra(android.provider.MediaStore.EXTRA_OUTPUT, uri)
                clipData = android.content.ClipData.newRawUri("", uri)
                addFlags(Intent.FLAG_GRANT_WRITE_URI_PERMISSION or Intent.FLAG_GRANT_READ_URI_PERMISSION)
            }
            if (camera.resolveActivity(packageManager) != null) {
                chooser.putExtra(Intent.EXTRA_INITIAL_INTENTS, arrayOf(camera))
                cameraFile = f
            } else {
                cameraFile = null
            }
        } catch (_: Throwable) {
            cameraFile = null // 카메라를 못 붙이면 고르기만
        }
        try {
            @Suppress("DEPRECATION")
            startActivityForResult(chooser, REQUEST_PICK)
        } catch (e: Throwable) {
            pickResult?.error("PICK_FAILED", e.message, null)
            pickResult = null
        }
    }

    private fun scanReceipt(result: MethodChannel.Result) {
        // 2.2.3: 한 요청에 답은 한 번만 (폰에서 'Reply already submitted' 가 나서)
        scanResult?.let { it.success(null) }
        scanResult = OnceResult(result)
        try {
            val options = GmsDocumentScannerOptions.Builder()
                .setGalleryImportAllowed(true)
                .setPageLimit(1)
                .setResultFormats(GmsDocumentScannerOptions.RESULT_FORMAT_JPEG)
                .setScannerMode(GmsDocumentScannerOptions.SCANNER_MODE_BASE)
                .build()
            val scanner = GmsDocumentScanning.getClient(options)
            // 문서 스캐너는 Play 서비스 선택 모듈이라 처음엔 내려받아야 한다 (2.2.2)
            val modules = ModuleInstall.getClient(this)
            modules.areModulesAvailable(scanner)
                .addOnSuccessListener { r ->
                    guard {
                        if (r.areModulesAvailable()) {
                            startScan(scanner)
                        } else {
                            modules.installModules(ModuleInstallRequest.newBuilder().addApi(scanner).build())
                                .addOnSuccessListener { res ->
                                    guard {
                                        if (res.areModulesAlreadyInstalled()) startScan(scanner)
                                        else scanFail("MODULE_DOWNLOADING", "downloading")
                                    }
                                }
                                .addOnFailureListener { e -> scanFail("MODULE_FAILED", where(e)) }
                        }
                    }
                }
                .addOnFailureListener { guard { startScan(scanner) } }
        } catch (e: Throwable) {
            scanFail("SCAN_FAILED", where(e))
        }
    }

    /// 리스너 안에서 난 오류도 화면에 이유로 보이게
    private inline fun guard(block: () -> Unit) {
        try {
            block()
        } catch (e: Throwable) {
            scanFail("SCAN_FAILED", where(e))
        }
    }

    /// 오류 종류 + 우리 코드에서 난 자리 (원인 찾기용, 2.2.3)
    private fun where(e: Throwable): String {
        val at = e.stackTrace.firstOrNull { it.className.startsWith("com.wani") } ?: e.stackTrace.firstOrNull()
        val place = at?.let { "${it.fileName}:${it.lineNumber}" } ?: "?"
        return "${e.javaClass.simpleName}: ${e.message} @$place"
    }

    private fun startScan(scanner: com.google.mlkit.vision.documentscanner.GmsDocumentScanner) {
        scanner.getStartScanIntent(this)
            .addOnSuccessListener { sender ->
                try {
                    startIntentSenderForResult(sender, REQUEST_SCAN, null, 0, 0, 0)
                } catch (e: Throwable) {
                    scanFail("SCAN_FAILED", where(e))
                }
            }
            .addOnFailureListener { e -> scanFail("SCAN_FAILED", where(e)) }
    }

    private fun scanFail(code: String, msg: String) {
        scanResult?.error(code, msg, null)
        scanResult = null
    }

    @Deprecated("FlutterActivity 는 Activity 라 Activity Result API 대신 이걸 쓴다")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == REQUEST_PICK) {
            val r = pickResult ?: return
            pickResult = null
            val uris = ArrayList<String>()
            val cam = cameraFile
            cameraFile = null
            if (resultCode == RESULT_OK && cam != null && cam.length() > 0) {
                // 카메라로 찍음 (결과 data 는 비어 있거나 우리가 넘긴 주소)
                uris.add(FileProvider.getUriForFile(this, "${packageName}.receipts", cam).toString())
            } else if (resultCode == RESULT_OK && data != null) {
                val clip = data.clipData
                if (clip != null) {
                    for (i in 0 until clip.itemCount) clip.getItemAt(i).uri?.let { uris.add(it.toString()) }
                } else {
                    data.data?.let { uris.add(it.toString()) }
                }
            }
            if (cam != null && cam.length() == 0L) cam.delete()
            r.success(uris)
            return
        }
        if (requestCode != REQUEST_SCAN) return
        val r = scanResult ?: return
        scanResult = null
        val uri = if (resultCode == RESULT_OK) GmsDocumentScanningResult.fromActivityResultIntent(data)?.pages?.firstOrNull()?.imageUri else null
        if (uri == null) {
            r.success(null)
            return
        }
        thread {
            try {
                val dir = File(cacheDir, "receipts").apply { mkdirs() }
                val out = File(dir, "scan_${System.currentTimeMillis()}.jpg")
                contentResolver.openInputStream(uri)?.use { input -> out.outputStream().use { input.copyTo(it) } }
                runOnUiThread { r.success(out.absolutePath) }
            } catch (e: Exception) {
                runOnUiThread { r.error("SCAN_FAILED", e.message, null) }
            }
        }
    }

    private fun sendReceiptMail(path: String, to: String, subject: String): Boolean =
        sendMail(listOf(path), to, subject, null, "application/pdf")

    /** 파일 여러 개를 메일 앱으로 (영수증 PDF 1개 / 사진 여러 장). 우리 캐시 폴더(receipts/·photos/)의 파일만 */
    private fun sendMail(paths: List<String>, to: String, subject: String, body: String?, mime: String): Boolean {
        val files = paths.map { File(it) }.filter { it.exists() }
        if (files.isEmpty()) return false
        val uris = ArrayList(files.map { FileProvider.getUriForFile(this, "$packageName.receipts", it) })
        val send = Intent(if (uris.size == 1) Intent.ACTION_SEND else Intent.ACTION_SEND_MULTIPLE).apply {
            type = mime
            if (to.isNotBlank()) putExtra(Intent.EXTRA_EMAIL, arrayOf(to))
            putExtra(Intent.EXTRA_SUBJECT, subject)
            if (body != null) putExtra(Intent.EXTRA_TEXT, body)
            if (uris.size == 1) putExtra(Intent.EXTRA_STREAM, uris[0]) else putParcelableArrayListExtra(Intent.EXTRA_STREAM, uris)
            val clip = android.content.ClipData.newRawUri(files[0].name, uris[0])
            for (k in 1 until uris.size) clip.addItem(android.content.ClipData.Item(uris[k]))
            clipData = clip
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        }
        val mailApps = try {
            @Suppress("DEPRECATION")
            packageManager.queryIntentActivities(Intent(Intent.ACTION_SENDTO, Uri.parse("mailto:")), 0)
                .map { it.activityInfo.packageName }.distinct()
        } catch (_: Exception) {
            emptyList()
        }
        val targets = mailApps.map { Intent(send).setPackage(it) }.filter {
            try {
                @Suppress("DEPRECATION")
                packageManager.queryIntentActivities(it, 0).isNotEmpty()
            } catch (_: Exception) {
                false
            }
        }
        return try {
            when (targets.size) {
                0 -> startActivity(Intent.createChooser(send, "보낼 앱 선택"))
                1 -> startActivity(targets[0])
                else -> startActivity(Intent.createChooser(targets[0], "메일 앱 선택").apply {
                    putExtra(Intent.EXTRA_INITIAL_INTENTS, targets.drop(1).toTypedArray())
                })
            }
            true
        } catch (_: Exception) {
            try {
                startActivity(Intent.createChooser(send, "보낼 앱 선택"))
                true
            } catch (_: Exception) {
                false
            }
        }
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == REQUEST_NOTIFICATIONS) {
            notificationResult?.success(UnclassifiedReminder.canNotify(this))
            notificationResult = null
            return
        }
        if (requestCode == 1) {
            val granted = grantResults.isNotEmpty() && grantResults.all { it == PackageManager.PERMISSION_GRANTED }
            // 창이 떴다면 사람이 누르는 데 시간이 걸린다. 아주 빨리 거부로 돌아왔으면 창 없이 끝난 것(다시 묻지 않음)
            val quick = android.os.SystemClock.elapsedRealtime() - smsAskedAt < 350
            CardSms.setSmsSkipped(this, !granted && quick)
        }
        channel?.invokeMethod("permissionsChanged", null)
    }

    private fun listenerEnabled(): Boolean {
        val flat = Settings.Secure.getString(contentResolver, "enabled_notification_listeners") ?: return false
        return flat.split(":").any { it.startsWith("$packageName/") }
    }

    private companion object {
        const val REQUEST_NOTIFICATIONS = 2
        const val REQUEST_SCAN = 3
        const val REQUEST_PICK = 4
    }

    private fun openAppSettings() {
        startActivity(
            Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.parse("package:$packageName"))
        )
    }
}

/// 답을 한 번만 보내는 Result (두 번째부터는 버림)
class OnceResult(private val r: MethodChannel.Result) : MethodChannel.Result {
    private var done = false
    override fun success(result: Any?) {
        if (done) return
        done = true
        r.success(result)
    }
    override fun error(errorCode: String, errorMessage: String?, errorDetails: Any?) {
        if (done) return
        done = true
        r.error(errorCode, errorMessage, errorDetails)
    }
    override fun notImplemented() {
        if (done) return
        done = true
        r.notImplemented()
    }
}
