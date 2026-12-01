package com.convertly.convertly_mobile

import android.Manifest
import android.content.ActivityNotFoundException
import android.content.ClipData
import android.content.ContentValues
import android.content.Intent
import android.content.pm.PackageManager
import android.media.MediaScannerConnection
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.os.StatFs
import android.provider.MediaStore
import androidx.annotation.RequiresApi
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileInputStream
import java.io.FileOutputStream
import java.io.IOException

class MainActivity : FlutterActivity() {
    companion object {
        private const val CHANNEL = "com.convertly.convertly_mobile/file_saver"
        private const val REQ_WRITE_STORAGE = 4102
        private const val CONVERTLY_FOLDER = "Convertly"
    }

    private data class PendingSaveRequest(
        val tempPath: String,
        val displayName: String,
        val mimeType: String,
        val result: MethodChannel.Result,
    )

    private var pendingSave: PendingSaveRequest? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "saveFile" -> {
                        val tempPath = call.argument<String>("tempPath")
                        val displayName = call.argument<String>("displayName")
                        val mimeType = call.argument<String>("mimeType") ?: "application/octet-stream"
                        if (tempPath.isNullOrEmpty() || displayName.isNullOrEmpty()) {
                            result.error("FILE_NOT_FOUND", "Invalid file arguments", null)
                            return@setMethodCallHandler
                        }
                        handleSaveFile(tempPath, displayName, mimeType, result)
                    }
                    "openFile" -> {
                        val uriStr = call.argument<String>("uri")
                        val mimeType = call.argument<String>("mimeType") ?: "*/*"
                        if (uriStr.isNullOrEmpty()) {
                            result.error("FILE_NOT_FOUND", "Missing file URI", null)
                            return@setMethodCallHandler
                        }
                        handleOpenFile(uriStr, mimeType, result)
                    }
                    "shareFile" -> {
                        val uriStr = call.argument<String>("uri")
                        val name = call.argument<String>("name") ?: "Converted file"
                        val mimeType = call.argument<String>("mimeType") ?: "*/*"
                        if (uriStr.isNullOrEmpty()) {
                            result.error("FILE_NOT_FOUND", "Missing file URI", null)
                            return@setMethodCallHandler
                        }
                        handleShareFile(uriStr, name, mimeType, result)
                    }
                    "openAppSettings" -> {
                        val intent = Intent(
                            android.provider.Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                            Uri.fromParts("package", packageName, null),
                        ).apply {
                            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        }
                        startActivity(intent)
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun handleSaveFile(
        tempPath: String,
        displayName: String,
        mimeType: String,
        result: MethodChannel.Result,
    ) {
        val source = File(tempPath)
        if (!source.exists() || !source.isFile) {
            result.error("FILE_NOT_FOUND", "Source temp file not found", null)
            return
        }

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            saveWithMediaStore(source, displayName, mimeType, result)
        } else {
            val granted = ContextCompat.checkSelfPermission(
                this,
                Manifest.permission.WRITE_EXTERNAL_STORAGE,
            ) == PackageManager.PERMISSION_GRANTED
            if (granted) {
                saveLegacy(source, displayName, mimeType, result)
            } else {
                pendingSave = PendingSaveRequest(tempPath, displayName, mimeType, result)
                ActivityCompat.requestPermissions(
                    this,
                    arrayOf(Manifest.permission.WRITE_EXTERNAL_STORAGE),
                    REQ_WRITE_STORAGE,
                )
            }
        }
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode != REQ_WRITE_STORAGE) return
        val pending = pendingSave ?: return
        pendingSave = null

