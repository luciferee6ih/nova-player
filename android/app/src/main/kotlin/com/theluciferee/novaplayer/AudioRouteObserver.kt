package com.theluciferee.novaplayer

import android.annotation.SuppressLint
import android.app.UiModeManager
import android.bluetooth.BluetoothAdapter
import android.bluetooth.BluetoothClass
import android.bluetooth.BluetoothManager
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.res.Configuration
import android.database.ContentObserver
import android.media.AudioAttributes
import android.media.AudioDeviceCallback
import android.media.AudioDeviceInfo
import android.media.AudioManager
import android.media.MediaRouter
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import android.util.Log
import io.flutter.plugin.common.MethodChannel

/**
 * The player's output-device button and volume row (1.1.1).
 *
 * Channel `com.theluciferee.novaplayer/audio_route`:
 *  - Dart -> native: `getRoute`, `getVolume`, `setVolume` (index), `listen`,
 *    `cancel`.
 *  - native -> Dart (while listening): `onRoute` ({kind, name}) whenever the
 *    media output changes (AudioDeviceCallback, headset plug, Bluetooth A2DP
 *    connect/disconnect, becoming noisy, car mode), `onVolume`
 *    ({current, max}) whenever the music stream volume changes (hardware
 *    keys, another app, the system panel).
 *
 * Route kinds: speaker, wired, usb, bluetooth, bluetoothSpeaker, car, hdmi,
 * cast, hearingAid, dock.
 */
