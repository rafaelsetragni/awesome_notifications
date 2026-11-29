package me.carda.android_awn_core

import android.app.NotificationChannel
import android.app.NotificationManager
import android.content.Context
import android.media.AudioAttributes
import android.media.RingtoneManager
import android.net.Uri
import android.os.Build
import java.util.concurrent.ConcurrentHashMap

/**
 * The channels the app set (process-wide, so the builder reads the same channel
 * the engine created) and the Android channel creation of 0.12
 * `ChannelManager.setAndroidChannel`, for the parts 1.0 ports:
 *  - sound: `playSound` (default true) plays `soundSource` (a
 *    `resource://raw/name`, `res_name` first) or, without one, the system's
 *    default sound of the channel's `defaultRingtoneType` (Notification,
 *    Alarm or Ringtone; default Notification), with the
 *    `CONTENT_TYPE_SONIFICATION` / `USAGE_NOTIFICATION` attributes;
 *    `playSound: false` is a silent channel;
 *  - vibration (default on) with its pattern, lights (default on) with the
 *    LED color, and the badge (default off);
 *  - critical alerts (0.12.1): `criticalAlerts: true` makes the channel
 *    bypass Do Not Disturb (`setBypassDnd`). Channel-only: nothing touches
 *    the device's interruption filter or notification policy;
 *  - the importance (0.12: its ordinal, so `Max` is `IMPORTANCE_MAX`) and
 *    the channel group (`channelGroupKey`, when that group was set by
 *    `initialize`'s `channelGroups`).
 */
object ChannelManager {

    private val channels = ConcurrentHashMap<String, Map<String, Any?>>()

