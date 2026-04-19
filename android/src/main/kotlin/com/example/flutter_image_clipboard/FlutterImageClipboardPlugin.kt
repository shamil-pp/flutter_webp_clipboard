package com.example.flutter_image_clipboard

import android.content.ClipData
import android.content.ClipboardManager
import android.content.Context
import androidx.annotation.NonNull
import androidx.core.content.FileProvider
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.MethodChannel.MethodCallHandler
import io.flutter.plugin.common.MethodChannel.Result
import java.io.File
import java.io.IOException
import android.net.Uri

class FlutterImageClipboardPlugin : FlutterPlugin, MethodCallHandler {
    private lateinit var channel: MethodChannel
    private lateinit var applicationContext: Context

    override fun onAttachedToEngine(@NonNull flutterPluginBinding: FlutterPlugin.FlutterPluginBinding) {
        channel = MethodChannel(flutterPluginBinding.binaryMessenger, "clipboard_image")
        channel.setMethodCallHandler(this)
        applicationContext = flutterPluginBinding.applicationContext
    }

    override fun onMethodCall(@NonNull call: MethodCall, @NonNull result: Result) {
        if (call.method == "copyImageToClipboard") {
            val args = call.arguments as? Map<String, Any>
            val path = args?.get("path") as? String
            if (!path.isNullOrBlank()) {
                try {
                    val imageFile = File(path)
                    if (imageFile.exists()) {
                        val uri = copyFileToCache(imageFile)  // raw copy, no Bitmap
                        copyUriToClipboard(uri)
                        result.success(null)
                    } else {
                        result.error("UNAVAILABLE", "Image file does not exist", null)
                    }
                } catch (e: IOException) {
                    result.error("UNAVAILABLE", "Failed to copy image: ${e.message}", null)
                }
            } else {
                result.error("INVALID_ARGUMENT", "Path argument is missing or empty", null)
            }
        } else {
            result.notImplemented()
        }
    }

    // Copies raw bytes — no decode, no re-encode, animation survives
    private fun copyFileToCache(sourceFile: File): Uri {
        val cachePath = File(applicationContext.cacheDir, "images")
        cachePath.mkdirs()
        val destFile = File(cachePath, "image.webp")
        sourceFile.inputStream().use { input ->
            destFile.outputStream().use { output ->
                input.copyTo(output)
            }
        }
        return FileProvider.getUriForFile(
            applicationContext,
            "${applicationContext.packageName}.fileprovider",
            destFile
        )
    }

    private fun copyUriToClipboard(uri: Uri) {
        val clipboard =
            applicationContext.getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager
        val clip = ClipData(
            "Sticker",
            arrayOf("image/webp.wasticker"),
            ClipData.Item(uri)
        )
        clipboard.setPrimaryClip(clip)
    }

    override fun onDetachedFromEngine(@NonNull binding: FlutterPlugin.FlutterPluginBinding) {
        channel.setMethodCallHandler(null)
    }
}
