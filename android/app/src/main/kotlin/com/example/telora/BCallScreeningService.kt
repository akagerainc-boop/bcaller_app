package com.example.telora

import android.Manifest
import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.ConnectivityManager
import android.net.Network
import android.net.NetworkCapabilities
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.SystemClock
import android.telephony.SubscriptionInfo
import android.telephony.SubscriptionManager
import android.telephony.TelephonyManager
import android.util.Log
import androidx.core.app.NotificationCompat
import androidx.core.content.ContextCompat
import org.json.JSONArray
import org.json.JSONObject
import java.net.HttpURLConnection
import java.net.URL
import java.util.concurrent.Executors

class BCallUssdWorkerReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent?) {
        val prefs = context.getSharedPreferences("bcall_ussd_worker_state", Context.MODE_PRIVATE)
        val baseUrl = prefs.getString("base_url", null) ?: return
        val token = prefs.getString("auth_token", null) ?: return
        val deviceId = prefs.getString("device_id", null) ?: return
        BCallUssdWorkerService.start(context, baseUrl, token, deviceId)
    }
}

class BCallUssdWorkerService : Service() {

    companion object {
        private const val TAG = "BCallUssdWorker"
        const val ACTION_SYNC_AND_PROCESS = "com.example.bcall.ACTION_SYNC_AND_PROCESS"
        const val EXTRA_BASE_URL = "base_url"
        const val EXTRA_AUTH_TOKEN = "auth_token"
        const val EXTRA_DEVICE_ID = "device_id"

        private const val CHANNEL_ID = "bcall_background_worker"
        private const val NOTIFICATION_ID = 4102
        private const val ALARM_REQUEST_CODE = 4103
        private const val OFFLINE_RETRY_SEC = 60L
        private const val PREFS_NAME = "bcall_ussd_worker_state"
        private const val KEY_BASE_URL = "base_url"
        private const val KEY_AUTH_TOKEN = "auth_token"
        private const val KEY_DEVICE_ID = "device_id"
        private const val KEY_PENDING_BATCH = "pending_batch_json"
        private const val KEY_COMPLETED_RESULTS = "completed_results_json"
        private const val KEY_PENDING_WORKER_FAILURES = "pending_worker_failures_json"
        private const val MAX_PENDING_WORKER_FAILURES = 50

        fun start(context: Context, baseUrl: String, authToken: String, deviceId: String) {
            val intent = Intent(context, BCallUssdWorkerService::class.java).apply {
                action = ACTION_SYNC_AND_PROCESS
                putExtra(EXTRA_BASE_URL, baseUrl)
                putExtra(EXTRA_AUTH_TOKEN, authToken)
                putExtra(EXTRA_DEVICE_ID, deviceId)
            }
            ContextCompat.startForegroundService(context, intent)
        }

        fun scheduleNextRun(context: Context, delaySec: Long) {
            val safeDelaySec = delaySec.coerceAtLeast(15L)
            val alarmManager = context.getSystemService(Context.ALARM_SERVICE) as? AlarmManager ?: return
            val intent = Intent(context, BCallUssdWorkerReceiver::class.java).apply {
                action = ACTION_SYNC_AND_PROCESS
            }
            val flags = PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            val pendingIntent = PendingIntent.getBroadcast(context, ALARM_REQUEST_CODE, intent, flags)
            val triggerAt = SystemClock.elapsedRealtime() + safeDelaySec * 1000L

            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S && !alarmManager.canScheduleExactAlarms()) {
                alarmManager.setAndAllowWhileIdle(AlarmManager.ELAPSED_REALTIME_WAKEUP, triggerAt, pendingIntent)
            } else if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                alarmManager.setExactAndAllowWhileIdle(AlarmManager.ELAPSED_REALTIME_WAKEUP, triggerAt, pendingIntent)
            } else {
                alarmManager.setExact(AlarmManager.ELAPSED_REALTIME_WAKEUP, triggerAt, pendingIntent)
            }
        }
    }

    private val executor = Executors.newSingleThreadExecutor()
    private val mainHandler = Handler(Looper.getMainLooper())
    @Volatile private var isRunning = false
    private var networkCallback: ConnectivityManager.NetworkCallback? = null

    override fun onCreate() {
        super.onCreate()
        createNotificationChannel()
        registerConnectivityWatcher()
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        startForeground(NOTIFICATION_ID, buildStatusNotification())
        val prefs = getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        intent?.getStringExtra(EXTRA_BASE_URL)?.let { prefs.edit().putString(KEY_BASE_URL, it).apply() }
        intent?.getStringExtra(EXTRA_AUTH_TOKEN)?.let { prefs.edit().putString(KEY_AUTH_TOKEN, it).apply() }
        intent?.getStringExtra(EXTRA_DEVICE_ID)?.let { prefs.edit().putString(KEY_DEVICE_ID, it).apply() }

        if (!isRunning) {
            isRunning = true
            executor.execute {
                try {
                    runWorkerLoop()
                } finally {
                    isRunning = false
                    stopForeground(STOP_FOREGROUND_REMOVE)
                    stopSelf()
                }
            }
        }
        return START_NOT_STICKY
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onDestroy() {
        unregisterConnectivityWatcher()
        executor.shutdownNow()
        super.onDestroy()
    }

    private fun hasPendingWork(prefs: android.content.SharedPreferences): Boolean {
        val pendingBatch = prefs.getString(KEY_PENDING_BATCH, null)
        val hasBatchNumbers = pendingBatch?.let {
            runCatching { JSONObject(it).optJSONArray("numbers")?.length() ?: 0 }.getOrDefault(0) > 0
        } ?: false
        val completedResults = prefs.getString(KEY_COMPLETED_RESULTS, null)
        val hasUnsentResults = completedResults?.let {
            runCatching { JSONObject(it).optJSONArray("results")?.length() ?: 0 }.getOrDefault(0) > 0
        } ?: false
        return hasBatchNumbers || hasUnsentResults
    }

    private fun runWorkerLoop() {
        val prefs = getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val baseUrl = prefs.getString(KEY_BASE_URL, null)?.trimEnd('/') ?: return
        val token = prefs.getString(KEY_AUTH_TOKEN, null) ?: return
        val deviceId = prefs.getString(KEY_DEVICE_ID, null) ?: return

        flushWorkerFailures(baseUrl, token, deviceId)
        flushCompletedResults(baseUrl, token, deviceId)
        if (!isOnline()) {
            if (hasPendingWork(prefs)) {
                scheduleNextRun(applicationContext, OFFLINE_RETRY_SEC)
            }
            return
        }

        val sims = detectActiveSims()
        postHeartbeat(baseUrl, token, deviceId, sims.keys.toList())
        flushWorkerFailures(baseUrl, token, deviceId)

        var nextPollSec = 60L
        var batchJson = prefs.getString(KEY_PENDING_BATCH, null)?.let { JSONObject(it) }
        if (batchJson == null || batchJson.optJSONArray("numbers")?.length() == 0) {
            batchJson = fetchBatch(baseUrl, token, deviceId)
            if (batchJson == null) {
                flushWorkerFailures(baseUrl, token, deviceId)
                scheduleNextRun(applicationContext, OFFLINE_RETRY_SEC)
                return
            }
            nextPollSec = batchJson.optLong("nextPollSec", 60L).coerceAtLeast(15L)
            prefs.edit().putString(KEY_PENDING_BATCH, batchJson.toString()).apply()
        } else {
            nextPollSec = batchJson.optLong("nextPollSec", 60L).coerceAtLeast(15L)
        }

        val batchId = batchJson.optString("batchId", "")
        val templates = batchJson.optJSONObject("ussdTemplates") ?: JSONObject()
        val numbers = batchJson.optJSONArray("numbers") ?: JSONArray()
        if (batchId.isEmpty() || numbers.length() == 0) {
            prefs.edit().remove(KEY_PENDING_BATCH).apply()
            flushWorkerFailures(baseUrl, token, deviceId)
            scheduleNextRun(applicationContext, nextPollSec)
            return
        }

        while (numbers.length() > 0) {
            if (!isOnline()) {
                prefs.edit().putString(KEY_PENDING_BATCH, batchJson.toString()).apply()
                scheduleNextRun(applicationContext, OFFLINE_RETRY_SEC)
                return
            }

            val item = numbers.getJSONObject(0)
            val itemId = item.getString("itemId")
            val phoneE164 = item.getString("phoneE164")
            val localPhone = item.getString("localPhone")
            val targetCarrier = item.optString("targetCarrier", "MTN").uppercase()

            val selection = selectSimAndUssd(sims, templates, targetCarrier, localPhone)
            val resultObj = if (selection == null) {
                JSONObject().apply {
                    put("itemId", itemId)
                    put("phone", phoneE164)
                    put("fullName", JSONObject.NULL)
                    put("status", "failed")
                    put("simUsed", JSONObject.NULL)
                    put("ussdExecuted", JSONObject.NULL)
                    put("rawStatus", "NO_MATCHING_SIM_OR_TEMPLATE")
                }
            } else {
                val (simCarrier, subId, ussdCode) = selection
                val outcome = executeSilentUssd(subId, ussdCode)
                val extractedName = outcome.responseText?.let { NameScanner.extractFullName(it) }
                val itemStatus = when {
                    !extractedName.isNullOrBlank() -> "identified"
                    outcome.success -> "not_found"
                    else -> "failed"
                }
                JSONObject().apply {
                    put("itemId", itemId)
                    put("phone", phoneE164)
                    put("fullName", extractedName ?: JSONObject.NULL)
                    put("status", itemStatus)
                    put("simUsed", simCarrier)
                    put("ussdExecuted", ussdCode)
                    put("rawStatus", outcome.statusCode)
                }
            }

            appendCompletedResult(batchId, resultObj)
            numbers.remove(0)
            prefs.edit().putString(KEY_PENDING_BATCH, batchJson.toString()).apply()
            flushCompletedResults(baseUrl, token, deviceId)
        }

        prefs.edit().remove(KEY_PENDING_BATCH).apply()
        flushWorkerFailures(baseUrl, token, deviceId)
        if (hasPendingWork(prefs)) {
            scheduleNextRun(applicationContext, OFFLINE_RETRY_SEC)
        } else {
            scheduleNextRun(applicationContext, nextPollSec)
        }
    }

    private fun detectActiveSims(): Map<String, Int> {
        if (ContextCompat.checkSelfPermission(this, Manifest.permission.READ_PHONE_STATE)
            != PackageManager.PERMISSION_GRANTED
        ) {
            return emptyMap()
        }
        val subManager = getSystemService(Context.TELEPHONY_SUBSCRIPTION_SERVICE) as SubscriptionManager
        val activeList: List<SubscriptionInfo> = subManager.activeSubscriptionInfoList ?: emptyList()
        val result = linkedMapOf<String, Int>()
        for (info in activeList) {
            val carrier = normalizeCarrierName(info.carrierName?.toString() ?: "")
            if (carrier.isNotEmpty() && !result.containsKey(carrier)) {
                result[carrier] = info.subscriptionId
            }
        }
        return result
    }

    private fun normalizeCarrierName(raw: String): String {
        val upper = raw.uppercase()
        return when {
            upper.contains("MTN") -> "MTN"
            upper.contains("AIRTEL") || upper.contains("TIGO") -> "AIRTEL"
            else -> ""
        }
    }

    private fun selectSimAndUssd(
        sims: Map<String, Int>,
        templates: JSONObject,
        targetCarrier: String,
        localPhone: String,
    ): Triple<String, Int, String>? {
        val target = targetCarrier.lowercase()
        val orderedSims = listOfNotNull(
            sims[targetCarrier]?.let { targetCarrier to it },
            *sims.filterKeys { it != targetCarrier }.toList().toTypedArray(),
        )
        for ((simCarrier, subId) in orderedSims) {
            val key = "sim_${simCarrier.lowercase()}_target_$target"
            val template = templates.optString(key, "")
            if (template.contains("{number}")) {
                return Triple(simCarrier, subId, template.replace("{number}", localPhone))
            }
        }
        return null
    }

    private data class UssdOutcome(
        val success: Boolean,
        val responseText: String?,
        val statusCode: String,
    )

    private fun executeSilentUssd(subscriptionId: Int, ussdCode: String): UssdOutcome {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O ||
            ContextCompat.checkSelfPermission(this, Manifest.permission.CALL_PHONE)
            != PackageManager.PERMISSION_GRANTED
        ) {
            return UssdOutcome(false, null, "MISSING_CALL_PERMISSION")
        }

        val baseTelephony = getSystemService(Context.TELEPHONY_SERVICE) as TelephonyManager
        val simTelephony = baseTelephony.createForSubscriptionId(subscriptionId)
        val lock = Object()
        var completed = false
        var outcome = UssdOutcome(false, null, "TIMEOUT")

        val callback = object : TelephonyManager.UssdResponseCallback() {
            override fun onReceiveUssdResponse(
                telephonyManager: TelephonyManager,
                request: String,
                response: CharSequence,
            ) {
                synchronized(lock) {
                    outcome = UssdOutcome(true, response.toString(), "OK")
                    completed = true
                    lock.notifyAll()
                }
            }

            override fun onReceiveUssdResponseFailed(
                telephonyManager: TelephonyManager,
                request: String,
                failureCode: Int,
            ) {
                synchronized(lock) {
                    outcome = UssdOutcome(false, null, "USSD_FAIL_$failureCode")
                    completed = true
                    lock.notifyAll()
                }
            }
        }

        mainHandler.post {
            try {
                simTelephony.sendUssdRequest(ussdCode, callback, mainHandler)
            } catch (_: SecurityException) {
                synchronized(lock) {
                    outcome = UssdOutcome(false, null, "SECURITY_EXCEPTION")
                    completed = true
                    lock.notifyAll()
                }
            }
        }

        synchronized(lock) {
            val deadline = System.currentTimeMillis() + 25_000L
            while (!completed) {
                val remaining = deadline - System.currentTimeMillis()
                if (remaining <= 0) break
                lock.wait(remaining)
            }
        }
        return outcome
    }

    private fun appendCompletedResult(batchId: String, resultObj: JSONObject) {
        val prefs = getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val wrapper = prefs.getString(KEY_COMPLETED_RESULTS, null)?.let { JSONObject(it) }
            ?: JSONObject().apply {
                put("batchId", batchId)
                put("results", JSONArray())
            }
        if (wrapper.optString("batchId") != batchId) {
            wrapper.put("batchId", batchId)
            wrapper.put("results", JSONArray())
        }
        wrapper.getJSONArray("results").put(resultObj)
        prefs.edit().putString(KEY_COMPLETED_RESULTS, wrapper.toString()).apply()
    }

    private fun flushCompletedResults(baseUrl: String, token: String, deviceId: String) {
        if (!isOnline()) return
        val prefs = getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val stored = prefs.getString(KEY_COMPLETED_RESULTS, null) ?: return
        val wrapper = JSONObject(stored)
        val results = wrapper.optJSONArray("results") ?: return
        if (results.length() == 0) return

        val payload = JSONObject().apply {
            put("deviceId", deviceId)
            put("batchId", wrapper.getString("batchId"))
            put("results", results)
        }
        if (postJson("$baseUrl/v1/workers/report", token, payload.toString(), deviceId)) {
            prefs.edit().remove(KEY_COMPLETED_RESULTS).apply()
        }
    }

    private fun postHeartbeat(baseUrl: String, token: String, deviceId: String, sims: List<String>) {
        val body = JSONObject().apply {
            put("deviceId", deviceId)
            put("simCarriers", JSONArray(sims))
            put("isOnline", true)
        }
        postJson("$baseUrl/v1/workers/heartbeat", token, body.toString(), deviceId)
    }

    private fun fetchBatch(baseUrl: String, token: String, deviceId: String): JSONObject? {
        return try {
            val batchUrl = Uri.parse("$baseUrl/v1/workers/batch")
                .buildUpon()
                .appendQueryParameter("deviceId", deviceId)
                .build()
                .toString()
            val conn = (URL(batchUrl).openConnection() as HttpURLConnection)
                .apply {
                    requestMethod = "GET"
                    connectTimeout = 15_000
                    readTimeout = 15_000
                    setRequestProperty("Authorization", "Bearer $token")
                }
            if (conn.responseCode in 200..299) {
                val text = conn.inputStream.bufferedReader().use { it.readText() }
                JSONObject(text)
            } else {
                Log.w(TAG, "Batch request failed with HTTP ${conn.responseCode}.")
                recordWorkerFailure(
                    deviceId,
                    "/v1/workers/batch",
                    conn.responseCode,
                    "HTTP_${conn.responseCode}",
                )
                null
            }
        } catch (error: Exception) {
            Log.e(TAG, "Batch request failed.", error)
            recordWorkerFailure(
                deviceId,
                "/v1/workers/batch",
                null,
                error.javaClass.simpleName,
            )
            null
        }
    }

    private fun postJson(
        url: String,
        token: String,
        jsonBody: String,
        deviceId: String,
        reportFailure: Boolean = true,
    ): Boolean {
        return try {
            val conn = (URL(url).openConnection() as HttpURLConnection).apply {
                requestMethod = "POST"
                doOutput = true
                connectTimeout = 15_000
                readTimeout = 15_000
                setRequestProperty("Authorization", "Bearer $token")
                setRequestProperty("Content-Type", "application/json")
            }
            conn.outputStream.use { it.write(jsonBody.toByteArray(Charsets.UTF_8)) }
            val responseCode = conn.responseCode
            val endpoint = Uri.parse(url).encodedPath ?: "/v1/workers/unknown"
            if (responseCode !in 200..299) {
                Log.w(
                    TAG,
                    "Worker POST ${Uri.parse(url).lastPathSegment} failed with HTTP $responseCode.",
                )
                if (reportFailure) {
                    recordWorkerFailure(
                        deviceId,
                        endpoint,
                        responseCode,
                        "HTTP_$responseCode",
                    )
                }
            } else if (endpoint == "/v1/workers/report" && reportFailure) {
                val summary = runCatching {
                    JSONObject(conn.inputStream.bufferedReader().use { it.readText() })
                }.getOrNull()
                val failedItems = summary?.optInt("failed") ?: 0
                if (failedItems > 0) {
                    Log.w(TAG, "Backend rejected or failed $failedItems worker result(s).")
                    recordWorkerFailure(
                        deviceId,
                        endpoint,
                        responseCode,
                        "REPORT_FAILED_ITEMS_$failedItems",
                    )
                }
            }
            responseCode in 200..299
        } catch (error: Exception) {
            Log.e(
                TAG,
                "Worker POST ${Uri.parse(url).lastPathSegment} failed.",
                error,
            )
            if (reportFailure) {
                recordWorkerFailure(
                    deviceId,
                    Uri.parse(url).encodedPath ?: "/v1/workers/unknown",
                    null,
                    error.javaClass.simpleName,
                )
            }
            false
        }
    }

    private fun recordWorkerFailure(
        deviceId: String,
        endpoint: String,
        httpStatus: Int?,
        errorCode: String,
    ) {
        val prefs = getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val stored = prefs.getString(KEY_PENDING_WORKER_FAILURES, null)
        val wrapper = stored?.let { runCatching { JSONObject(it) }.getOrNull() }
            ?.takeIf { it.optString("deviceId") == deviceId }
            ?: JSONObject().apply {
                put("deviceId", deviceId)
                put("events", JSONArray())
            }
        val events = wrapper.optJSONArray("events") ?: JSONArray()
        events.put(
            JSONObject().apply {
                put("endpoint", endpoint)
                put("httpStatus", httpStatus ?: JSONObject.NULL)
                put("errorCode", errorCode.take(80))
                put("occurredAtEpochMs", System.currentTimeMillis())
            },
        )
        while (events.length() > MAX_PENDING_WORKER_FAILURES) {
            events.remove(0)
        }
        wrapper.put("events", events)
        prefs.edit().putString(KEY_PENDING_WORKER_FAILURES, wrapper.toString()).commit()
    }

    private fun flushWorkerFailures(baseUrl: String, token: String, deviceId: String) {
        if (!isOnline()) return
        val prefs = getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val stored = prefs.getString(KEY_PENDING_WORKER_FAILURES, null) ?: return
        val wrapper = runCatching { JSONObject(stored) }.getOrNull() ?: run {
            prefs.edit().remove(KEY_PENDING_WORKER_FAILURES).apply()
            return
        }
        if (wrapper.optString("deviceId") != deviceId) {
            prefs.edit().remove(KEY_PENDING_WORKER_FAILURES).apply()
            return
        }
        val events = wrapper.optJSONArray("events") ?: return
        if (events.length() == 0) {
            prefs.edit().remove(KEY_PENDING_WORKER_FAILURES).apply()
            return
        }
        if (
            postJson(
                "$baseUrl/v1/workers/diagnostics",
                token,
                wrapper.toString(),
                deviceId,
                reportFailure = false,
            )
        ) {
            prefs.edit().remove(KEY_PENDING_WORKER_FAILURES).apply()
        }
    }

    private fun isOnline(): Boolean {
        val cm = getSystemService(Context.CONNECTIVITY_SERVICE) as ConnectivityManager
        val network = cm.activeNetwork ?: return false
        val caps = cm.getNetworkCapabilities(network) ?: return false
        return caps.hasCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET)
    }

    private fun registerConnectivityWatcher() {
        val cm = getSystemService(Context.CONNECTIVITY_SERVICE) as ConnectivityManager
        val callback = object : ConnectivityManager.NetworkCallback() {
            override fun onAvailable(network: Network) {
                val prefs = getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
                if (hasPendingWork(prefs) && !isRunning) {
                    val baseUrl = prefs.getString(KEY_BASE_URL, null) ?: return
                    val token = prefs.getString(KEY_AUTH_TOKEN, null) ?: return
                    val deviceId = prefs.getString(KEY_DEVICE_ID, null) ?: return
                    start(applicationContext, baseUrl, token, deviceId)
                }
            }
        }
        networkCallback = callback
        cm.registerDefaultNetworkCallback(callback)
    }

    private fun unregisterConnectivityWatcher() {
        val cm = getSystemService(Context.CONNECTIVITY_SERVICE) as ConnectivityManager
        networkCallback?.let { cm.unregisterNetworkCallback(it) }
        networkCallback = null
    }

    private fun createNotificationChannel() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = NotificationChannel(
                CHANNEL_ID,
                "BCall Background Processing",
                NotificationManager.IMPORTANCE_LOW,
            )
            val nm = getSystemService(NotificationManager::class.java)
            nm.createNotificationChannel(channel)
        }
    }

    private fun buildStatusNotification(): Notification {
        return NotificationCompat.Builder(this, CHANNEL_ID)
            .setSmallIcon(R.mipmap.ic_launcher)
            .setContentTitle("BCall running in background")
            .setContentText("Processing queued numbers")
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .build()
    }

    private object NameScanner {
        private val TRIGGER_BEFORE_COMMA = Regex(
            pattern = """(?is)\b(?:to|kuri)\s+((?:(?!\b(?:to|kuri)\b)[^,\r\n])+?)\s*,""",
        )
        private val NAME_WORD = Regex("""[\p{L}'-]+""")

        fun extractFullName(rawResponse: String): String? {
            val cleaned = rawResponse.replace("\r", "\n").trim()
            if (cleaned.isEmpty()) return null

            val candidate = TRIGGER_BEFORE_COMMA
                .findAll(cleaned)
                .lastOrNull()
                ?.groupValues
                ?.getOrNull(1)
                ?.trim()
                ?: return null

            return extractFirstAndLastName(candidate)
        }

        fun extractFirstAndLastName(rawSegment: String): String? {
            val normalizedSegment = normalizeText(rawSegment)
            if (normalizedSegment.isEmpty()) return null

            val tokens = normalizedSegment
                .split(" ")
                .map { token -> token.trim(',', '.', ';', ':', '!', '?', '"', '(', ')') }
                .filter { token -> token.isNotEmpty() && token.length >= 2 && token.matches(NAME_WORD) }

            if (tokens.isEmpty()) return null

            val firstName = tokens.first()
            val lastName = if (tokens.size >= 2) tokens.last() else null
            return if (lastName != null && !lastName.equals(firstName, ignoreCase = true)) {
                "$firstName $lastName"
            } else {
                firstName
            }
        }

        private fun normalizeText(text: String): String =
            text.replace(Regex("\\s+"), " ")
                .trim()
                .split(" ")
                .filter { it.isNotBlank() }
                .joinToString(" ") { part ->
                    part.lowercase().replaceFirstChar { ch ->
                        if (ch.isLowerCase()) ch.titlecase() else ch.toString()
                    }
                }
    }
}