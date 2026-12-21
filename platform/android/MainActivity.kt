package tech.bnsh.bnsh_tv

import android.content.Intent
import android.content.pm.PackageInfo
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.Settings
import android.view.WindowManager
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.net.URL
import java.security.MessageDigest
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicBoolean
import javax.net.ssl.HttpsURLConnection

class MainActivity : FlutterActivity() {
    private val worker = Executors.newSingleThreadExecutor()
    private val cancelled = AtomicBoolean(false)
    @Volatile private var running = false
    @Volatile private var progress = 0.0
    private var ready: Verified? = null
    private val updateDir get() = File(cacheDir, "opentv-updates")
    private data class Verified(val file: File, val tag: String, val digest: String, val size: Long)
    private val tagPattern = Regex("v(0|[1-9][0-9]{0,5})\\.(0|[1-9][0-9]{0,5})\\.(0|[1-9][0-9]{0,5})")
    private val digestPattern = Regex("[0-9a-f]{64}")

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "tech.bnsh.bnsh_tv/playback")
            .setMethodCallHandler { call, result ->
                if (call.method != "keepScreenOn") {
                    result.notImplemented()
                } else {
                    val enabled = call.argument<Boolean>("enabled")
                    if (enabled == null) {
                        result.error("ARGUMENT", "Expected enabled boolean.", null)
                    } else {
                        if (enabled) window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                        else window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                        result.success(null)
                    }
                }
            }
        // Delete incomplete and stale downloads on a fresh activity.
        if (!running) updateDir.deleteRecursively()
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "tech.bnsh.bnsh_tv/updates")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "installedVersion" -> result.success(installed().versionName)
                    "progress" -> result.success(progress)
                    "cancel" -> { cancelled.set(true); result.success(null) }
                    "discard" -> {
                        if (running) result.error("BUSY", "Download in progress.", null)
                        else { ready = null; updateDir.deleteRecursively(); result.success(null) }
                    }
                    "download" -> {
                        val tag = call.argument<String>("tag")
                        val digest = call.argument<String>("digest")
                        val size = call.argument<Number>("size")?.toLong()
                        if (tag == null || !tagPattern.matches(tag) || digest == null ||
                            !digestPattern.matches(digest) || size == null || size !in 1L..MAX_BYTES) {
                            result.error("METADATA", "Invalid update metadata.", null)
                        } else if (running || ready != null) {
                            result.error("BUSY", "An update is already in progress.", null)
                        } else {
                            running = true
                            cancelled.set(false)
                            progress = 0.0
                            worker.execute {
                                try {
                                    val verified = download(tag, digest, size)
                                    runOnUiThread {
                                        running = false
                                        if (cancelled.get()) {
                                            verified.file.delete()
                                            result.error("CANCELLED", "Download cancelled.", null)
                                        } else {
                                            ready = verified
                                            result.success(null)
                                        }
                                    }
                                } catch (e: Exception) {
                                    updateDir.deleteRecursively()
                                    runOnUiThread {
                                        running = false
                                        result.error("DOWNLOAD", if (cancelled.get()) "Download cancelled." else
                                            (e as? UpdateFailure)?.message ?: "Update download or verification failed.", null)
                                    }
                                }
                            }
                        }
                    }
                    "install" -> {
                        val verified = ready
                        if (verified == null || running) {
                            result.error("NOT_READY", "Download a verified update first.", null)
                        } else if (Build.VERSION.SDK_INT >= 26 && !packageManager.canRequestPackageInstalls()) {
                            try {
                                startActivity(Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES, Uri.parse("package:$packageName")))
                                result.success(false)
                            } catch (_: Exception) {
                                result.error("INSTALL", "Installation permission settings are unavailable.", null)
                            }
                        } else {
                            running = true
                            worker.execute {
                                try {
                                    verify(verified)
                                    runOnUiThread {
                                        running = false
                                        try {
                                            val uri = FileProvider.getUriForFile(this, "$packageName.updates", verified.file)
                                            val intent = Intent(Intent.ACTION_VIEW).apply {
                                                setDataAndType(uri, "application/vnd.android.package-archive")
                                                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                                            }
                                            startActivity(intent)
                                            result.success(true)
                                        } catch (_: Exception) {
                                            result.error("INSTALL", "Android package installer is unavailable.", null)
                                        }
                                    }
                                } catch (e: Exception) {
                                    runOnUiThread {
                                        running = false
                                        ready = null
                                        verified.file.delete()
                                        result.error("VERIFY", (e as? UpdateFailure)?.message ?: "Update verification failed.", null)
                                    }
                                }
                            }
                        }
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private class UpdateFailure(message: String) : Exception(message)

    private fun download(tag: String, digest: String, size: Long): Verified {
        if (!updateDir.mkdirs() && !updateDir.isDirectory) throw UpdateFailure("Cannot create private update storage.")
        val file = File(updateDir, "update.apk")
        val start = URL("https://github.com/binesheb/OpenTV/releases/download/$tag/OpenTV-Android-$tag.apk")
        val connection = connect(start)
        try {
            val length = connection.getHeaderField("Content-Length")?.toLongOrNull()
            if (length != null && length != size) throw UpdateFailure("Update size does not match release metadata.")
            var written = 0L
            val deadline = System.nanoTime() + 15L * 60 * 1000000000L
            connection.inputStream.use { input ->
                file.outputStream().use { output ->
                    val buffer = ByteArray(64 * 1024)
                    while (true) {
                        if (cancelled.get() || Thread.currentThread().isInterrupted) throw UpdateFailure("Download cancelled.")
                        if (System.nanoTime() > deadline) throw UpdateFailure("Update download timed out.")
                        val read = input.read(buffer)
                        if (read < 0) break
                        written += read
                        if (written > size) throw UpdateFailure("Update exceeds expected size.")
                        output.write(buffer, 0, read)
                        progress = written.toDouble() / size
                    }
                }
            }
        } finally { connection.disconnect() }
        val verified = Verified(file, tag, digest, size)
        verify(verified)
        return verified
    }

    private fun connect(start: URL): HttpsURLConnection {
        var url = start
        repeat(5) {
            if (cancelled.get()) throw UpdateFailure("Download cancelled.")
            if (url.protocol != "https" || url.userInfo != null || (url.port != -1 && url.port != 443) ||
                url.host.lowercase() !in ALLOWED_HOSTS) throw UpdateFailure("Untrusted update download destination.")
            val connection = url.openConnection() as HttpsURLConnection
            connection.instanceFollowRedirects = false
            connection.connectTimeout = 15000
            connection.readTimeout = 15000
            connection.setRequestProperty("Accept-Encoding", "identity")
            try {
                when (val code = connection.responseCode) {
                    200 -> return connection
                    301, 302, 303, 307, 308 -> {
                        val location = connection.getHeaderField("Location") ?: throw UpdateFailure("Invalid redirect.")
                        url = URL(url, location)
                    }
                    else -> throw UpdateFailure("Update server returned HTTP $code.")
                }
            } catch (e: Exception) {
                connection.disconnect()
                throw e
            }
            connection.disconnect()
        }
        throw UpdateFailure("Too many update redirects.")
    }

    @Suppress("DEPRECATION")
    private fun flags(): Int = if (Build.VERSION.SDK_INT >= 28) PackageManager.GET_SIGNING_CERTIFICATES else PackageManager.GET_SIGNATURES
    @Suppress("DEPRECATION")
    private fun installed(): PackageInfo = packageManager.getPackageInfo(packageName, flags())
    @Suppress("DEPRECATION")
    private fun buildNumber(info: PackageInfo): Long = if (Build.VERSION.SDK_INT >= 28) info.longVersionCode else info.versionCode.toLong()
    @Suppress("DEPRECATION")
    private fun signers(info: PackageInfo): Set<String> {
        val signatures = if (Build.VERSION.SDK_INT >= 28) info.signingInfo?.apkContentsSigners else info.signatures
        return signatures?.map { sha256(it.toByteArray()) }?.toSet() ?: emptySet()
    }
    private fun sha256(bytes: ByteArray): String = hex(MessageDigest.getInstance("SHA-256").digest(bytes))
    private fun hex(bytes: ByteArray): String = bytes.joinToString("") { "%02x".format(it.toInt() and 255) }

    @Suppress("DEPRECATION")
    private fun verify(update: Verified) {
        if (update.file.length() != update.size) throw UpdateFailure("APK size mismatch.")
        val digest = MessageDigest.getInstance("SHA-256")
        update.file.inputStream().use { input ->
            val buffer = ByteArray(64 * 1024)
            while (true) {
                val n = input.read(buffer)
                if (n < 0) break
                digest.update(buffer, 0, n)
            }
        }
        if (hex(digest.digest()) != update.digest) throw UpdateFailure("APK checksum mismatch.")
        val candidate = packageManager.getPackageArchiveInfo(update.file.absolutePath, flags())
            ?: throw UpdateFailure("Invalid Android package.")
        val current = installed()
        if (candidate.packageName != packageName) throw UpdateFailure("APK belongs to another application.")
        if (candidate.versionName != update.tag.removePrefix("v") || buildNumber(candidate) <= buildNumber(current)) {
            throw UpdateFailure("APK is not a newer matching version.")
        }
        val currentSigners = signers(current)
        if (currentSigners.isEmpty() || signers(candidate) != currentSigners)
            throw UpdateFailure("APK signature differs from installed OpenTV. Installation blocked.")
    }

    override fun onDestroy() {
        window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        cancelled.set(true)
        worker.shutdownNow()
        super.onDestroy()
    }

    companion object {
        private const val MAX_BYTES = 300L * 1024 * 1024
        private val ALLOWED_HOSTS = setOf("github.com", "release-assets.githubusercontent.com", "objects.githubusercontent.com")
    }
}
