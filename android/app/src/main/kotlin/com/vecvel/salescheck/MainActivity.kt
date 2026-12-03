package com.vecvel.salescheck

import androidx.activity.result.IntentSenderRequest
import androidx.activity.result.contract.ActivityResultContracts
import com.google.android.play.core.appupdate.AppUpdateInfo
import com.google.android.play.core.appupdate.AppUpdateManager
import com.google.android.play.core.appupdate.AppUpdateManagerFactory
import com.google.android.play.core.appupdate.AppUpdateOptions
import com.google.android.play.core.install.InstallStateUpdatedListener
import com.google.android.play.core.install.model.AppUpdateType
import com.google.android.play.core.install.model.InstallStatus
import com.google.android.play.core.install.model.UpdateAvailability
import com.google.android.play.core.ktx.isFlexibleUpdateAllowed
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/**
 * Play in-app updates (flexible flow) on the `salescheck/update` channel.
 *
 * Dart calls `check`, which answers `downloaded`, `started`, `downloading`
 * or `none`, and `complete`, which installs a downloaded update and restarts
 * the app. When a download finishes this side calls `downloaded` on Dart.
 * Anything that goes wrong (not installed from Play, no Play services) is
 * reported as `none`.
 */
class MainActivity : FlutterFragmentActivity() {
    private var updateChannel: MethodChannel? = null
    private var updateManager: AppUpdateManager? = null
    private var listening = false

    /** Set once Dart has checked, so resumes only report downloads after that. */
    private var dartChecked = false

    // The Play dialog's result needs no handling: the install listener reports
    // progress, and a declined update is simply not offered again this launch.
    private val updateLauncher =
        registerForActivityResult(ActivityResultContracts.StartIntentSenderForResult()) {}

    private val installListener = InstallStateUpdatedListener { state ->
        when (state.installStatus()) {
            InstallStatus.DOWNLOADED -> notifyDownloaded()
            InstallStatus.INSTALLED, InstallStatus.FAILED, InstallStatus.CANCELED -> stopListening()
            else -> Unit
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        updateChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "salescheck/update").apply {
            setMethodCallHandler { call, result ->
                when (call.method) {
                    "check" -> {
                        dartChecked = true
                        checkForUpdate(result)
                    }
                    "complete" -> {
                        completeUpdate()
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
        }
    }

    override fun onResume() {
        super.onResume()
        if (!dartChecked) return
        // An update downloaded while the app was away still needs a restart.
        val manager = manager() ?: return
        try {
            manager.appUpdateInfo.addOnSuccessListener { info ->
                if (info.installStatus() == InstallStatus.DOWNLOADED) notifyDownloaded()
            }
        } catch (_: Exception) {
        }
    }

    override fun onDestroy() {
        stopListening()
        updateChannel?.setMethodCallHandler(null)
        updateChannel = null
        super.onDestroy()
    }

    private fun manager(): AppUpdateManager? {
        updateManager?.let { return it }
        return try {
            AppUpdateManagerFactory.create(applicationContext).also { updateManager = it }
        } catch (_: Throwable) {
            null
        }
    }

    private fun checkForUpdate(result: MethodChannel.Result) {
        val manager = manager() ?: return result.success("none")
        try {
            manager.appUpdateInfo
                .addOnSuccessListener { info ->
                    val answer = try {
                        handle(manager, info)
                    } catch (_: Exception) {
                        "none"
                    }
                    result.success(answer)
                }
                .addOnFailureListener { result.success("none") }
        } catch (_: Exception) {
            result.success("none")
        }
    }

    private fun handle(manager: AppUpdateManager, info: AppUpdateInfo): String {
        when (info.installStatus()) {
            InstallStatus.DOWNLOADED -> return "downloaded"
            InstallStatus.PENDING, InstallStatus.DOWNLOADING -> {
                startListening(manager)
                return "downloading"
            }
        }
        if (info.updateAvailability() != UpdateAvailability.UPDATE_AVAILABLE ||
            !info.isFlexibleUpdateAllowed
        ) {
            return "none"
        }
        startListening(manager)
        val started = manager.startUpdateFlowForResult(
            info,
            updateLauncher,
            AppUpdateOptions.defaultOptions(AppUpdateType.FLEXIBLE),
        )
        if (!started) stopListening()
        return if (started) "started" else "none"
    }

    private fun completeUpdate() {
        val manager = manager() ?: return
        try {
            manager.completeUpdate().addOnFailureListener { }
        } catch (_: Exception) {
        }
    }

    private fun notifyDownloaded() {
        updateChannel?.invokeMethod("downloaded", null)
    }

    private fun startListening(manager: AppUpdateManager) {
        if (listening) return
        manager.registerListener(installListener)
        listening = true
    }

    private fun stopListening() {
        if (!listening) return
        listening = false
        try {
            updateManager?.unregisterListener(installListener)
        } catch (_: Exception) {
        }
    }
}
