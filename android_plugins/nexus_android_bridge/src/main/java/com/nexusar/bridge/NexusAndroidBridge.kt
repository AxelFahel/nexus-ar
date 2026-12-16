package com.nexusar.bridge

import android.content.Context
import android.net.ConnectivityManager
import android.net.NetworkCapabilities
import android.net.wifi.WifiManager
import android.os.BatteryManager
import android.os.Build
import android.os.PowerManager
import org.godotengine.godot.Dictionary
import org.godotengine.godot.Godot
import org.godotengine.godot.plugin.GodotPlugin
import org.godotengine.godot.plugin.UsedByGodot
import java.net.Inet4Address
import java.net.NetworkInterface

/**
 * NEXUS AR - Plugin Android nativo (Godot Android Plugin v2 em Kotlin).
 * Fornece recursos nativos de rede local (MulticastLock para descoberta LAN UDP/DNS-SD),
 * leitura de IPv4 da interface Wi-Fi e telemetria real de bateria e estado termico.
 * Nenhuma imagem, dado pessoal ou credencial e armazenado ou transmitido.
 */
class NexusAndroidBridge(godot: Godot) : GodotPlugin(godot) {

    private var multicastLock: WifiManager.MulticastLock? = null

    override fun getPluginName(): String = "NexusAndroidBridge"

    @UsedByGodot
    fun setMulticastLock(acquire: Boolean) {
        val ctx = activity?.applicationContext ?: return
        val wifi = ctx.getSystemService(Context.WIFI_SERVICE) as? WifiManager ?: return
        if (acquire) {
            if (multicastLock == null) {
                multicastLock = wifi.createMulticastLock("nexus_ar_lan_discovery").apply {
                    setReferenceCounted(false)
                }
            }
            if (multicastLock?.isHeld == false) {
                multicastLock?.acquire()
            }
        } else {
            if (multicastLock?.isHeld == true) {
                multicastLock?.release()
            }
        }
    }

    @UsedByGodot
    fun getWifiInfo(): Dictionary {
        val result = Dictionary()
        val ctx = activity?.applicationContext
        var isWifi = false
        if (ctx != null) {
            val cm = ctx.getSystemService(Context.CONNECTIVITY_SERVICE) as? ConnectivityManager
            val net = cm?.activeNetwork
            val caps = cm?.getNetworkCapabilities(net)
            isWifi = caps?.hasTransport(NetworkCapabilities.TRANSPORT_WIFI) == true
        }
        val ip = findLocalIpv4()
        result["connected"] = isWifi && ip.isNotEmpty()
        result["ip"] = ip
        result["label"] = if (isWifi && ip.isNotEmpty()) "REDE LOCAL (Wi-Fi)" else "WI-FI INDISPONÍVEL"
        return result
    }

    @UsedByGodot
    fun getDeviceTelemetry(): Dictionary {
        val result = Dictionary()
        val ctx = activity?.applicationContext
        if (ctx != null) {
            val bm = ctx.getSystemService(Context.BATTERY_SERVICE) as? BatteryManager
            result["battery_pct"] = bm?.getIntProperty(BatteryManager.BATTERY_PROPERTY_CAPACITY) ?: -1
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                val pm = ctx.getSystemService(Context.POWER_SERVICE) as? PowerManager
                val thermal = when (pm?.currentThermalStatus) {
                    PowerManager.THERMAL_STATUS_NONE -> "Normal"
                    PowerManager.THERMAL_STATUS_LIGHT -> "Morno"
                    PowerManager.THERMAL_STATUS_MODERATE -> "Moderado"
                    PowerManager.THERMAL_STATUS_SEVERE -> "Alto"
                    PowerManager.THERMAL_STATUS_CRITICAL -> "Crítico"
                    else -> "Normal"
                }
                result["thermal_status"] = thermal
            } else {
                result["thermal_status"] = "API < 29"
            }
        }
        return result
    }

    private fun findLocalIpv4(): String {
        try {
            val ifaces = NetworkInterface.getNetworkInterfaces() ?: return ""
            while (ifaces.hasMoreElements()) {
                val nif = ifaces.nextElement()
                if (!nif.isUp || nif.isLoopback) continue
                val addrs = nif.inetAddresses
                while (addrs.hasMoreElements()) {
                    val addr = addrs.nextElement()
                    if (addr is Inet4Address && !addr.isLoopbackAddress) {
                        val host = addr.hostAddress ?: continue
                        if (host.startsWith("192.168.") || host.startsWith("10.") || host.startsWith("172.")) {
                            return host
                        }
                    }
                }
            }
        } catch (_: Exception) {
        }
        return ""
    }

    override fun onMainDestroy() {
        setMulticastLock(false)
        super.onMainDestroy()
    }
}
