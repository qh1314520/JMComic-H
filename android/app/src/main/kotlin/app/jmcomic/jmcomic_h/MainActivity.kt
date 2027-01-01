package app.jmcomic.jmcomic_h

import android.net.ConnectivityManager
import android.content.Intent
import android.os.Build
import android.os.Bundle
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.AtomicFile
import android.view.KeyEvent
import android.view.WindowManager
import androidx.core.view.WindowCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.security.KeyStore
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

class MainActivity : FlutterActivity() {
    private val updates = AppUpdates(this)

    @Deprecated("FlutterActivity forwards activity results to plugins")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == AppUpdates.INSTALL_PERMISSION) updates.resumeInstall()
    }

    private var downloadNetworkMonitor: DownloadNetworkMonitor? = null
    private var waitingForSplash = Build.VERSION.SDK_INT >= Build.VERSION_CODES.S
    private var splashResult: MethodChannel.Result? = null
    private var readerVolumeChannel: MethodChannel? = null
    @Volatile private var readerVolumeKeysEnabled = false

    private var heldVolumeKey: Int? = null

    private fun releaseVolumeKey() {
        if (heldVolumeKey == null) return
        heldVolumeKey = null
        readerVolumeChannel?.invokeMethod("onVolumeKeyUp", null)
    }

    override fun onWindowFocusChanged(hasFocus: Boolean) {
        super.onWindowFocusChanged(hasFocus)
        if (!hasFocus) releaseVolumeKey()
    }

    private fun finishSplash() {
        waitingForSplash = false
        splashResult?.success(null)
        splashResult = null
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        readerVolumeChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "app.jmcomic.jmcomic_h/reader_volume",
        ).also { channel ->
            channel.setMethodCallHandler { call, result ->
                when (call.method) {
                    "keepAwake" -> {
                        val flag = android.view.WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON
                        if (call.arguments == true) window.addFlags(flag) else window.clearFlags(flag)
                        result.success(null)
                    }
                    "setEnabled" -> {
                        readerVolumeKeysEnabled = call.arguments == true
                        if (!readerVolumeKeysEnabled) releaseVolumeKey()
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
        }
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "app.jmcomic.jmcomic_h/launch",
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "waitForExit" -> {
                    if (waitingForSplash && splashResult == null) {
                        splashResult = result
                        // A recreated activity may not receive a system splash.
                        window.decorView.postDelayed({ finishSplash() }, 400)
                    } else {
                        result.success(null)
                    }
                }
                "setTheme" -> {
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                        val theme = when (call.arguments) {
                            "dark" -> R.style.LaunchDark
                            "light" -> R.style.LaunchLight
                            else -> R.style.LaunchTheme
                        }
                        splashScreen.setSplashScreenTheme(theme)
                    }
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "app.jmcomic.jmcomic_h/app_info",
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "systemFontFamily" -> result.success(
                    if (Build.VERSION.SDK_INT >= 34) {
                        android.widget.TextView(this).typeface?.systemFontFamilyName
                    } else {
                        // Keep older Android releases on the system alias so
                        // OEM font substitutions remain effective.
                        "sans-serif"
                    }
                )
                "version" -> result.success(packageManager.getPackageInfo(packageName, 0).versionName)
                "openGitHub" -> updates.openBrowser(call.arguments as String, result)
                "installUpdate" -> updates.install(call.arguments as String, result)
                else -> result.notImplemented()
            }
        }
        downloadNetworkMonitor = DownloadNetworkMonitor(
            flutterEngine.dartExecutor.binaryMessenger,
            getSystemService(ConnectivityManager::class.java),
        )
        val store = AccountSessionStorage(noBackupFilesDir)
        // Discard only the retired connection store on upgrade.
        if (File(noBackupFilesDir, "jm_backup_dav").exists()) {
            runCatching { AccountSessionStorage(noBackupFilesDir, "backup_dav").clear() }
        }
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "app.jmcomic.jmcomic_h/account_session",
        ).setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "read" -> result.success(store.read())
                    "write" -> {
                        store.write(requireNotNull(call.arguments as? String))
                        result.success(null)
                    }
                    "clear" -> {
                        store.clear()
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            } catch (_: Exception) {
                result.error("session_storage", null, null)
            }
        }
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        readerVolumeKeysEnabled = false
        heldVolumeKey = null
        readerVolumeChannel = null
        finishSplash()
        downloadNetworkMonitor?.dispose()
        downloadNetworkMonitor = null
        super.cleanUpFlutterEngine(flutterEngine)
    }

    override fun dispatchKeyEvent(event: KeyEvent): Boolean {
        if (readerVolumeKeysEnabled &&
            (event.keyCode == KeyEvent.KEYCODE_VOLUME_UP ||
                event.keyCode == KeyEvent.KEYCODE_VOLUME_DOWN)
        ) {
            // Flutter paces repeats to its animation duration. Do not forward
            // hardware auto-repeat as extra page turns.
            if (event.action == KeyEvent.ACTION_UP) {
                if (heldVolumeKey == event.keyCode) releaseVolumeKey()
            } else if (event.action == KeyEvent.ACTION_DOWN && event.repeatCount == 0) {
                heldVolumeKey = event.keyCode
                readerVolumeChannel?.invokeMethod(
                    "onVolumeKey",
                    if (event.keyCode == KeyEvent.KEYCODE_VOLUME_DOWN) "down" else "up",
                )
            }
            // Consume both key-down and key-up to prevent system volume changes
            // and the volume HUD while the reader explicitly owns these keys.
            return true
        }
        return super.dispatchKeyEvent(event)
    }

    override fun onPause() {
        window.clearFlags(android.view.WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        readerVolumeKeysEnabled = false
        releaseVolumeKey()
        super.onPause()
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            splashScreen.setOnExitAnimationListener { splash ->
                splash.remove()
                finishSplash()
            }
        }
        WindowCompat.setDecorFitsSystemWindows(window, false)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            window.attributes = window.attributes.apply {
                layoutInDisplayCutoutMode =
                    WindowManager.LayoutParams.LAYOUT_IN_DISPLAY_CUTOUT_MODE_SHORT_EDGES
            }
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            window.isStatusBarContrastEnforced = false
            window.isNavigationBarContrastEnforced = false
        }
    }
}

