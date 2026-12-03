package me.carda.awesome_notifications_unifiedpush

import android.os.Handler
import android.os.Looper
import android.util.Log
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.MethodChannel.MethodCallHandler
import io.flutter.plugin.common.MethodChannel.Result
import org.unifiedpush.android.connector.UnifiedPush
import org.unifiedpush.android.connector.data.ResolvedDistributor
import me.carda.awesome_notifications_unifiedpush.UnifiedPushDefinitions as Defs

/**
 * The Flutter side of the package on Android: the distributors and the
 * registration, through the official UnifiedPush connector, and the events of
 * [AwnUnifiedPushService] forwarded to Dart while it is initialized.
 */
class AwesomeNotificationsUnifiedpushPlugin :
    FlutterPlugin, MethodCallHandler, UnifiedPushEvents.Listener {

    private var channel: MethodChannel? = null
    private lateinit var store: UnifiedPushStore
    internal lateinit var connector: UnifiedPushConnector
    private val mainHandler = Handler(Looper.getMainLooper())

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        val context = binding.applicationContext
        store = UnifiedPushStore(context)
        if (!::connector.isInitialized) connector = UnifiedPushConnector.Default(context)
        channel = MethodChannel(binding.binaryMessenger, Defs.CHANNEL).also {
            it.setMethodCallHandler(this)
        }
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        if (UnifiedPushEvents.listener === this) UnifiedPushEvents.listener = null
        channel?.setMethodCallHandler(null)
        channel = null
    }

    override fun onMethodCall(call: MethodCall, result: Result) {
        try {
            when (call.method) {
                Defs.METHOD_START -> start(call, result)
                Defs.METHOD_DISTRIBUTORS -> result.success(connector.distributors())
                Defs.METHOD_REGISTER -> register(call, result)
                Defs.METHOD_UNREGISTER -> {
                    connector.unregister()
                    store.clearEndpoint()
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        } catch (error: Exception) {
            Log.e(Defs.TAG, "${call.method} failed", error)
            result.error(Defs.REASON_INTERNAL_ERROR, error.message, null)
        }
    }

    // MARK: - Calls of Dart

    /** Listens for the events, answers the state, then hands the ones kept. */
    private fun start(call: MethodCall, result: Result) {
        store.saveOptions(
            call.argument<String>(Defs.ARG_VAPID),
            call.argument<String>(Defs.ARG_DESCRIPTION)
        )
        UnifiedPushEvents.listener = this
        val state = HashMap<String, Any?>(store.endpointState())
        state[Defs.ARG_DISTRIBUTOR] = connector.currentDistributor()
        result.success(state)
        val pending = store.drain()
        mainHandler.post {
            for (event in pending) when (event) {
                is UnifiedPushStore.PendingEvent.Data -> onData(event.bytes)
                UnifiedPushStore.PendingEvent.Unregistered -> onUnregistered()
            }
        }
    }

    private fun register(call: MethodCall, result: Result) {
        val choice = chooseDistributor(
            requested = call.argument<String>(Defs.ARG_DISTRIBUTOR),
            installed = connector.distributors(),
            current = connector::currentDistributor,
            resolveDefault = connector::resolveDefaultDistributor
        )
        val distributor = choice.distributor
        if (distributor == null) {
            result.success(answer(false, choice.failure, null))
            return
        }
        connector.saveDistributor(distributor)

        // The distributor answers through the service (a new endpoint, or a
        // failure); without an answer in time, the registration failed.
        val timeout = Runnable {
            UnifiedPushEvents.answerRegistration(false, Defs.REASON_INTERNAL_ERROR)
        }
        UnifiedPushEvents.awaitRegistration { succeeded, reason ->
            mainHandler.post {
                mainHandler.removeCallbacks(timeout)
                result.success(answer(succeeded, reason, distributor))
            }
        }
        mainHandler.postDelayed(timeout, Defs.REGISTRATION_TIMEOUT_MS)
        try {
            connector.register(store.description, store.vapid)
        } catch (_: UnifiedPush.VapidNotValidException) {
            Log.e(Defs.TAG, "The VAPID key is not a base64url P-256 public key (87 characters).")
            UnifiedPushEvents.answerRegistration(false, Defs.REASON_INTERNAL_ERROR)
        }
    }

    private fun answer(succeeded: Boolean, reason: String?, distributor: String?): Map<String, Any?> =
        mapOf(
            Defs.ARG_SUCCESS to if (succeeded) Defs.REGISTRATION_SUCCEEDED else Defs.REGISTRATION_FAILED,
            Defs.ARG_REASON to reason,
            Defs.ARG_DISTRIBUTOR to distributor
        )

    // MARK: - Events of the service

    override fun onNewEndpoint(state: Map<String, Any?>) = invoke(Defs.METHOD_NEW_ENDPOINT, state)

    override fun onData(bytes: ByteArray) = invoke(Defs.METHOD_DATA, mapOf(Defs.ARG_BYTES to bytes))

    override fun onUnregistered() = invoke(Defs.METHOD_UNREGISTERED, emptyMap<String, Any?>())

    private fun invoke(method: String, arguments: Map<String, Any?>) {
        mainHandler.post { channel?.invokeMethod(method, arguments) }
    }

    /** The distributor to register with, or why there is none. */
    data class Choice(val distributor: String?, val failure: String?)

    companion object {
        /**
         * As on Linux: the one asked for, else the one already chosen, else the
         * user's default (or the only one installed). Several without a default:
         * the app asks the user which one ([Defs.REASON_CHOOSE_DISTRIBUTOR]).
         */
        fun chooseDistributor(
            requested: String?,
            installed: List<String>,
            current: () -> String?,
            resolveDefault: () -> ResolvedDistributor
        ): Choice {
            if (requested != null) {
                return if (requested in installed) Choice(requested, null)
                else Choice(null, Defs.REASON_NO_DISTRIBUTOR)
            }
            if (installed.isEmpty()) return Choice(null, Defs.REASON_NO_DISTRIBUTOR)
            current()?.takeIf { it in installed }?.let { return Choice(it, null) }
            if (installed.size == 1) return Choice(installed.single(), null)
            return when (val resolved = resolveDefault()) {
                is ResolvedDistributor.Found ->
                    if (resolved.packageName in installed) Choice(resolved.packageName, null)
                    else Choice(null, Defs.REASON_CHOOSE_DISTRIBUTOR)
                ResolvedDistributor.ToSelect -> Choice(null, Defs.REASON_CHOOSE_DISTRIBUTOR)
                ResolvedDistributor.NoneAvailable -> Choice(null, Defs.REASON_NO_DISTRIBUTOR)
            }
        }
    }
}
