package me.carda.awesome_notifications_foreground_service

import android.app.Service
import android.os.Build

/** How the system handles the service when it ends the app (the Dart enum's names). */
internal enum class ForegroundStartMode(val android: Int) {
    stick(Service.START_STICKY),
    stickCompatibility(Service.START_STICKY_COMPATIBILITY),
    notStick(Service.START_NOT_STICKY),
    redeliverIntent(Service.START_REDELIVER_INTENT);

    companion object {
        /** Absent: [stick]; unknown: null (the call fails). */
        fun from(value: Any?): ForegroundStartMode? =
            if (value !is String) stick
            else entries.firstOrNull { it.name.equals(value, ignoreCase = true) }
    }
}

/**
 * The type given to `startForeground` (the Dart enum's names). The types newer
 * than the device's Android are none on it, as in 0.12.1.
 */
internal enum class ForegroundServiceType(private val type: Int, private val since: Int = 0) {
    none(0),
    manifest(-1),
    dataSync(1),
    mediaPlayback(1 shl 1),
    phoneCall(1 shl 2),
    location(1 shl 3),
    connectedDevice(1 shl 4),
    mediaProjection(1 shl 5),
    camera(1 shl 6),
    microphone(1 shl 7),
    health(1 shl 8, Build.VERSION_CODES.UPSIDE_DOWN_CAKE),
    remoteMessaging(1 shl 9, Build.VERSION_CODES.UPSIDE_DOWN_CAKE),
    systemExempted(1 shl 10, Build.VERSION_CODES.UPSIDE_DOWN_CAKE),
    shortService(1 shl 11, Build.VERSION_CODES.UPSIDE_DOWN_CAKE),
    mediaProcessing(1 shl 13, Build.VERSION_CODES.VANILLA_ICE_CREAM),
    specialUse(1 shl 30, Build.VERSION_CODES.UPSIDE_DOWN_CAKE);

    /** The `ServiceInfo.FOREGROUND_SERVICE_TYPE_*` on this Android. */
    val android: Int get() = if (Build.VERSION.SDK_INT >= since) type else 0

    companion object {
        /** Absent: [none]; unknown: null (the call fails). */
        fun from(value: Any?): ForegroundServiceType? =
            if (value !is String) none
            else entries.firstOrNull { it.name.equals(value, ignoreCase = true) }
    }
}