private class AccountSessionStorage(directory: File, keyName: String = "account_session") {
    private val file = AtomicFile(File(directory, "jm_$keyName"))
    private val alias = "app.jmcomic.jmcomic_h.$keyName"

    private fun keyStore(): KeyStore = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }

    private fun key(create: Boolean): SecretKey {
        val existing = keyStore().getKey(alias, null) as? SecretKey
        if (existing != null) return existing
        check(create)
        return KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, "AndroidKeyStore").run {
            init(
                KeyGenParameterSpec.Builder(
                    alias, KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT,
                ).setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                    .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
                    .build(),
            )
            generateKey()
        }
    }

    fun read(): String? {
        val stored = try {
            file.readFully()
        } catch (error: java.io.FileNotFoundException) {
            if (file.baseFile.exists()) throw error
            return null
        }
        check(stored.size >= IV_BYTES + 16)
        val cipher = Cipher.getInstance("AES/GCM/NoPadding")
        cipher.init(Cipher.DECRYPT_MODE, key(false), GCMParameterSpec(128, stored, 0, IV_BYTES))
        return cipher.doFinal(stored, IV_BYTES, stored.size - IV_BYTES).toString(Charsets.UTF_8)
    }

    fun write(session: String) {
        val cipher = Cipher.getInstance("AES/GCM/NoPadding")
        cipher.init(Cipher.ENCRYPT_MODE, key(true))
        check(cipher.iv.size == IV_BYTES)
        val sealed = cipher.iv + cipher.doFinal(session.toByteArray(Charsets.UTF_8))
        val stream = file.startWrite()
        try {
            stream.write(sealed)
            stream.fd.sync()
            file.finishWrite(stream)
        } catch (error: Exception) {
            file.failWrite(stream)
            throw error
        }
    }

    fun clear() {
        keyStore().deleteEntry(alias)
        file.delete()
        check(!file.baseFile.exists())
    }

    private companion object {
        const val IV_BYTES = 12
    }
}
