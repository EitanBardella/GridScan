package com.gridscan.gridscan

import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.provider.OpenableColumns
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.concurrent.Executors

/**
 * Recibe PDFs ("Abrir con" / "Compartir") e imágenes ("Compartir") de otras
 * apps. Los content:// se copian a la caché de la app y se entregan a Dart
 * como rutas por el canal `gridscan/incoming_files`:
 *
 *  - `getInitialFiles` → archivos del intent que lanzó la actividad (una vez).
 *  - `onFiles` (Kotlin → Dart) → archivos de intents posteriores (singleTop).
 */
class MainActivity : FlutterFragmentActivity() {
    private var channel: MethodChannel? = null
    private var pendingIntent: Intent? = null
    private var dartReady = false
    private val io = Executors.newSingleThreadExecutor()

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // Al restaurar la actividad (p. ej. tras rotar) el intent ya se procesó.
        if (savedInstanceState == null) pendingIntent = intent
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL).apply {
            setMethodCallHandler { call, result ->
                when (call.method) {
                    "getInitialFiles" -> {
                        dartReady = true
                        val initial = pendingIntent
                        pendingIntent = null
                        if (initial == null) {
                            result.success(emptyList<Map<String, String>>())
                        } else {
                            resolveAsync(initial) { files -> result.success(files) }
                        }
                    }
                    else -> result.notImplemented()
                }
            }
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        if (!dartReady) {
            pendingIntent = intent
            return
        }
        resolveAsync(intent) { files ->
            if (files.isNotEmpty()) channel?.invokeMethod("onFiles", files)
        }
    }

    override fun onDestroy() {
        io.shutdown()
        super.onDestroy()
    }

    /** Copia en segundo plano y responde en el hilo principal. */
    private fun resolveAsync(intent: Intent, done: (List<Map<String, String>>) -> Unit) {
        io.execute {
            val files = try {
                resolve(intent)
            } catch (e: Exception) {
                emptyList()
            }
            runOnUiThread { done(files) }
        }
    }

    private fun resolve(intent: Intent): List<Map<String, String>> {
        val uris = mutableListOf<Uri>()
        when (intent.action) {
            Intent.ACTION_VIEW -> intent.data?.let { uris.add(it) }
            Intent.ACTION_SEND -> streamExtra(intent)?.let { uris.add(it) }
            Intent.ACTION_SEND_MULTIPLE -> uris.addAll(streamListExtra(intent))
            else -> return emptyList()
        }
        val dir = File(cacheDir, "incoming").apply { mkdirs() }
        return uris.mapIndexedNotNull { i, uri -> copyToCache(uri, dir, i, intent.type) }
    }

    @Suppress("DEPRECATION")
    private fun streamExtra(intent: Intent): Uri? =
        if (Build.VERSION.SDK_INT >= 33) {
            intent.getParcelableExtra(Intent.EXTRA_STREAM, Uri::class.java)
        } else {
            intent.getParcelableExtra(Intent.EXTRA_STREAM) as? Uri
        }

    @Suppress("DEPRECATION")
    private fun streamListExtra(intent: Intent): List<Uri> =
        if (Build.VERSION.SDK_INT >= 33) {
            intent.getParcelableArrayListExtra(Intent.EXTRA_STREAM, Uri::class.java) ?: emptyList()
        } else {
            intent.getParcelableArrayListExtra<Uri>(Intent.EXTRA_STREAM) ?: emptyList()
        }

    private fun copyToCache(uri: Uri, dir: File, index: Int, intentType: String?): Map<String, String>? {
        val resolver = contentResolver
        val mime = resolver.getType(uri) ?: intentType ?: ""
        var name: String? = null
        if (uri.scheme == "content") {
            resolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)?.use { c ->
                if (c.moveToFirst()) name = c.getString(0)
            }
        }
        if (name.isNullOrBlank()) name = uri.lastPathSegment?.substringAfterLast('/')
        val ext = when {
            mime == "application/pdf" -> "pdf"
            mime == "image/png" -> "png"
            mime.startsWith("image/") -> "jpg"
            else -> name?.substringAfterLast('.', "")?.lowercase() ?: ""
        }
        val safe = (name ?: "archivo").replace(Regex("[\\\\/:*?\"<>|]"), "_")
        val display = if (safe.contains('.')) safe else "$safe.$ext"
        val target = File(dir, "${System.currentTimeMillis()}_${index}_$display")
        resolver.openInputStream(uri)?.use { input ->
            target.outputStream().use { output -> input.copyTo(output) }
        } ?: return null
        val kind = when {
            mime == "application/pdf" || display.endsWith(".pdf", true) -> "pdf"
            mime.startsWith("image/") || display.matches(Regex("(?i).*\\.(jpe?g|png|webp|heic)$")) -> "image"
            else -> "other"
        }
        return mapOf("path" to target.absolutePath, "name" to display, "kind" to kind)
    }

    companion object {
        private const val CHANNEL = "gridscan/incoming_files"
    }
}