class AudioRouteObserver(
    private val context: Context,
    private val channel: MethodChannel,
) {
    private val am = context.getSystemService(Context.AUDIO_SERVICE) as AudioManager
    private val main = Handler(Looper.getMainLooper())
    private var listening = false
    private var lastRoute: Map<String, Any?>? = null
    private var lastVolume = -1

    private val deviceCallback = object : AudioDeviceCallback() {
        override fun onAudioDevicesAdded(addedDevices: Array<out AudioDeviceInfo>?) = pushRouteSoon()
        override fun onAudioDevicesRemoved(removedDevices: Array<out AudioDeviceInfo>?) = pushRouteSoon()
    }

    private val receiver = object : BroadcastReceiver() {
        override fun onReceive(c: Context?, intent: Intent?) {
            when (intent?.action) {
                "android.media.VOLUME_CHANGED_ACTION" -> pushVolume()
                else -> pushRouteSoon()
            }
        }
    }

    private val volumeObserver = object : ContentObserver(main) {
        override fun onChange(selfChange: Boolean) = pushVolume()
    }

    fun handle(method: String, args: Any?, result: MethodChannel.Result) {
        when (method) {
            "getRoute" -> result.success(currentRoute())
            "getVolume" -> result.success(volume())
            "setVolume" -> {
                val max = am.getStreamMaxVolume(AudioManager.STREAM_MUSIC)
                val index = ((args as? Number)?.toInt() ?: 0).coerceIn(0, max)
                try {
                    am.setStreamVolume(AudioManager.STREAM_MUSIC, index, 0)
                } catch (e: SecurityException) {
                    // Do Not Disturb can refuse volume changes.
                    Log.w(TAG, "setStreamVolume refused", e)
                }
                lastVolume = am.getStreamVolume(AudioManager.STREAM_MUSIC)
                result.success(volume())
            }
            "listen" -> {
                start()
                result.success(null)
            }
            "cancel" -> {
                stop()
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    @SuppressLint("UnspecifiedRegisterReceiverFlag")
    private fun start() {
        if (listening) return
        listening = true
        am.registerAudioDeviceCallback(deviceCallback, main)
        val filter = IntentFilter().apply {
            addAction(AudioManager.ACTION_HEADSET_PLUG)
            addAction(AudioManager.ACTION_AUDIO_BECOMING_NOISY)
            addAction("android.bluetooth.a2dp.profile.action.CONNECTION_STATE_CHANGED")
            addAction("android.bluetooth.device.action.ACL_CONNECTED")
            addAction("android.bluetooth.device.action.ACL_DISCONNECTED")
            addAction(UiModeManager.ACTION_ENTER_CAR_MODE)
            addAction(UiModeManager.ACTION_EXIT_CAR_MODE)
            addAction("android.media.VOLUME_CHANGED_ACTION")
        }
        try {
            if (Build.VERSION.SDK_INT >= 33) {
                context.registerReceiver(receiver, filter, Context.RECEIVER_EXPORTED)
            } else {
                context.registerReceiver(receiver, filter)
            }
        } catch (e: Exception) {
            Log.w(TAG, "registerReceiver failed", e)
        }
        try {
            context.contentResolver.registerContentObserver(
                Settings.System.CONTENT_URI, true, volumeObserver,
            )
        } catch (e: Exception) {
            Log.w(TAG, "registerContentObserver failed", e)
        }
        lastRoute = null
        lastVolume = -1
        pushRoute()
        pushVolume()
    }

    fun stop() {
        if (!listening) return
        listening = false
        try { am.unregisterAudioDeviceCallback(deviceCallback) } catch (_: Exception) {}
        try { context.unregisterReceiver(receiver) } catch (_: Exception) {}
        try { context.contentResolver.unregisterContentObserver(volumeObserver) } catch (_: Exception) {}
        main.removeCallbacksAndMessages(null)
    }

    // Broadcasts can arrive before the audio policy has switched the route;
    // read it now and once more shortly after.
    private fun pushRouteSoon() {
        if (!listening) return
        pushRoute()
        main.postDelayed({ pushRoute() }, 350)
    }

    private fun pushRoute() {
        if (!listening) return
        val route = try { currentRoute() } catch (e: Exception) { mapOf("kind" to "speaker", "name" to null) }
        if (route == lastRoute) return
        lastRoute = route
        channel.invokeMethod("onRoute", route)
    }

    private fun pushVolume() {
        if (!listening) return
        val v = volume()
        val current = v["current"] as Int
        if (current == lastVolume) return
        lastVolume = current
        channel.invokeMethod("onVolume", v)
    }

    private fun volume(): Map<String, Any?> = mapOf(
        "current" to am.getStreamVolume(AudioManager.STREAM_MUSIC),
        "max" to am.getStreamMaxVolume(AudioManager.STREAM_MUSIC),
    )

    private fun currentRoute(): Map<String, Any?> {
        // Cast (a remote route selected in the system output switcher).
        try {
            @Suppress("DEPRECATION")
            val mr = context.getSystemService(Context.MEDIA_ROUTER_SERVICE) as MediaRouter
            val r = mr.getSelectedRoute(MediaRouter.ROUTE_TYPE_LIVE_AUDIO)
            if (r != null && r.playbackType == MediaRouter.RouteInfo.PLAYBACK_TYPE_REMOTE) {
                return mapOf("kind" to "cast", "name" to r.getName(context)?.toString())
            }
        } catch (_: Exception) {}

        val device = activeDevice()
        val carMode = try {
            val ui = context.getSystemService(Context.UI_MODE_SERVICE) as UiModeManager
            ui.currentModeType == Configuration.UI_MODE_TYPE_CAR
        } catch (_: Exception) { false }
        if (device == null) {
            return mapOf("kind" to if (carMode) "car" else "speaker", "name" to null)
        }
        val name = device.productName?.toString()?.takeIf {
            it.isNotBlank() && it != Build.MODEL
        }
        var kind = kindOf(device) ?: "speaker"
        if (kind == "bluetooth") {
            kind = bluetoothKind(device, name) ?: kind
        }
        if (carMode && kind != "wired" && kind != "usb") kind = "car"
        return mapOf("kind" to kind, "name" to if (kind == "speaker") null else name)
    }

    /** The device music plays through now. */
    private fun activeDevice(): AudioDeviceInfo? {
        if (Build.VERSION.SDK_INT >= 33) {
            try {
                val attrs = AudioAttributes.Builder()
                    .setUsage(AudioAttributes.USAGE_MEDIA)
                    .setContentType(AudioAttributes.CONTENT_TYPE_MUSIC)
                    .build()
                val routed = am.getAudioDevicesForAttributes(attrs)
                routed.firstOrNull { kindOf(it) != null }?.let { return it }
            } catch (e: Exception) {
                Log.w(TAG, "getAudioDevicesForAttributes failed", e)
            }
        }
        // Older phones: Android's usual media routing priority.
        return am.getDevices(AudioManager.GET_DEVICES_OUTPUTS)
            .filter { kindOf(it) != null }
            .minByOrNull { priority(kindOf(it)!!) }
    }

    @SuppressLint("MissingPermission")
    private fun bluetoothKind(d: AudioDeviceInfo, name: String?): String? {
        if (d.type == AudioDeviceInfo.TYPE_BLE_SPEAKER) return "bluetoothSpeaker"
        // The device class needs BLUETOOTH_CONNECT on Android 12+; without
        // it this throws and the name is the only hint.
        try {
            val bm = context.getSystemService(Context.BLUETOOTH_SERVICE) as BluetoothManager?
            val adapter: BluetoothAdapter? = bm?.adapter
            val address = d.address
            if (adapter != null && !address.isNullOrEmpty() &&
                BluetoothAdapter.checkBluetoothAddress(address)
            ) {
                val cls = adapter.getRemoteDevice(address).bluetoothClass?.deviceClass
                when (cls) {
                    BluetoothClass.Device.AUDIO_VIDEO_CAR_AUDIO,
                    BluetoothClass.Device.AUDIO_VIDEO_HANDSFREE -> return "car"
                    BluetoothClass.Device.AUDIO_VIDEO_LOUDSPEAKER,
                    BluetoothClass.Device.AUDIO_VIDEO_PORTABLE_AUDIO,
                    BluetoothClass.Device.AUDIO_VIDEO_HIFI_AUDIO -> return "bluetoothSpeaker"
                    BluetoothClass.Device.AUDIO_VIDEO_HEADPHONES,
                    BluetoothClass.Device.AUDIO_VIDEO_WEARABLE_HEADSET -> return "bluetooth"
                }
            }
        } catch (_: SecurityException) {
        } catch (_: Exception) {
        }
        val n = name?.lowercase() ?: return null
        if (CAR_HINTS.any { n.contains(it) }) return "car"
        if (SPEAKER_HINTS.any { n.contains(it) }) return "bluetoothSpeaker"
        return null
    }

    private fun kindOf(d: AudioDeviceInfo): String? = when (d.type) {
        AudioDeviceInfo.TYPE_BUILTIN_SPEAKER,
        AudioDeviceInfo.TYPE_BUILTIN_SPEAKER_SAFE -> "speaker"
        AudioDeviceInfo.TYPE_WIRED_HEADSET,
        AudioDeviceInfo.TYPE_WIRED_HEADPHONES,
        AudioDeviceInfo.TYPE_LINE_ANALOG,
        AudioDeviceInfo.TYPE_AUX_LINE -> "wired"
        AudioDeviceInfo.TYPE_BLUETOOTH_A2DP,
        AudioDeviceInfo.TYPE_BLE_HEADSET,
        AudioDeviceInfo.TYPE_BLE_BROADCAST -> "bluetooth"
        AudioDeviceInfo.TYPE_BLE_SPEAKER -> "bluetoothSpeaker"
        AudioDeviceInfo.TYPE_USB_DEVICE,
        AudioDeviceInfo.TYPE_USB_HEADSET,
        AudioDeviceInfo.TYPE_USB_ACCESSORY -> "usb"
        AudioDeviceInfo.TYPE_HDMI,
        AudioDeviceInfo.TYPE_HDMI_ARC,
        AudioDeviceInfo.TYPE_HDMI_EARC -> "hdmi"
        AudioDeviceInfo.TYPE_HEARING_AID -> "hearingAid"
        AudioDeviceInfo.TYPE_DOCK,
        AudioDeviceInfo.TYPE_DOCK_ANALOG -> "dock"
        else -> null
    }

    private fun priority(kind: String): Int = when (kind) {
        "usb" -> 0
        "wired" -> 1
        "dock" -> 2
        "bluetooth", "bluetoothSpeaker", "car" -> 3
        "hearingAid" -> 4
        "hdmi" -> 5
        else -> 6
    }

    companion object {
        private const val TAG = "NovaAudioRoute"
        private val CAR_HINTS = listOf("car audio", "carkit", "car kit", "my car", "vehicle", "android auto", "ماشین")
        private val SPEAKER_HINTS = listOf("speaker", "soundbar", "boombox", "اسپیکر")
    }
}
