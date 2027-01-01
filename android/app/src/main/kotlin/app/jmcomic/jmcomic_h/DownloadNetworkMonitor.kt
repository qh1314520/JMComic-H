package app.jmcomic.jmcomic_h

import android.net.ConnectivityManager
import android.net.Network
import android.net.NetworkCapabilities
import android.net.NetworkRequest
import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel

/** Observe usable transports underneath the default route, including when it is a VPN. */
internal class DownloadNetworkMonitor(
    messenger: BinaryMessenger,
    private val connectivity: ConnectivityManager,
) : EventChannel.StreamHandler {
    private val main = Handler(Looper.getMainLooper())
    private val method = MethodChannel(messenger, "app.jmcomic.jmcomic_h/download_network")
    private val stream = EventChannel(messenger, "app.jmcomic.jmcomic_h/download_network_changes")
    private var sink: EventChannel.EventSink? = null
    private var registered = false

    private val callback = object : ConnectivityManager.NetworkCallback() {
        override fun onAvailable(network: Network) = publish()
        override fun onLost(network: Network) = publish()
    }

    init {
        method.setMethodCallHandler { call, result ->
            if (call.method == "hasTransport") result.success(hasTransport())
            else result.notImplemented()
        }
        stream.setStreamHandler(this)
    }

    @Suppress("DEPRECATION") // Snapshot for startup; network changes use callbacks.
    private fun hasTransport(): Boolean = connectivity.allNetworks.any { network ->
        val capabilities = connectivity.getNetworkCapabilities(network)
        capabilities != null &&
            capabilities.hasCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET) &&
            capabilities.hasCapability(NetworkCapabilities.NET_CAPABILITY_NOT_VPN)
    }

    private fun publish() {
        main.post { sink?.success(hasTransport()) }
    }

    override fun onListen(arguments: Any?, events: EventChannel.EventSink) {
        sink = events
        val request = NetworkRequest.Builder()
            .addCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET)
            .addCapability(NetworkCapabilities.NET_CAPABILITY_NOT_VPN)
            .build()
        connectivity.registerNetworkCallback(request, callback)
        registered = true
        publish()
    }

    override fun onCancel(arguments: Any?) {
        sink = null
        if (registered) {
            connectivity.unregisterNetworkCallback(callback)
            registered = false
        }
    }

    fun dispose() {
        onCancel(null)
        stream.setStreamHandler(null)
        method.setMethodCallHandler(null)
    }
}
