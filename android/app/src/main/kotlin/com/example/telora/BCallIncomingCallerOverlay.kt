package com.example.telora

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.database.sqlite.SQLiteDatabase
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Color
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.net.ConnectivityManager
import android.net.NetworkCapabilities
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.telecom.Call
import android.telecom.CallScreeningService
import android.telephony.PhoneNumberUtils
import android.telephony.PhoneStateListener
import android.telephony.TelephonyManager
import android.util.Log
import android.view.Gravity
import android.view.WindowManager
import android.widget.FrameLayout
import android.widget.ImageView
import android.widget.LinearLayout
import android.widget.TextView
import androidx.core.content.ContextCompat
import android.provider.Settings
import java.io.ByteArrayOutputStream
import java.net.HttpURLConnection
import java.net.URL
import java.util.Locale
import java.util.concurrent.Executors

class BCallScreeningService : CallScreeningService() {
    override fun onScreenCall(callDetails: Call.Details) {
        respondToCall(callDetails, CallScreeningService.CallResponse.Builder().build())

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q &&
            callDetails.callDirection != Call.Details.DIRECTION_INCOMING
        ) {
            return
        }

        val phone = callDetails.handle
            ?.takeIf { it.scheme == "tel" }
            ?.schemeSpecificPart
            ?: return
        val lookup = try {
            CallerIdentityStore.inspect(this, phone)
        } catch (error: Exception) {
            Log.w(TAG, "Could not inspect the local caller list.", error)
            null
        } ?: return

        val caller = lookup.identity
        if (caller != null) {
            if (lookup.showCallerNames && Settings.canDrawOverlays(this)) {
                BCallIncomingCallerOverlay.show(this, caller)
            }
            return
        }

        val notificationId = lookup.unknownNotificationId
        if (notificationId != null && !hasSuitableNetwork(this, lookup.wifiOnly)) {
            UnknownCallerDataNotification.show(this, notificationId, lookup.wifiOnly)
        }
    }

    companion object {
        private const val TAG = "BCallScreeningService"

        private fun hasSuitableNetwork(context: Context, wifiOnly: Boolean): Boolean {
            if (Build.VERSION.SDK_INT < Build.VERSION_CODES.M) return false
            val manager = context.getSystemService(ConnectivityManager::class.java) ?: return false
            val network = manager.activeNetwork ?: return false
            val capabilities = manager.getNetworkCapabilities(network) ?: return false
            return capabilities.hasCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET) &&
                capabilities.hasCapability(NetworkCapabilities.NET_CAPABILITY_VALIDATED) &&
                (!wifiOnly ||
                    capabilities.hasCapability(NetworkCapabilities.NET_CAPABILITY_NOT_METERED))
        }
    }
}

private data class LocalCallerIdentity(
    val phone: String,
    val lastName: String,
    val prename: String,
    val photoUrl: String?,
)

private data class CallerScreeningLookup(
    val identity: LocalCallerIdentity?,
    val showCallerNames: Boolean,
    val unknownNotificationId: Int?,
    val wifiOnly: Boolean,
)

private object CallerIdentityStore {
    private const val DATABASE_NAME = "bcall.db"
    private const val SHOW_NAMES_SETTING = "show_caller_names_on_lock_screen"
    private const val UPLOAD_UNKNOWN_NUMBERS_SETTING = "upload_unknown_numbers"
    private const val WIFI_ONLY_SYNC_SETTING = "wifi_only_sync"

