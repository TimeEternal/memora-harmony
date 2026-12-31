package com.timeeternal.memora.services.platform

import android.annotation.SuppressLint
import android.content.ClipData
import android.content.ClipboardManager
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.location.Location
import android.location.LocationManager
import android.net.Uri
import android.os.Bundle
import android.provider.CalendarContract
import android.speech.RecognitionListener
import android.speech.RecognizerIntent
import android.speech.SpeechRecognizer
import android.util.Base64
import androidx.core.content.FileProvider
import com.google.mlkit.vision.common.InputImage
import com.google.mlkit.vision.text.TextRecognition
import com.google.mlkit.vision.text.chinese.ChineseTextRecognizerOptions
import com.timeeternal.memora.services.network.HttpClient
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.suspendCancellableCoroutine
import kotlinx.coroutines.withContext
import java.io.ByteArrayOutputStream
import java.io.File
import java.time.OffsetDateTime
import kotlin.coroutines.resume

data class PickedPhotoResult(
    val sandboxFile: File,
    val localUri: String,
    val byteSize: Long,
    val ocrText: String,
    val exifLocation: PhotoExifLocation? = null,
    val exifTime: ParsedExifTime? = null
)

object NativeKitsService {
    private val chineseRecognizer by lazy {
        TextRecognition.getClient(ChineseTextRecognizerOptions.Builder().build())
    }

    private var activeSpeechRecognizer: SpeechRecognizer? = null

    fun createCameraOutputFile(context: Context): Pair<File, Uri> {
        val dir = File(context.cacheDir, "camera").apply { mkdirs() }
        val file = File(dir, "capture_${System.currentTimeMillis()}.jpg")
        val uri = FileProvider.getUriForFile(context, "${context.packageName}.fileprovider", file)
        return file to uri
    }

    suspend fun copyUriToSandboxAndAnalyze(context: Context, sourceUri: Uri): PickedPhotoResult? =
        withContext(Dispatchers.IO) {
            val dir = File(context.filesDir, "memories").apply { mkdirs() }
            val dest = File(dir, "mem_${System.currentTimeMillis()}.jpg")
            val copied = runCatching {
                context.contentResolver.openInputStream(sourceUri)?.use { input ->
                    dest.outputStream().use { out -> input.copyTo(out) }
                }
                dest.exists() && dest.length() > 0
            }.getOrDefault(false)
            if (!copied) return@withContext null

            val exifMeta = GeoNavigationHelper.extractExifMetadata(context, dest)
            val ocrText = runChineseOcr(context, Uri.fromFile(dest))
            PickedPhotoResult(
                sandboxFile = dest,
                localUri = Uri.fromFile(dest).toString(),
                byteSize = dest.length(),
                ocrText = ocrText,
                exifLocation = exifMeta.exifLocation,
                exifTime = exifMeta.exifTime
            )
        }

    suspend fun runChineseOcr(context: Context, imageUri: Uri): String =
        suspendCancellableCoroutine { cont ->
            runCatching {
                val input = InputImage.fromFilePath(context, imageUri)
                chineseRecognizer.process(input)
                    .addOnSuccessListener { result ->
                        if (cont.isActive) cont.resume(result.text.trim())
                    }
                    .addOnFailureListener {
                        if (cont.isActive) cont.resume("")
                    }
            }.onFailure {
                if (cont.isActive) cont.resume("")
            }
        }

    suspend fun encodeLocalImageToBase64(localUriStr: String, maxDim: Int = 1024, quality: Int = 78): String? =
        withContext(Dispatchers.IO) {
            if (localUriStr.isBlank()) return@withContext null
            runCatching {
                val uri = Uri.parse(localUriStr)
                val path = uri.path ?: return@runCatching null
                val file = File(path)
                if (!file.exists()) return@runCatching null
                val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
                BitmapFactory.decodeFile(file.absolutePath, bounds)
                var sample = 1
                while (bounds.outWidth / sample > maxDim || bounds.outHeight / sample > maxDim) sample *= 2
                val opts = BitmapFactory.Options().apply { inSampleSize = sample }
                val bmp = BitmapFactory.decodeFile(file.absolutePath, opts) ?: return@runCatching null
                val out = ByteArrayOutputStream()
                bmp.compress(Bitmap.CompressFormat.JPEG, quality, out)
                bmp.recycle()
                Base64.encodeToString(out.toByteArray(), Base64.NO_WRAP)
            }.getOrNull()
        }

    suspend fun downloadCoverToSandbox(context: Context, url: String, memoryId: String): String {
        val dir = File(context.filesDir, "memories").apply { mkdirs() }
        val dest = File(dir, "cover_${memoryId}.jpg")
        return if (HttpClient.downloadToFile(url, dest)) Uri.fromFile(dest).toString() else ""
    }

