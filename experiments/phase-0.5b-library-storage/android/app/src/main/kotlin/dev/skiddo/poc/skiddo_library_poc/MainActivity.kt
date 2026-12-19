package dev.skiddo.poc.skiddo_library_poc

import android.Manifest
import android.content.ContentResolver
import android.content.ContentUris
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Debug
import android.os.SystemClock
import android.provider.MediaStore
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.security.MessageDigest
import java.util.concurrent.Executors

/**
 * Disposable Phase 0.5b Kotlin bridge for Android MediaStore discovery,
 * permission handling, URI accessibility checks, and streaming SHA-256 hashing.
 * Runs all I/O off the main thread.
 */
class MainActivity : FlutterActivity() {
    private val ioExecutor = Executors.newSingleThreadExecutor()
    private var pendingPermissionResult: MethodChannel.Result? = null
    private val permissionRequestCode = 5051

    private fun requiredAudioPermission(): String {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            Manifest.permission.READ_MEDIA_AUDIO
        } else {
            Manifest.permission.READ_EXTERNAL_STORAGE
        }
    }

    private fun currentPermissionStatus(): Map<String, Any> {
        val perm = requiredAudioPermission()
        val granted = ContextCompat.checkSelfPermission(this, perm) ==
            PackageManager.PERMISSION_GRANTED
        val showRationale = ActivityCompat.shouldShowRequestPermissionRationale(this, perm)
        return mapOf(
            "sdkInt" to Build.VERSION.SDK_INT,
            "requiredPermission" to perm,
            "granted" to granted,
            "shouldShowRationale" to showRationale,
            "status" to if (granted) "granted" else "denied",
        )
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == permissionRequestCode) {
            val cb = pendingPermissionResult
            pendingPermissionResult = null
            if (cb != null) {
                val perm = requiredAudioPermission()
                val granted = grantResults.isNotEmpty() &&
                    grantResults[0] == PackageManager.PERMISSION_GRANTED
                val showRationale =
                    ActivityCompat.shouldShowRequestPermissionRationale(this, perm)
                val status = when {
                    granted -> "granted"
                    !showRationale -> "permanently_denied_or_first_time"
                    else -> "denied"
                }
                cb.success(
                    mapOf(
                        "sdkInt" to Build.VERSION.SDK_INT,
                        "requiredPermission" to perm,
                        "granted" to granted,
                        "shouldShowRationale" to showRationale,
                        "status" to status,
                    ),
                )
            }
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "dev.skiddo.poc/mediastore",
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "getPermissionStatus" -> result.success(currentPermissionStatus())

                "requestPermission" -> {
                    val perm = requiredAudioPermission()
                    if (ContextCompat.checkSelfPermission(this, perm) ==
                        PackageManager.PERMISSION_GRANTED
                    ) {
                        result.success(currentPermissionStatus())
                    } else if (pendingPermissionResult != null) {
                        result.error("IN_PROGRESS", "Permission request already in flight", null)
                    } else {
                        pendingPermissionResult = result
                        ActivityCompat.requestPermissions(this, arrayOf(perm), permissionRequestCode)
                    }
                }

                "queryAudioPage" -> {
                    val perm = requiredAudioPermission()
                    if (ContextCompat.checkSelfPermission(this, perm) !=
                        PackageManager.PERMISSION_GRANTED
                    ) {
                        // Android 13+ Scoped Storage silently returns 0 rows instead of throwing
                        // SecurityException when audio permission is missing/revoked.
                        result.error("PERMISSION_DENIED", "Missing $perm", null)
                        return@setMethodCallHandler
                    }
                    val offset = call.argument<Int>("offset") ?: 0
                    val limit = (call.argument<Int>("limit") ?: 100).coerceIn(1, 1000)
                    val sinceSec = call.argument<Number>("sinceDateModifiedSec")?.toLong() ?: 0L
                    val minDurationMs = call.argument<Number>("minDurationMs")?.toLong() ?: 0L
                    val filterFolder = call.argument<String>("relativePathPrefix")
                    ioExecutor.execute {
                        try {
                            val res = queryAudioPage(
                                offset = offset,
                                limit = limit,
                                sinceSec = sinceSec,
                                minDurationMs = minDurationMs,
                                relativePathPrefix = filterFolder,
                            )
                            runOnUiThread { result.success(res) }
                        } catch (se: SecurityException) {
                            runOnUiThread {
                                result.error("PERMISSION_DENIED", se.message, null)
                            }
                        } catch (t: Throwable) {
                            runOnUiThread {
                                result.error("QUERY_ERROR", t.message ?: t.javaClass.simpleName, null)
                            }
                        }
                    }
                }

                "checkUriAccessible" -> {
                    val uriStr = call.argument<String>("uri")
                    if (uriStr.isNullOrBlank()) {
                        result.error("INVALID_URI", "URI is empty", null)
                        return@setMethodCallHandler
                    }
                    ioExecutor.execute {
                        val response = checkUriAccessible(uriStr)
                        runOnUiThread { result.success(response) }
                    }
                }

                "computeSha256" -> {
                    val uriStr = call.argument<String>("uri")
                    if (uriStr.isNullOrBlank()) {
                        result.error("INVALID_URI", "URI is empty", null)
                        return@setMethodCallHandler
                    }
                    ioExecutor.execute {
                        val response = computeSha256(uriStr)
                        runOnUiThread { result.success(response) }
                    }
                }

                "getRuntimeSnapshot" -> {
                    val memInfo = Debug.MemoryInfo()
                    Debug.getMemoryInfo(memInfo)
                    result.success(
                        mapOf(
                            "manufacturer" to Build.MANUFACTURER,
                            "model" to Build.MODEL,
                            "sdkInt" to Build.VERSION.SDK_INT,
                            "release" to Build.VERSION.RELEASE,
                            "totalPssKb" to memInfo.totalPss,
                            "nativePssKb" to memInfo.nativePss,
                            "dalvikPssKb" to memInfo.dalvikPss,
                        ),
                    )
                }

                else -> result.notImplemented()
            }
        }
    }

    private fun queryAudioPage(
        offset: Int,
        limit: Int,
        sinceSec: Long,
        minDurationMs: Long,
        relativePathPrefix: String?,
    ): Map<String, Any?> {
        val startNs = SystemClock.elapsedRealtimeNanos()
        val hasRelPath = Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q

        val projectionList = mutableListOf(
            MediaStore.Audio.Media._ID,
            MediaStore.Audio.Media.TITLE,
            MediaStore.Audio.Media.ARTIST,
            MediaStore.Audio.Media.ALBUM,
            MediaStore.Audio.Media.ALBUM_ID,
            MediaStore.Audio.Media.DURATION,
            MediaStore.Audio.Media.MIME_TYPE,
            MediaStore.Audio.Media.SIZE,
            MediaStore.Audio.Media.DATE_MODIFIED,
            MediaStore.Audio.Media.TRACK,
            MediaStore.Audio.Media.YEAR,
            MediaStore.Audio.Media.IS_MUSIC,
            MediaStore.Audio.Media.DISPLAY_NAME,
        )
        if (hasRelPath) {
            projectionList.add(MediaStore.Audio.Media.RELATIVE_PATH)
        }
        val projection = projectionList.toTypedArray()

        val clauses = mutableListOf<String>()
        val args = mutableListOf<String>()
        if (sinceSec > 0) {
            clauses.add("${MediaStore.Audio.Media.DATE_MODIFIED} >= ?")
            args.add(sinceSec.toString())
        }
        if (minDurationMs > 0) {
            clauses.add("${MediaStore.Audio.Media.DURATION} >= ?")
            args.add(minDurationMs.toString())
        }
        if (hasRelPath && !relativePathPrefix.isNullOrBlank()) {
            clauses.add("${MediaStore.Audio.Media.RELATIVE_PATH} LIKE ?")
            args.add("$relativePathPrefix%")
        }
        val selection = if (clauses.isEmpty()) null else clauses.joinToString(" AND ")
        val selectionArgs = if (args.isEmpty()) null else args.toTypedArray()

        val queryMode: String
        val cursor = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            queryMode = "bundle_args_r"
            val queryArgs = Bundle().apply {
                if (selection != null) {
                    putString(ContentResolver.QUERY_ARG_SQL_SELECTION, selection)
                    putStringArray(ContentResolver.QUERY_ARG_SQL_SELECTION_ARGS, selectionArgs)
                }
                putStringArray(
                    ContentResolver.QUERY_ARG_SORT_COLUMNS,
                    arrayOf(MediaStore.Audio.Media._ID),
                )
                putInt(
                    ContentResolver.QUERY_ARG_SORT_DIRECTION,
                    ContentResolver.QUERY_SORT_DIRECTION_ASCENDING,
                )
                putInt(ContentResolver.QUERY_ARG_LIMIT, limit)
                putInt(ContentResolver.QUERY_ARG_OFFSET, offset)
            }
            contentResolver.query(
                MediaStore.Audio.Media.EXTERNAL_CONTENT_URI,
                projection,
                queryArgs,
                null,
            )
        } else {
            queryMode = "legacy_cursor_slice"
            val sortOrder = "${MediaStore.Audio.Media._ID} ASC"
            contentResolver.query(
                MediaStore.Audio.Media.EXTERNAL_CONTENT_URI,
                projection,
                selection,
                selectionArgs,
                sortOrder,
            )
        }

        val items = mutableListOf<Map<String, Any?>>()
        var hasMore = false

        cursor?.use { c ->
            val idIdx = c.getColumnIndexOrThrow(MediaStore.Audio.Media._ID)
            val titleIdx = c.getColumnIndex(MediaStore.Audio.Media.TITLE)
            val artistIdx = c.getColumnIndex(MediaStore.Audio.Media.ARTIST)
            val albumIdx = c.getColumnIndex(MediaStore.Audio.Media.ALBUM)
            val albumIdIdx = c.getColumnIndex(MediaStore.Audio.Media.ALBUM_ID)
            val durIdx = c.getColumnIndex(MediaStore.Audio.Media.DURATION)
            val mimeIdx = c.getColumnIndex(MediaStore.Audio.Media.MIME_TYPE)
            val sizeIdx = c.getColumnIndex(MediaStore.Audio.Media.SIZE)
            val modIdx = c.getColumnIndex(MediaStore.Audio.Media.DATE_MODIFIED)
            val trackIdx = c.getColumnIndex(MediaStore.Audio.Media.TRACK)
            val yearIdx = c.getColumnIndex(MediaStore.Audio.Media.YEAR)
            val isMusicIdx = c.getColumnIndex(MediaStore.Audio.Media.IS_MUSIC)
            val displayIdx = c.getColumnIndex(MediaStore.Audio.Media.DISPLAY_NAME)
            val relIdx = if (hasRelPath) c.getColumnIndex(MediaStore.Audio.Media.RELATIVE_PATH) else -1

            if (Build.VERSION.SDK_INT < Build.VERSION_CODES.R) {
                if (offset > 0 && !c.moveToPosition(offset - 1)) {
                    return@use
                }
            }

            while (c.moveToNext()) {
                if (Build.VERSION.SDK_INT < Build.VERSION_CODES.R && items.size >= limit) {
                    hasMore = true
                    break
                }
                val mediaId = c.getLong(idIdx)
                val contentUri = ContentUris.withAppendedId(
                    MediaStore.Audio.Media.EXTERNAL_CONTENT_URI,
                    mediaId,
                ).toString()

                items.add(
                    mapOf(
                        "mediaStoreId" to mediaId,
                        "uri" to contentUri,
                        "title" to if (titleIdx >= 0 && !c.isNull(titleIdx)) c.getString(titleIdx) else null,
                        "artist" to if (artistIdx >= 0 && !c.isNull(artistIdx)) c.getString(artistIdx) else null,
                        "album" to if (albumIdx >= 0 && !c.isNull(albumIdx)) c.getString(albumIdx) else null,
                        "albumId" to if (albumIdIdx >= 0 && !c.isNull(albumIdIdx)) c.getLong(albumIdIdx) else null,
                        "durationMs" to if (durIdx >= 0 && !c.isNull(durIdx)) c.getLong(durIdx) else 0L,
                        "mimeType" to if (mimeIdx >= 0 && !c.isNull(mimeIdx)) c.getString(mimeIdx) else null,
                        "sizeBytes" to if (sizeIdx >= 0 && !c.isNull(sizeIdx)) c.getLong(sizeIdx) else 0L,
                        "dateModifiedSec" to if (modIdx >= 0 && !c.isNull(modIdx)) c.getLong(modIdx) else 0L,
                        "trackNumber" to if (trackIdx >= 0 && !c.isNull(trackIdx)) c.getInt(trackIdx) else null,
                        "year" to if (yearIdx >= 0 && !c.isNull(yearIdx)) c.getInt(yearIdx) else null,
                        "isMusic" to if (isMusicIdx >= 0 && !c.isNull(isMusicIdx)) c.getInt(isMusicIdx) != 0 else false,
                        "displayName" to if (displayIdx >= 0 && !c.isNull(displayIdx)) c.getString(displayIdx) else null,
                        "relativePath" to if (relIdx >= 0 && !c.isNull(relIdx)) c.getString(relIdx) else null,
                    ),
                )
            }
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                hasMore = items.size == limit
            }
        }

        val elapsedMs = (SystemClock.elapsedRealtimeNanos() - startNs) / 1_000_000.0
        return mapOf(
            "items" to items,
            "hasMore" to hasMore,
            "elapsedMs" to elapsedMs,
            "queryMode" to queryMode,
            "offset" to offset,
            "limit" to limit,
        )
    }

    private fun checkUriAccessible(uriStr: String): Map<String, Any?> {
        return try {
            val uri = Uri.parse(uriStr)
            contentResolver.openFileDescriptor(uri, "r")?.use { pfd ->
                mapOf(
                    "accessible" to true,
                    "sizeBytes" to pfd.statSize,
                    "error" to null,
                )
            } ?: mapOf(
                "accessible" to false,
                "sizeBytes" to -1L,
                "error" to "openFileDescriptor returned null",
            )
        } catch (t: Throwable) {
            mapOf(
                "accessible" to false,
                "sizeBytes" to -1L,
                "error" to "${t.javaClass.simpleName}: ${t.message}",
            )
        }
    }

    private fun computeSha256(uriStr: String): Map<String, Any?> {
        val startNs = SystemClock.elapsedRealtimeNanos()
        return try {
            val uri = Uri.parse(uriStr)
            val digest = MessageDigest.getInstance("SHA-256")
            val buffer = ByteArray(64 * 1024)
            var totalBytes = 0L

            val input = contentResolver.openInputStream(uri)
                ?: return mapOf(
                    "sha256" to null,
                    "bytesRead" to 0L,
                    "elapsedMs" to (SystemClock.elapsedRealtimeNanos() - startNs) / 1_000_000.0,
                    "error" to "openInputStream returned null",
                )

            input.use { stream ->
                while (true) {
                    val read = stream.read(buffer)
                    if (read <= 0) break
                    digest.update(buffer, 0, read)
                    totalBytes += read
                }
            }

            val hex = digest.digest().joinToString("") { "%02x".format(it) }
            val elapsedMs = (SystemClock.elapsedRealtimeNanos() - startNs) / 1_000_000.0
            mapOf(
                "sha256" to hex,
                "bytesRead" to totalBytes,
                "elapsedMs" to elapsedMs,
                "error" to null,
            )
        } catch (t: Throwable) {
            mapOf(
                "sha256" to null,
                "bytesRead" to 0L,
                "elapsedMs" to (SystemClock.elapsedRealtimeNanos() - startNs) / 1_000_000.0,
                "error" to "${t.javaClass.simpleName}: ${t.message}",
            )
        }
    }

    override fun onDestroy() {
        ioExecutor.shutdownNow()
        super.onDestroy()
    }
}