    fun inspect(context: Context, incomingPhone: String): CallerScreeningLookup? {
        val databaseFile = context.getDatabasePath(DATABASE_NAME)
        if (!databaseFile.isFile) return null

        val candidates = phoneCandidates(context, incomingPhone)
        if (candidates.isEmpty()) return null

        val database = SQLiteDatabase.openDatabase(
            databaseFile.path,
            null,
            SQLiteDatabase.OPEN_READWRITE,
        )
        try {
            database.execSQL("PRAGMA busy_timeout = 5000")
            val showCallerNames = setting(database, SHOW_NAMES_SETTING)
            val uploadUnknownNumbers = setting(database, UPLOAD_UNKNOWN_NUMBERS_SETTING)
            val wifiOnly = setting(database, WIFI_ONLY_SYNC_SETTING)

            var identity: LocalCallerIdentity? = null
            for (candidate in candidates) {
                identity = database.rawQuery(
                    """
                        SELECT phone_e164, last_name, prename, photo_url
                        FROM finished_identity
                        WHERE phone_e164 = ? AND verified = 1
                        LIMIT 1
                    """.trimIndent(),
                    arrayOf(candidate),
                ).use { cursor ->
                    if (!cursor.moveToFirst()) {
                        null
                    } else {
                        LocalCallerIdentity(
                            phone = cursor.getString(0),
                            lastName = cursor.getString(1),
                            prename = cursor.getString(2),
                            photoUrl = cursor.getString(3),
                        )
                    }
                }
                if (identity != null) break
            }

            val unknownNotificationId = if (identity == null && uploadUnknownNumbers) {
                enqueueUnknownNumber(database, candidates.first())
            } else {
                null
            }
            return CallerScreeningLookup(
                identity = identity,
                showCallerNames = showCallerNames,
                unknownNotificationId = unknownNotificationId,
                wifiOnly = wifiOnly,
            )
        } finally {
            database.close()
        }
    }

    private fun setting(database: SQLiteDatabase, key: String): Boolean =
        database.rawQuery(
            "SELECT value FROM local_settings WHERE key = ? LIMIT 1",
            arrayOf(key),
        ).use { cursor ->
            cursor.moveToFirst() && cursor.getString(0) == "true"
        }

    private fun enqueueUnknownNumber(database: SQLiteDatabase, phone: String): Int? {
        val now = System.currentTimeMillis()
        val cutoff = now - 10 * 60 * 1000
        database.beginTransaction()
        try {
            val existing = database.rawQuery(
                """
                    SELECT id, state, notification_id FROM pending_outbox
                    WHERE phone_e164 = ? AND created_at >= ?
                    ORDER BY created_at DESC
                    LIMIT 1
                """.trimIndent(),
                arrayOf(phone, cutoff.toString()),
            ).use { cursor ->
                if (!cursor.moveToFirst()) {
                    null
                } else {
                    Triple(
                        cursor.getLong(0),
                        cursor.getString(1),
                        if (cursor.isNull(2)) null else cursor.getInt(2),
                    )
                }
            }
            if (existing != null) {
                val queuedNotificationId = if (existing.second == "queued") {
                    existing.third ?: notificationIdFor(phone).also { generatedId ->
                        database.execSQL(
                            "UPDATE pending_outbox SET notification_id = ? WHERE id = ?",
                            arrayOf(generatedId.toString(), existing.first.toString()),
                        )
                    }
                } else {
                    null
                }
                database.setTransactionSuccessful()
                return queuedNotificationId
            }

            val pendingCount = database.rawQuery(
                "SELECT COUNT(*) FROM pending_outbox",
                null,
            ).use { cursor ->
                if (cursor.moveToFirst()) cursor.getInt(0) else 0
            }
            if (pendingCount >= 500) {
                val oldIds = database.rawQuery(
                    """
                        SELECT id FROM pending_outbox
                        ORDER BY created_at ASC
                        LIMIT ?
                    """.trimIndent(),
                    arrayOf((pendingCount - 499).toString()),
                    ).use { cursor ->
                    buildList<Long> {
                        while (cursor.moveToNext()) add(cursor.getLong(0))
                    }
                }
                oldIds.forEach { id ->
                    database.delete("pending_outbox", "id = ?", arrayOf(id.toString()))
                }
            }
            val notificationId = notificationIdFor(phone)
            database.execSQL(
                """
                    INSERT INTO pending_outbox(
                        phone_e164, created_at, state, notification_id, is_emergency, requires_consent
                    ) VALUES (?, ?, 'queued', ?, 0, 1)
                """.trimIndent(),
                arrayOf<Any>(phone, now, notificationId),
            )
            database.setTransactionSuccessful()
            return notificationId
        } finally {
            database.endTransaction()
        }
    }

    private fun notificationIdFor(phone: String): Int =
        (phone.hashCode() and Int.MAX_VALUE).coerceAtLeast(1)

