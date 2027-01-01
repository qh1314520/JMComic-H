package app.jmcomic.jmcomic_h

import android.app.Activity
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.core.content.FileProvider
import io.flutter.plugin.common.MethodChannel.Result
import java.io.File
import kotlin.concurrent.thread

internal class AppUpdates(private val activity: Activity) {
    companion object {
        const val INSTALL_PERMISSION = 7164
    }

    private val manager get() = activity.packageManager
    private val apk get() = File(activity.cacheDir, "updates/update.apk")
    private var waiting: Result? = null

    fun openBrowser(url: String, result: Result) {
        try {
            val uri = Uri.parse(url)
            require(uri.scheme == "https" && uri.host == "github.com")
            // Resolve an unassociated URL first so the GitHub app cannot intercept APKs.
            val browser = Intent(Intent.ACTION_VIEW, Uri.parse("https://example.invalid/"))
                .addCategory(Intent.CATEGORY_BROWSABLE)
            val target = browser.resolveActivity(manager)
            if (target != null && target.packageName != "android") {
                browser.setPackage(target.packageName)
            }
            browser.data = uri
            activity.startActivity(browser)
            result.success(null)
        } catch (_: Exception) {
            result.error("browser", "无法打开浏览器", null)
        }
    }

    @Suppress("DEPRECATION")
    private fun validPackage(version: String): Boolean {
        val flags = PackageManager.GET_SIGNATURES
        val current = manager.getPackageInfo(activity.packageName, flags)
        val next = manager.getPackageArchiveInfo(apk.path, flags) ?: return false
        val signers = current.signatures
        return next.packageName == activity.packageName && next.versionName == version &&
            next.versionCode > current.versionCode && !signers.isNullOrEmpty() &&
            signers.contentEquals(next.signatures)
    }

    fun install(version: String, result: Result) {
        thread(name = "verify-update") {
            val valid = runCatching { validPackage(version) }.getOrDefault(false)
            activity.runOnUiThread {
                if (activity.isFinishing || activity.isDestroyed) return@runOnUiThread
                if (!valid) {
                    apk.delete()
                    result.error("invalid", "安装包的版本、包名或签名不匹配", null)
                    return@runOnUiThread
                }
                try {
                    if (canInstall()) {
                        launchInstaller(result)
                    } else {
                        waiting = result
                        activity.startActivityForResult(
                            Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                                Uri.parse("package:${activity.packageName}")),
                            INSTALL_PERMISSION,
                        )
                    }
                } catch (_: Exception) {
                    waiting = null
                    result.error("permission", "请在系统设置中允许本应用安装未知应用", null)
                }
            }
        }
    }

    private fun canInstall() =
        Build.VERSION.SDK_INT < Build.VERSION_CODES.O || manager.canRequestPackageInstalls()

    fun resumeInstall() {
        val result = waiting ?: return
        waiting = null
        if (canInstall()) launchInstaller(result)
        else result.error("permission", "未获得安装权限，可重试或使用浏览器下载", null)
    }

    private fun launchInstaller(result: Result) {
        try {
            val uri = FileProvider.getUriForFile(activity, "${activity.packageName}.updates", apk)
            activity.startActivity(Intent(Intent.ACTION_VIEW).apply {
                setDataAndType(uri, "application/vnd.android.package-archive")
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            })
            result.success(null)
        } catch (_: Exception) {
            result.error("installer", "无法打开系统安装器，请使用浏览器下载", null)
        }
    }
}