        val granted = grantResults.isNotEmpty() && grantResults[0] == PackageManager.PERMISSION_GRANTED
        if (!granted) {
            pending.result.error("PERMISSION_DENIED", "Storage permission denied", null)
            return
        }
        val source = File(pending.tempPath)
        if (!source.exists()) {
            pending.result.error("FILE_NOT_FOUND", "Source temp file not found", null)
            return
        }
        saveLegacy(source, pending.displayName, pending.mimeType, pending.result)
    }

    @RequiresApi(Build.VERSION_CODES.Q)
    private fun saveWithMediaStore(
        source: File,
        displayName: String,
        mimeType: String,
        result: MethodChannel.Result,
    ) {
        val resolver = applicationContext.contentResolver
        val relativePath = "${Environment.DIRECTORY_DOWNLOADS}/$CONVERTLY_FOLDER"
        val finalName = resolveMediaStoreCollision(displayName, relativePath)

        val values = ContentValues().apply {
            put(MediaStore.MediaColumns.DISPLAY_NAME, finalName)
            put(MediaStore.MediaColumns.MIME_TYPE, mimeType)
            put(MediaStore.MediaColumns.RELATIVE_PATH, relativePath)
            put(MediaStore.MediaColumns.IS_PENDING, 1)
        }

        var itemUri: Uri? = null
        try {
            itemUri = resolver.insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI, values)
            if (itemUri == null) {
                result.error("STORAGE_UNAVAILABLE", "Could not create MediaStore entry", null)
                return
            }

            var bytesWritten = 0L
            resolver.openOutputStream(itemUri)?.use { out ->
                FileInputStream(source).use { input ->
                    val buffer = ByteArray(65536)
                    while (true) {
                        val read = input.read(buffer)
                        if (read <= 0) break
                        out.write(buffer, 0, read)
                        bytesWritten += read
                    }
                    out.flush()
                }
            } ?: throw IOException("Could not open MediaStore output stream")

            val doneValues = ContentValues().apply {
                put(MediaStore.MediaColumns.IS_PENDING, 0)
            }
            resolver.update(itemUri, doneValues, null, null)

            result.success(
                mapOf(
                    "displayLocation" to "Downloads/$CONVERTLY_FOLDER",
                    "uri" to itemUri.toString(),
                    "name" to finalName,
                    "sizeBytes" to bytesWritten.toInt(),
                ),
            )
        } catch (e: IOException) {
            if (itemUri != null) {
                try {
                    resolver.delete(itemUri, null, null)
                } catch (_: Exception) {
                }
            }
            val msg = e.message?.lowercase() ?: ""
            if (msg.contains("enospc") || msg.contains("no space")) {
                result.error("STORAGE_FULL", "Device storage is full", null)
            } else {
                result.error("STORAGE_UNAVAILABLE", "Failed to save file", null)
            }
        } catch (_: SecurityException) {
            if (itemUri != null) {
                try {
                    resolver.delete(itemUri, null, null)
                } catch (_: Exception) {
                }
            }
            result.error("PERMISSION_DENIED", "Storage permission denied", null)
        }
    }

    @RequiresApi(Build.VERSION_CODES.Q)
    private fun resolveMediaStoreCollision(desiredName: String, relativePath: String): String {
        val existingNames = HashSet<String>()
        val projection = arrayOf(MediaStore.MediaColumns.DISPLAY_NAME)
        val selection = "${MediaStore.MediaColumns.RELATIVE_PATH} LIKE ?"
        val selectionArgs = arrayOf("$relativePath%")
        try {
            applicationContext.contentResolver.query(
                MediaStore.Downloads.EXTERNAL_CONTENT_URI,
                projection,
                selection,
                selectionArgs,
                null,
            )?.use { cursor ->
                val idx = cursor.getColumnIndex(MediaStore.MediaColumns.DISPLAY_NAME)
                while (idx >= 0 && cursor.moveToNext()) {
                    cursor.getString(idx)?.let { existingNames.add(it.lowercase()) }
                }
            }
        } catch (_: Exception) {
        }

        if (!existingNames.contains(desiredName.lowercase())) {
            return desiredName
        }

        val dotIndex = desiredName.lastIndexOf('.')
        val stem = if (dotIndex > 0) desiredName.substring(0, dotIndex) else desiredName
        val ext = if (dotIndex > 0) desiredName.substring(dotIndex) else ""

        var counter = 1
        while (true) {
            val candidate = "$stem ($counter)$ext"
            if (!existingNames.contains(candidate.lowercase())) {
                return candidate
            }
            counter++
        }
    }

    @Suppress("DEPRECATION")
    private fun saveLegacy(
        source: File,
        displayName: String,
        mimeType: String,
        result: MethodChannel.Result,
    ) {
        val downloadsRoot = Environment.getExternalStoragePublicDirectory(
            Environment.DIRECTORY_DOWNLOADS,
        )
        val targetDir = File(downloadsRoot, CONVERTLY_FOLDER)
        if (!targetDir.exists() && !targetDir.mkdirs()) {
            result.error("STORAGE_UNAVAILABLE", "Could not create Convertly folder", null)
            return
        }

        try {
            val stat = StatFs(targetDir.absolutePath)
            if (stat.availableBytes < source.length()) {
                result.error("STORAGE_FULL", "Device storage is full", null)
                return
            }
        } catch (_: Exception) {
        }

        val finalName = resolveLegacyCollision(targetDir, displayName)
        val destFile = File(targetDir, finalName)

        try {
            var bytesWritten = 0L
            FileOutputStream(destFile).use { out ->
                FileInputStream(source).use { input ->
                    val buffer = ByteArray(65536)
                    while (true) {
                        val read = input.read(buffer)
                        if (read <= 0) break
                        out.write(buffer, 0, read)
                        bytesWritten += read
                    }
                    out.flush()
                }
            }

            MediaScannerConnection.scanFile(
                this,
                arrayOf(destFile.absolutePath),
                arrayOf(mimeType),
                null,
            )

            result.success(
                mapOf(
                    "displayLocation" to "Downloads/$CONVERTLY_FOLDER",
                    "uri" to destFile.absolutePath,
                    "name" to finalName,
                    "sizeBytes" to bytesWritten.toInt(),
                ),
            )
        } catch (e: IOException) {
            if (destFile.exists()) {
                destFile.delete()
            }
            val msg = e.message?.lowercase() ?: ""
            if (msg.contains("enospc") || msg.contains("no space")) {
                result.error("STORAGE_FULL", "Device storage is full", null)
            } else {
                result.error("STORAGE_UNAVAILABLE", "Failed to save file", null)
            }
        } catch (_: SecurityException) {
            if (destFile.exists()) {
                destFile.delete()
            }
            result.error("PERMISSION_DENIED", "Storage permission denied", null)
        }
    }

    private fun resolveLegacyCollision(dir: File, desiredName: String): String {
        if (!File(dir, desiredName).exists()) {
            return desiredName
        }
        val dotIndex = desiredName.lastIndexOf('.')
        val stem = if (dotIndex > 0) desiredName.substring(0, dotIndex) else desiredName
        val ext = if (dotIndex > 0) desiredName.substring(dotIndex) else ""

        var counter = 1
        while (true) {
            val candidate = "$stem ($counter)$ext"
            if (!File(dir, candidate).exists()) {
                return candidate
            }
            counter++
        }
    }

    private fun toShareableUri(uriString: String): Uri {
        return if (uriString.startsWith("content://")) {
            Uri.parse(uriString)
        } else {
            FileProvider.getUriForFile(
                this,
                "$packageName.fileprovider",
                File(uriString),
            )
        }
    }

    private fun handleOpenFile(uriString: String, mimeType: String, result: MethodChannel.Result) {
        try {
            val uri = toShareableUri(uriString)
            val intent = Intent(Intent.ACTION_VIEW).apply {
                setDataAndType(uri, mimeType)
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            startActivity(intent)
            result.success(null)
        } catch (_: ActivityNotFoundException) {
            result.error("NO_APP_FOUND", "No app found to open this file", null)
        } catch (_: IllegalArgumentException) {
            result.error("FILE_NOT_FOUND", "File is no longer available", null)
        } catch (_: SecurityException) {
            result.error("PERMISSION_DENIED", "Cannot access saved file", null)
        }
    }

    private fun handleShareFile(
        uriString: String,
        name: String,
        mimeType: String,
        result: MethodChannel.Result,
    ) {
        try {
            val uri = toShareableUri(uriString)
            val intent = Intent(Intent.ACTION_SEND).apply {
                type = mimeType
                putExtra(Intent.EXTRA_STREAM, uri)
                putExtra(Intent.EXTRA_SUBJECT, name)
                clipData = ClipData.newRawUri(name, uri)
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            }
            startActivity(Intent.createChooser(intent, "Share $name"))
            result.success(null)
        } catch (_: IllegalArgumentException) {
            result.error("FILE_NOT_FOUND", "File is no longer available", null)
        } catch (_: SecurityException) {
            result.error("PERMISSION_DENIED", "Cannot share saved file", null)
        }
    }
}