    private fun phoneCandidates(context: Context, incomingPhone: String): List<String> {
        val rawPhone = incomingPhone.trim()
        if (rawPhone.isEmpty()) return emptyList()

        val countryIso = (context.getSystemService(TelephonyManager::class.java)
            ?.networkCountryIso
            ?.takeIf { it.length == 2 }
            ?: Locale.getDefault().country
                .takeIf { it.length == 2 }
            ?: "RW").uppercase(Locale.ROOT)
        val candidates = linkedSetOf<String>()
        PhoneNumberUtils.formatNumberToE164(rawPhone, countryIso)?.let(candidates::add)

        val digits = PhoneNumberUtils.normalizeNumber(rawPhone)
        if (rawPhone.startsWith("+") && digits.isNotEmpty()) {
            candidates.add("+$digits")
        } else if (digits.startsWith("0") && digits.length >= 9) {
            candidates.add("+250${digits.drop(1)}")
        }
        candidates.add(rawPhone)
        return candidates.toList()
    }
}

private object UnknownCallerDataNotification {
    private const val CHANNEL_ID = "caller_id"

    fun show(context: Context, notificationId: Int, wifiOnly: Boolean) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
            ContextCompat.checkSelfPermission(
                context,
                android.Manifest.permission.POST_NOTIFICATIONS,
            ) != PackageManager.PERMISSION_GRANTED
        ) {
            Log.i(TAG, "Unknown-caller notification permission is not granted.")
            return
        }

        val manager = context.getSystemService(NotificationManager::class.java) ?: return
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O &&
            manager.getNotificationChannel(CHANNEL_ID) == null
        ) {
            manager.createNotificationChannel(
                NotificationChannel(
                    CHANNEL_ID,
                    "Caller identification",
                    NotificationManager.IMPORTANCE_HIGH,
                ).apply {
                    description = "Caller identification and lookup updates."
                },
            )
        }

        val intent = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            Intent(Settings.Panel.ACTION_INTERNET_CONNECTIVITY)
        } else {
            Intent(Settings.ACTION_WIRELESS_SETTINGS)
        }
        val contentIntent = intent.resolveActivity(context.packageManager)?.let {
            PendingIntent.getActivity(
                context,
                notificationId,
                intent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
        }
        val message = if (wifiOnly) {
            "Connect to Wi-Fi. BCall will submit this caller for identification when online."
        } else {
            "Turn on mobile data or connect to Wi-Fi. BCall will submit this caller when online."
        }
        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(context, CHANNEL_ID)
        } else {
            Notification.Builder(context)
        }.setSmallIcon(R.mipmap.ic_launcher)
            .setContentTitle("Unknown caller")
            .setContentText(message)
            .setStyle(Notification.BigTextStyle().bigText(message))
            .setCategory(Notification.CATEGORY_CALL)
            .setAutoCancel(true)
        if (contentIntent != null) builder.setContentIntent(contentIntent)

        try {
            manager.notify(notificationId, builder.build())
        } catch (error: SecurityException) {
            Log.w(TAG, "Could not display the unknown-caller notification.", error)
        }
    }

    private const val TAG = "BCallUnknownCaller"
}

private object BCallIncomingCallerOverlay {
    private const val TAG = "BCallCallerOverlay"
    private const val MAX_IMAGE_BYTES = 2 * 1024 * 1024
    private const val OVERLAY_TIMEOUT_MS = 120_000L

    private val mainHandler = Handler(Looper.getMainLooper())
    private val imageExecutor = Executors.newSingleThreadExecutor()
    private var windowManager: WindowManager? = null
    private var rootView: LinearLayout? = null
    private var currentPhone: String? = null
    private var callStateManager: TelephonyManager? = null
    private var callStateListener: PhoneStateListener? = null
    private var hasObservedRinging = false
    private var timeout: Runnable? = null

    fun show(context: Context, caller: LocalCallerIdentity) {
        mainHandler.post {
            showOnMainThread(context.applicationContext, caller)
        }
    }