    @SuppressLint("MissingPermission")
    suspend fun getCurrentGpsSnapshot(context: Context): GpsSnapshot? = withContext(Dispatchers.IO) {
        val lm = context.getSystemService(Context.LOCATION_SERVICE) as? LocationManager ?: return@withContext null
        val providers = listOf(LocationManager.GPS_PROVIDER, LocationManager.NETWORK_PROVIDER, LocationManager.PASSIVE_PROVIDER)
        var best: Location? = null
        for (p in providers) {
            val loc = runCatching { lm.getLastKnownLocation(p) }.getOrNull() ?: continue
            if (best == null || loc.time > best.time) best = loc
        }
        val chosen = best ?: return@withContext null
        val resolved = GeoNavigationHelper.reverseGeocode(context, chosen.latitude, chosen.longitude)
        GpsSnapshot(chosen.latitude, chosen.longitude, resolved)
    }

    fun startVoiceRecognition(
        context: Context,
        onPartial: (String) -> Unit,
        onFinal: (String) -> Unit,
        onError: (String) -> Unit
    ): Boolean {
        stopVoiceRecognition()
        if (!SpeechRecognizer.isRecognitionAvailable(context)) {
            onError("当前设备未安装语音识别服务，请直接输入文字")
            return false
        }
        return runCatching {
            val recognizer = SpeechRecognizer.createSpeechRecognizer(context)
            activeSpeechRecognizer = recognizer
            recognizer.setRecognitionListener(object : RecognitionListener {
                override fun onReadyForSpeech(params: Bundle?) = Unit
                override fun onBeginningOfSpeech() = Unit
                override fun onRmsChanged(rmsdB: Float) = Unit
                override fun onBufferReceived(buffer: ByteArray?) = Unit
                override fun onEndOfSpeech() = Unit
                override fun onError(error: Int) {
                    onError(if (error == SpeechRecognizer.ERROR_NO_MATCH) "未听清，请再说一次或直接输入文字" else "语音识别暂不可用")
                }
                override fun onResults(results: Bundle?) {
                    val text = results?.getStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION)?.firstOrNull().orEmpty().trim()
                    if (text.isNotEmpty()) onFinal(text) else onError("未识别到语音内容")
                }
                override fun onPartialResults(partialResults: Bundle?) {
                    val text = partialResults?.getStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION)?.firstOrNull().orEmpty().trim()
                    if (text.isNotEmpty()) onPartial(text)
                }
                override fun onEvent(eventType: Int, params: Bundle?) = Unit
            })
            val intent = Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH).apply {
                putExtra(RecognizerIntent.EXTRA_LANGUAGE_MODEL, RecognizerIntent.LANGUAGE_MODEL_FREE_FORM)
                putExtra(RecognizerIntent.EXTRA_LANGUAGE, "zh-CN")
                putExtra(RecognizerIntent.EXTRA_PARTIAL_RESULTS, true)
            }
            recognizer.startListening(intent)
            true
        }.getOrElse {
            onError("语音识别启动失败，请直接输入文字")
            false
        }
    }

    fun stopVoiceRecognition() {
        runCatching {
            activeSpeechRecognizer?.stopListening()
            activeSpeechRecognizer?.destroy()
        }
        activeSpeechRecognizer = null
    }

    fun copyToClipboard(context: Context, text: String, label: String = "Memora") {
        val cm = context.getSystemService(Context.CLIPBOARD_SERVICE) as? ClipboardManager ?: return
        cm.setPrimaryClip(ClipData.newPlainText(label, text))
    }

    fun dialPhone(context: Context, phone: String): Boolean = runCatching {
        val cleaned = phone.replace(Regex("[^0-9+]"), "")
        val intent = Intent(Intent.ACTION_DIAL, Uri.parse("tel:$cleaned")).apply {
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        }
        context.startActivity(intent)
        true
    }.getOrDefault(false)

    fun insertCalendarEvent(context: Context, title: String, description: String, location: String?, eventIso: String?): Boolean =
        runCatching {
            val beginMs = eventIso?.let {
                runCatching { OffsetDateTime.parse(it).toInstant().toEpochMilli() }.getOrNull()
            } ?: (System.currentTimeMillis() + 3600_000L)
            val intent = Intent(Intent.ACTION_INSERT).apply {
                data = CalendarContract.Events.CONTENT_URI
                putExtra(CalendarContract.Events.TITLE, title)
                putExtra(CalendarContract.Events.DESCRIPTION, description)
                if (!location.isNullOrBlank()) putExtra(CalendarContract.Events.EVENT_LOCATION, location)
                putExtra(CalendarContract.EXTRA_EVENT_BEGIN_TIME, beginMs)
                putExtra(CalendarContract.EXTRA_EVENT_END_TIME, beginMs + 3600_000L)
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            context.startActivity(intent)
            true
        }.getOrDefault(false)
}