    /**
     * 0.12 `ChannelGroupManager.saveChannelGroup`: a group with an empty
     * `channelGroupName` or `channelGroupKey` is skipped; otherwise its
     * Android channel group is created (Android 8+).
     */
    fun setChannelGroup(context: Context, groupData: Map<String, Any?>) {
        val key = string012(groupData[Definitions.NOTIFICATION_CHANNEL_GROUP_KEY])
        val name = string012(groupData[Definitions.NOTIFICATION_CHANNEL_GROUP_NAME])
        if (name.isNullOrBlank() || key.isNullOrBlank()) return
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            notificationManager(context).createNotificationChannelGroup(
                android.app.NotificationChannelGroup(key, name))
        }
    }

    /** Whether a channel group [key] was set (0.12 `getChannelGroupByKey != null`). */
    private fun channelGroupExists(context: Context, key: String): Boolean =
        Build.VERSION.SDK_INT >= Build.VERSION_CODES.O &&
            notificationManager(context).notificationChannelGroups.any { it.id == key }

    private const val PREFERENCES = "awesome_notifications_channels"
    private const val KEY_CHANNELS = "channels"

    /**
     * Reads back the channels the app set in an earlier process (0.12.1 kept
     * them in its `SharedManager`), so a notification built with the app killed
     * (a push, a schedule) has its channel. Called at process start; channels
     * set since then win.
     */
    @Suppress("UNCHECKED_CAST")
    fun load(context: Context) {
        val json = preferences(context).getString(KEY_CHANNELS, null) ?: return
        val stored = try {
            JsonUtils.getInstance().fromJson(json)
        } catch (_: org.json.JSONException) {
            return
        }
        for ((key, value) in stored) {
            (value as? Map<String, Any?>)?.let { channels.putIfAbsent(key, it) }
        }
    }

    private fun store(context: Context) {
        val plain = channels.mapValues { (_, data) ->
            data.mapValues { (_, value) ->
                when (value) { // JSON has no primitive arrays
                    is LongArray -> value.toList()
                    is IntArray -> value.toList()
                    else -> value
                }
            }
        }
        preferences(context).edit()
            .putString(KEY_CHANNELS, JsonUtils.getInstance().toJson(plain)).apply()
    }

    private fun preferences(context: Context) =
        context.getSharedPreferences(PREFERENCES, Context.MODE_PRIVATE)

    /** 0.12.1 `getChannelByKey != null`. */
    fun exists(context: Context, channelKey: String?): Boolean =
        getChannel(channelKey) != null ||
            (!channelKey.isNullOrEmpty() && getAndroidChannel(context, channelKey) != null)

    /** 0.12.1 `isChannelEnabled`: its importance isn't None. */
    fun isEnabled(context: Context, channelKey: String): Boolean {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = getAndroidChannel(context, channelKey) ?: return true
            return channel.importance != NotificationManager.IMPORTANCE_NONE
        }
        return importance(getChannel(channelKey)) != NotificationImportance.None
    }

    /** The channel data the app set for [channelKey], if any. */
    fun getChannel(channelKey: String?): Map<String, Any?>? =
        channelKey?.let { channels[it] }

    /** Keeps the channel data and creates its Android channel (Android 8+). */
    fun setChannel(context: Context, channelData: Map<String, Any?>) {
        val key = channelData[Definitions.NOTIFICATION_CHANNEL_KEY] as? String ?: return
        channels[key] = channelData
        store(context)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            createAndroidChannel(context, key, channelData)
        }
    }

    /**
     * 0.12.1 `removeChannel`: forgets the channel and deletes its Android channel.
     * Answers true even when there was none (0.12.1 quirk).
     */
    fun removeChannel(context: Context, channelKey: String): Boolean {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val forceUpdated = getAndroidChannel(context, channelKey)?.id
            notificationManager(context).deleteNotificationChannel(channelKey)
            if (forceUpdated != null && forceUpdated != channelKey) {
                notificationManager(context).deleteNotificationChannel(forceUpdated)
            }
        }
        channels.remove(channelKey)
        store(context)
        return true
    }

    private fun createAndroidChannel(context: Context, key: String, channelData: Map<String, Any?>) {
        val name = channelData[Definitions.NOTIFICATION_CHANNEL_NAME] as? String ?: key
        val importance = NotificationImportance
            .from(channelData[Definitions.NOTIFICATION_IMPORTANCE] as? String)
            .toAndroidImportance()
        val channel = NotificationChannel(key, name, importance)
        (channelData[Definitions.NOTIFICATION_CHANNEL_DESCRIPTION] as? String)?.let {
            channel.description = it
        }

        // 0.12: the channel joins its group only when that group exists.
        val groupKey = string012(channelData[Definitions.NOTIFICATION_CHANNEL_GROUP_KEY])
        if (!groupKey.isNullOrBlank() && channelGroupExists(context, groupKey)) {
            channel.group = groupKey
        }

        if (playSound(channelData)) {
            val audioAttributes = AudioAttributes.Builder()
                .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                .setUsage(AudioAttributes.USAGE_NOTIFICATION)
                .build()
            channel.setSound(
                retrieveSoundResourceUri(
                    context,
                    defaultRingtoneType(channelData),
                    channelData[Definitions.NOTIFICATION_SOUND_SOURCE] as? String
                ),
                audioAttributes
            )
        } else {
            channel.setSound(null, null)
        }

        channel.enableVibration(enableVibration(channelData))
        vibrationPattern(channelData)?.takeIf { it.isNotEmpty() }?.let { channel.vibrationPattern = it }

        val enableLights = enableLights(channelData)
        channel.enableLights(enableLights)
        if (enableLights) channel.lightColor = ledColor(channelData)

        if (criticalAlerts(channelData)) channel.setBypassDnd(true)

        channel.setShowBadge(showBadge(channelData))

        notificationManager(context).createNotificationChannel(channel)
    }

    // MARK: - Channel fields (0.12 NotificationChannelModel.fromMap defaults)

    /** 0.12: only a Boolean counts; default true. */
    fun playSound(channelData: Map<String, Any?>?): Boolean =
        channelData?.get(Definitions.NOTIFICATION_PLAY_SOUND) as? Boolean ?: true

    fun defaultRingtoneType(channelData: Map<String, Any?>?): DefaultRingtoneType =
        DefaultRingtoneType.from(channelData?.get(Definitions.NOTIFICATION_DEFAULT_RINGTONE_TYPE))

    /** 0.12: only a Boolean counts; default true. */
    fun enableVibration(channelData: Map<String, Any?>?): Boolean =
        channelData?.get(Definitions.NOTIFICATION_ENABLE_VIBRATION) as? Boolean ?: true

    /** 0.12: only a Boolean counts; default true. */
    fun enableLights(channelData: Map<String, Any?>?): Boolean =
        channelData?.get(Definitions.NOTIFICATION_ENABLE_LIGHTS) as? Boolean ?: true

    /** 0.12: only a Boolean counts; default false. */
    fun showBadge(channelData: Map<String, Any?>?): Boolean =
        channelData?.get(Definitions.NOTIFICATION_CHANNEL_SHOW_BADGE) as? Boolean ?: false

    /** Dart's `Int64List` arrives as a LongArray (a list from JSON). */
    fun vibrationPattern(channelData: Map<String, Any?>?): LongArray? =
        when (val value = channelData?.get(Definitions.NOTIFICATION_VIBRATION_PATTERN)) {
            is LongArray -> value
            is IntArray -> value.map { it.toLong() }.toLongArray()
            is List<*> -> value.mapNotNull { (it as? Number)?.toLong() }.toLongArray()
            else -> null
        }

    /**
     * 0.12 default: white, also for a value that is not a number. An ARGB
     * above Int.MAX_VALUE arrives as a Long.
     */
    fun ledColor(channelData: Map<String, Any?>?): Int =
        (channelData?.get(Definitions.NOTIFICATION_LED_COLOR) as? Number)?.toInt()
            ?: 0xFFFFFFFF.toInt()

    /** 0.12: a number; default 300 ms. */
    fun ledOnMs(channelData: Map<String, Any?>?): Int =
        (channelData?.get(Definitions.NOTIFICATION_LED_ON_MS) as? Number)?.toInt() ?: 300

    /** 0.12: a number; default 700 ms. */
    fun ledOffMs(channelData: Map<String, Any?>?): Int =
        (channelData?.get(Definitions.NOTIFICATION_LED_OFF_MS) as? Number)?.toInt() ?: 700

    /** 0.12 `importance`: default `Default`. */
    fun importance(channelData: Map<String, Any?>?): NotificationImportance =
        NotificationImportance.from(channelData?.get(Definitions.NOTIFICATION_IMPORTANCE) as? String)

    /** 0.12: only a Boolean counts; default false. */
    fun onlyAlertOnce(channelData: Map<String, Any?>?): Boolean =
        channelData?.get(Definitions.NOTIFICATION_ONLY_ALERT_ONCE) as? Boolean ?: false

    /** 0.12 `defaultPrivacy`: default Private; an unknown text is null. */
    fun defaultPrivacy(channelData: Map<String, Any?>?): NotificationPrivacy? =
        NotificationPrivacy.fromMapValue(
            channelData?.get(Definitions.NOTIFICATION_DEFAULT_PRIVACY), NotificationPrivacy.Private)

    fun groupSort(channelData: Map<String, Any?>?): GroupSort? =
        GroupSort.from(channelData?.get(Definitions.NOTIFICATION_GROUP_SORT))

    fun groupAlertBehavior(channelData: Map<String, Any?>?): GroupAlertBehaviour =
        GroupAlertBehaviour.from(channelData?.get(Definitions.NOTIFICATION_GROUP_ALERT_BEHAVIOR))

    /** 0.12 `groupKey`: a String (any other value as its text); default null. */
    fun groupKey(channelData: Map<String, Any?>?): String? =
        string012(channelData?.get(Definitions.NOTIFICATION_GROUP_KEY))

    /**
     * 0.12 `defaultColor` (a Long): a number, or a `0x`/`#` hex text (alpha
     * FF when it has 6 digits); default `0xFF000000` (black).
     */
    fun defaultColor(channelData: Map<String, Any?>?): Int {
        val black = 0xFF000000L
        val value = channelData?.get(Definitions.NOTIFICATION_DEFAULT_COLOR)
        val long = when (value) {
            null -> black
            is Number -> value.toLong()
            is String -> {
                val matcher = java.util.regex.Pattern
                    .compile("(0x|#)(\\w{2})?(\\w{6})", java.util.regex.Pattern.CASE_INSENSITIVE)
                    .matcher(value)
                if (matcher.find()) {
                    val text = (matcher.group(2) ?: "FF") + matcher.group(3)
                    text.toLongOrNull(16) ?: black
                } else black
            }
            else -> black
        }
        return long.toInt()
    }

    /** 0.12 `getValueOrDefault(…, String.class, …)`: a non-String value as its text. */
    internal fun string012(value: Any?): String? = when (value) {
        null -> null
        is String -> value
        else -> value.toString()
    }

    /** 0.12: only a Boolean counts; default false. */
    fun criticalAlerts(channelData: Map<String, Any?>?): Boolean =
        channelData?.get(Definitions.NOTIFICATION_CHANNEL_CRITICAL_ALERTS) as? Boolean ?: false

    /** 0.12: only a Boolean counts; default false. */
    fun locked(channelData: Map<String, Any?>?): Boolean =
        channelData?.get(Definitions.NOTIFICATION_LOCKED) as? Boolean ?: false

    // MARK: - Sound

    /**
     * 0.12 `retrieveSoundResourceUri`: without a [soundSource], the system's
     * default sound of [ringtoneType]; with one, the raw resource it names
     * (`android.resource://<package>/<id>`), or null when it does not exist.
     */
    fun retrieveSoundResourceUri(
        context: Context,
        ringtoneType: DefaultRingtoneType,
        soundSource: String?
    ): Uri? {
        if (soundSource.isNullOrEmpty()) {
            return RingtoneManager.getDefaultUri(ringtoneType.toRingtoneManagerType())
        }
        val resourceId = audioResourceId(context, soundSource)
        return if (resourceId > 0) Uri.parse("android.resource://${context.packageName}/$resourceId")
        else null
    }

    /**
     * 0.12 `AudioUtils.getAudioResourceId`: `resource://type/name` looks up
     * `res_name` first (kept from obfuscation), then `name`. Anything else is 0.
     */
    private fun audioResourceId(context: Context, reference: String): Int {
        val lower = reference.lowercase()
        if (!lower.startsWith(MediaSourcePrefix.RESOURCE)) return 0
        val parts = reference.substring(MediaSourcePrefix.RESOURCE.length).split("/")
        if (parts.size < 2) return 0
        return try {
            val (type, label) = parts
            var id = context.resources.getIdentifier("res_$label", type, context.packageName)
            if (id == 0) id = context.resources.getIdentifier(label, type, context.packageName)
            id
        } catch (_: Exception) {
            0
        }
    }

    // MARK: - Android channel lookup

    /**
     * 0.12 `getAndroidChannel(context, channelKey)`: the channel with that id,
     * or else one whose id starts with `"<channelKey>_"` (a force-updated
     * channel of 0.12).
     */
    fun getAndroidChannel(context: Context, channelKey: String?): NotificationChannel? {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return null
        val manager = notificationManager(context)
        if (channelKey != null) manager.getNotificationChannel(channelKey)?.let { return it }
        return manager.notificationChannels.firstOrNull { it.id.startsWith(channelKey + "_") }
    }

    private fun notificationManager(context: Context): NotificationManager =
        context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager

    /** Forgets the channels set so far (tests). */
    internal fun clearForTest() = channels.clear()
}