    private fun showOnMainThread(context: Context, caller: LocalCallerIdentity) {
        hideOnMainThread()

        val manager = context.getSystemService(Context.WINDOW_SERVICE) as WindowManager
        val content = createCallerCard(context, caller)
        val screenWidth = context.resources.displayMetrics.widthPixels
        val params = WindowManager.LayoutParams(
            (screenWidth - dp(context, 32)).coerceAtLeast(dp(context, 280)),
            WindowManager.LayoutParams.WRAP_CONTENT,
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY
            } else {
                @Suppress("DEPRECATION")
                WindowManager.LayoutParams.TYPE_PHONE
            },
            WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or
                WindowManager.LayoutParams.FLAG_NOT_TOUCH_MODAL or
                WindowManager.LayoutParams.FLAG_NOT_TOUCHABLE or
                WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN or
                WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED,
            android.graphics.PixelFormat.TRANSLUCENT,
        ).apply {
            gravity = Gravity.TOP or Gravity.CENTER_HORIZONTAL
            y = dp(context, 72)
        }

        try {
            manager.addView(content, params)
        } catch (error: WindowManager.BadTokenException) {
            Log.w(TAG, "Could not display the caller overlay.", error)
            return
        } catch (error: SecurityException) {
            Log.w(TAG, "Overlay permission is unavailable.", error)
            return
        }

        windowManager = manager
        rootView = content
        currentPhone = caller.phone
        startCallStateListener(context)
        scheduleTimeout()

