package com.example.telora

import android.Manifest
import android.app.Activity
import android.app.role.RoleManager
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private lateinit var channel: MethodChannel
    private var pendingResult: MethodChannel.Result? = null
    private var pendingRequestCode: Int? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "bcall/native")
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "isScreeningRoleHeld" -> result.success(isScreeningRoleHeld())
                "requestScreeningRole" -> requestScreeningRole(result)
                "isOverlayAllowed" -> result.success(
                    Build.VERSION.SDK_INT < Build.VERSION_CODES.M || Settings.canDrawOverlays(this)
                )
                "requestOverlayPermission" -> requestOverlayPermission(result)
                "hasPhonePermissions" -> result.success(hasPhonePermissions())
                "requestPhonePermissions" -> requestPhonePermissions(result)
                "openAppSettings" -> {
                    startActivity(Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS).apply {
                        data = Uri.parse("package:$packageName")
                    })
                    result.success(true)
                }
                "openInternetConnectivityPanel" -> {
                    val intent = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                        Intent(Settings.Panel.ACTION_INTERNET_CONNECTIVITY)
                    } else {
                        Intent(Settings.ACTION_WIRELESS_SETTINGS)
                    }
                    startActivity(intent)
                    result.success(true)
                }
                "consumePendingUnknownCall" -> {
                    result.success(intent?.getStringExtra(EXTRA_UNKNOWN_CALL_PHONE))
                    intent?.removeExtra(EXTRA_UNKNOWN_CALL_PHONE)
                }
                "startUssdWorker" -> {
                    val baseUrl = call.argument<String>("baseUrl")?.trim()
                    val authToken = call.argument<String>("authToken")?.trim()
                    val deviceId = call.argument<String>("deviceId")?.trim()
                    if (baseUrl.isNullOrEmpty() || authToken.isNullOrEmpty() || deviceId.isNullOrEmpty()) {
                        result.error("invalid_args", "baseUrl, authToken, and deviceId are required.", null)
                        return@setMethodCallHandler
                    }
                    BCallUssdWorkerService.start(
                        context = applicationContext,
                        baseUrl = baseUrl,
                        authToken = authToken,
                        deviceId = deviceId,
                    )
                    result.success(true)
                }
                else -> result.notImplemented()
            }
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        val phone = intent.getStringExtra(EXTRA_UNKNOWN_CALL_PHONE) ?: return
        if (::channel.isInitialized) {
            channel.invokeMethod("unknownCallTapped", phone)
        }
    }

    private fun requiredPhonePermissions(): Array<String> = arrayOf(
        Manifest.permission.CALL_PHONE,
        Manifest.permission.READ_PHONE_STATE,
    )

    private fun hasPhonePermissions(): Boolean =
        requiredPhonePermissions().all { permission ->
            ContextCompat.checkSelfPermission(this, permission) == PackageManager.PERMISSION_GRANTED
        }

    private fun requestPhonePermissions(result: MethodChannel.Result) {
        if (hasPhonePermissions()) {
            result.success(true)
            return
        }
        if (pendingResult != null) {
            result.error("request_in_progress", "Another permission request is in progress.", null)
            return
        }
        pendingResult = result
        pendingRequestCode = PHONE_PERMISSIONS_REQUEST_CODE
        try {
            ActivityCompat.requestPermissions(
                this,
                requiredPhonePermissions(),
                PHONE_PERMISSIONS_REQUEST_CODE,
            )
        } catch (error: Exception) {
            pendingResult = null
            pendingRequestCode = null
            result.error("request_failed", error.localizedMessage, null)
        }
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (pendingRequestCode != requestCode) return
        val result = pendingResult ?: return
        pendingRequestCode = null
        pendingResult = null
        result.success(
            if (requestCode == PHONE_PERMISSIONS_REQUEST_CODE) {
                hasPhonePermissions()
            } else {
                grantResults.isNotEmpty() && grantResults.all { it == PackageManager.PERMISSION_GRANTED }
            }
        )
    }

    private fun isScreeningRoleHeld(): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) return false
        val manager = getSystemService(RoleManager::class.java) ?: return false
        return manager.isRoleHeld(RoleManager.ROLE_CALL_SCREENING)
    }

    private fun requestScreeningRole(result: MethodChannel.Result) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) {
            result.error("unsupported", "Call screening requires Android 10 or later.", null)
            return
        }
        val manager = getSystemService(RoleManager::class.java)
        if (manager == null || !manager.isRoleAvailable(RoleManager.ROLE_CALL_SCREENING)) {
            result.error("unavailable", "This device does not support caller identification.", null)
            return
        }
        if (manager.isRoleHeld(RoleManager.ROLE_CALL_SCREENING)) {
            result.success(true)
            return
        }
        launchPermissionRequest(
            manager.createRequestRoleIntent(RoleManager.ROLE_CALL_SCREENING),
            ROLE_REQUEST_CODE,
            result
        )
    }

    private fun requestOverlayPermission(result: MethodChannel.Result) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.M || Settings.canDrawOverlays(this)) {
            result.success(true)
            return
        }
        val intent = Intent(
            Settings.ACTION_MANAGE_OVERLAY_PERMISSION,
            Uri.parse("package:$packageName")
        )
        launchPermissionRequest(intent, OVERLAY_REQUEST_CODE, result)
    }

    private fun launchPermissionRequest(
        intent: Intent,
        requestCode: Int,
        result: MethodChannel.Result
    ) {
        if (pendingResult != null) {
            result.error("request_in_progress", "Another permission request is in progress.", null)
            return
        }
        pendingResult = result
        pendingRequestCode = requestCode
        try {
            startActivityForResult(intent, requestCode)
        } catch (error: Exception) {
            pendingResult = null
            pendingRequestCode = null
            result.error("request_failed", error.localizedMessage, null)
        }
    }

    @Deprecated("Deprecated in Android")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (pendingRequestCode != requestCode) return
        val result = pendingResult ?: return
        pendingRequestCode = null
        pendingResult = null
        result.success(
            when (requestCode) {
                ROLE_REQUEST_CODE -> isScreeningRoleHeld()
                OVERLAY_REQUEST_CODE ->
                    Build.VERSION.SDK_INT < Build.VERSION_CODES.M || Settings.canDrawOverlays(this)
                else -> resultCode == Activity.RESULT_OK
            }
        )
    }

    companion object {
        const val ACTION_OPEN_UNKNOWN_CALL = "com.example.bcall.OPEN_UNKNOWN_CALL"
        const val EXTRA_UNKNOWN_CALL_PHONE = "com.example.bcall.UNKNOWN_CALL_PHONE"
        private const val ROLE_REQUEST_CODE = 6410
        private const val OVERLAY_REQUEST_CODE = 6411
        private const val PHONE_PERMISSIONS_REQUEST_CODE = 6412
    }
}