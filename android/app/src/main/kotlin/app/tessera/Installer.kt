package app.tessera

import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageInstaller
import android.net.Uri
import android.os.Build
import android.provider.Settings
import java.io.File
import java.security.MessageDigest

/** Installs a new version of the app. Android only takes one that is signed with the same key. */
object Installer {
    /** Null when Android has it, or a word that says why not. */
    fun install(context: Context, path: String, sha: String, quietly: Boolean): String? {
        val file = File(path)
        if (!file.exists() || sha.isNotEmpty() && sum(file) != sha.lowercase()) return "broken"
        if (context.packageManager.getPackageArchiveInfo(path, 0)?.packageName != context.packageName) return "broken"
        if (quietly && !silent(context)) return "asks"
        if (!context.packageManager.canRequestPackageInstalls()) {
            if (!quietly) context.startActivity(Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES, Uri.parse("package:" + context.packageName)).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
            return "permission"
        }
        val installer = context.packageManager.packageInstaller
        for (old in installer.mySessions) runCatching { installer.abandonSession(old.sessionId) }
        val params = PackageInstaller.SessionParams(PackageInstaller.SessionParams.MODE_FULL_INSTALL).apply {
            setAppPackageName(context.packageName)
            setSize(file.length())
            if (Build.VERSION.SDK_INT >= 31) setRequireUserAction(PackageInstaller.SessionParams.USER_ACTION_NOT_REQUIRED)
        }
        val id = installer.createSession(params)
        installer.openSession(id).use { s ->
            file.inputStream().use { from ->
                s.openWrite("app", 0, file.length()).use { to ->
                    from.copyTo(to, 1 shl 16)
                    s.fsync(to)
                }
            }
            val flags = PendingIntent.FLAG_UPDATE_CURRENT or (if (Build.VERSION.SDK_INT >= 31) PendingIntent.FLAG_MUTABLE else 0)
            s.commit(PendingIntent.getBroadcast(context, id, Intent(context, InstallReceiver::class.java), flags).intentSender)
        }
        return null
    }

    /** Android asks nothing from version 12 on, once this version was installed by the app itself. */
    private fun silent(context: Context) = Build.VERSION.SDK_INT >= 31 && runCatching {
        context.packageManager.getInstallSourceInfo(context.packageName).installingPackageName == context.packageName
    }.getOrDefault(false)

    private fun sum(file: File): String {
        val digest = MessageDigest.getInstance("SHA-256")
        file.inputStream().use { from ->
            val part = ByteArray(1 shl 16)
            while (true) {
                val n = from.read(part)
                if (n < 0) break
                digest.update(part, 0, n)
            }
        }
        return digest.digest().hex()
    }
}

class InstallReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        when (intent.getIntExtra(PackageInstaller.EXTRA_STATUS, PackageInstaller.STATUS_FAILURE)) {
            PackageInstaller.STATUS_PENDING_USER_ACTION -> {
                @Suppress("DEPRECATION")
                val ask = intent.getParcelableExtra<Intent>(Intent.EXTRA_INTENT)
                // Behind other apps nothing may be opened. The button is still there the next time.
                if (ask != null) runCatching { context.startActivity(ask.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)) }
            }
            PackageInstaller.STATUS_SUCCESS -> {}
            PackageInstaller.STATUS_FAILURE_ABORTED -> Bridge.ui?.installed("")
            else -> Bridge.ui?.installed(intent.getStringExtra(PackageInstaller.EXTRA_STATUS_MESSAGE) ?: "Android did not install it")
        }
    }
}