        caller.photoUrl?.let { photoUrl ->
            imageExecutor.execute {
                val bitmap = downloadImage(photoUrl)
                if (bitmap != null) {
                    mainHandler.post {
                        if (currentPhone == caller.phone) {
                            (content.tag as? ImageView)
                                ?.setImageBitmap(bitmap)
                        }
                    }
                }
            }
        }
    }

    private fun createCallerCard(
        context: Context,
        caller: LocalCallerIdentity,
    ): LinearLayout {
        val card = LinearLayout(context).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
            setPadding(dp(context, 16), dp(context, 14), dp(context, 16), dp(context, 14))
            background = GradientDrawable().apply {
                setColor(Color.rgb(20, 28, 43))
                cornerRadius = dp(context, 18).toFloat()
                setStroke(dp(context, 1), Color.rgb(72, 92, 122))
            }
            elevation = dp(context, 10).toFloat()
            contentDescription = listOf(
                callerName(caller),
                caller.phone,
                caller.prename,
            ).filter(String::isNotBlank).joinToString(", ")
        }

        val avatar = FrameLayout(context).apply {
            background = GradientDrawable().apply {
                shape = GradientDrawable.OVAL
                setColor(Color.rgb(47, 71, 105))
            }
            clipToOutline = true
        }
        val initials = TextView(context).apply {
            text = callerName(caller).split(Regex("\\s+"))
                .filter(String::isNotBlank)
                .take(2)
                .mapNotNull { it.firstOrNull()?.uppercaseChar()?.toString() }
                .joinToString("")
            setTextColor(Color.WHITE)
            textSize = 17f
            gravity = Gravity.CENTER
            typeface = Typeface.DEFAULT_BOLD
        }
        avatar.addView(
            initials,
            FrameLayout.LayoutParams(
                FrameLayout.LayoutParams.MATCH_PARENT,
                FrameLayout.LayoutParams.MATCH_PARENT,
            ),
        )
        val photo = ImageView(context).apply {
            scaleType = ImageView.ScaleType.CENTER_CROP
        }
        card.tag = photo
        avatar.addView(
            photo,
            FrameLayout.LayoutParams(
                FrameLayout.LayoutParams.MATCH_PARENT,
                FrameLayout.LayoutParams.MATCH_PARENT,
            ),
        )
        card.addView(
            avatar,
            LinearLayout.LayoutParams(dp(context, 58), dp(context, 58)).apply {
                marginEnd = dp(context, 14)
            },
        )

        val text = LinearLayout(context).apply {
            orientation = LinearLayout.VERTICAL
        }
        text.addView(label(context, "BCall verified caller", 12f, Color.rgb(173, 194, 224)))
        text.addView(label(context, callerName(caller), 18f, Color.WHITE, bold = true))
        text.addView(label(context, caller.phone, 14f, Color.rgb(232, 238, 247)))
        if (caller.prename.isNotBlank()) {
            text.addView(label(context, caller.prename, 13f, Color.rgb(173, 194, 224)))
        }
        card.addView(
            text,
            LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.WRAP_CONTENT, 1f),
        )
        return card
    }

    private fun label(
        context: Context,
        value: String,
        size: Float,
        color: Int,
        bold: Boolean = false,
    ): TextView = TextView(context).apply {
        text = value
        textSize = size
        setTextColor(color)
        if (bold) typeface = Typeface.DEFAULT_BOLD
        maxLines = 1
        ellipsize = android.text.TextUtils.TruncateAt.END
    }

    private fun callerName(caller: LocalCallerIdentity): String =
        caller.lastName.ifBlank { "Verified caller" }

    private fun startCallStateListener(context: Context) {
        if (ContextCompat.checkSelfPermission(
                context,
                android.Manifest.permission.READ_PHONE_STATE,
            ) != android.content.pm.PackageManager.PERMISSION_GRANTED
        ) {
            return
        }
        val manager = context.getSystemService(TelephonyManager::class.java) ?: return
        val listener = object : PhoneStateListener() {
            override fun onCallStateChanged(state: Int, phoneNumber: String?) {
                if (state == TelephonyManager.CALL_STATE_RINGING) {
                    hasObservedRinging = true
                } else if (hasObservedRinging) {
                    hide()
                }
            }
        }
        callStateManager = manager
        callStateListener = listener
        try {
            @Suppress("DEPRECATION")
            manager.listen(listener, PhoneStateListener.LISTEN_CALL_STATE)
        } catch (error: SecurityException) {
            Log.w(TAG, "Could not observe call state for the caller overlay.", error)
        }
    }

    private fun scheduleTimeout() {
        val dismissal = Runnable { hideOnMainThread() }
        timeout = dismissal
        mainHandler.postDelayed(dismissal, OVERLAY_TIMEOUT_MS)
    }

    private fun hide() {
        mainHandler.post { hideOnMainThread() }
    }

    private fun hideOnMainThread() {
        timeout?.let(mainHandler::removeCallbacks)
        timeout = null
        val manager = callStateManager
        val listener = callStateListener
        if (manager != null && listener != null) {
            try {
                @Suppress("DEPRECATION")
                manager.listen(listener, PhoneStateListener.LISTEN_NONE)
            } catch (error: SecurityException) {
                Log.w(TAG, "Could not stop observing call state.", error)
            }
        }
        callStateManager = null
        callStateListener = null
        hasObservedRinging = false
        val view = rootView
        if (view != null) {
            try {
                windowManager?.removeView(view)
            } catch (error: IllegalArgumentException) {
                Log.w(TAG, "Caller overlay was already removed.", error)
            }
        }
        rootView = null
        windowManager = null
        currentPhone = null
    }

    private fun downloadImage(photoUrl: String): Bitmap? {
        val uri = Uri.parse(photoUrl)
        if (uri.scheme != "https" || uri.host.isNullOrBlank() || uri.userInfo != null) {
            return null
        }
        val connection = URL(photoUrl).openConnection() as? HttpURLConnection ?: return null
        connection.connectTimeout = 2_000
        connection.readTimeout = 2_000
        connection.instanceFollowRedirects = false
        return try {
            if (connection.responseCode != HttpURLConnection.HTTP_OK ||
                connection.contentLengthLong > MAX_IMAGE_BYTES
            ) {
                null
            } else {
                connection.inputStream.use { input ->
                    val output = ByteArrayOutputStream()
                    val buffer = ByteArray(8_192)
                    var total = 0
                    while (true) {
                        val count = input.read(buffer)
                        if (count < 0) break
                        total += count
                        if (total > MAX_IMAGE_BYTES) return null
                        output.write(buffer, 0, count)
                    }
                    BitmapFactory.decodeByteArray(output.toByteArray(), 0, total)
                }
            }
        } catch (error: Exception) {
            Log.w(TAG, "Could not load the caller photo.", error)
            null
        } finally {
            connection.disconnect()
        }
    }

    private fun dp(context: Context, value: Int): Int =
        (value * context.resources.displayMetrics.density).toInt()
}
