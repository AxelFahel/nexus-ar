package com.nexusar.bridge

import android.content.Context
import android.hardware.Sensor
import android.hardware.SensorEvent
import android.hardware.SensorEventListener
import android.hardware.SensorManager
import android.net.ConnectivityManager
import android.net.NetworkCapabilities
import android.net.wifi.WifiManager
import android.os.BatteryManager
import android.os.Build
import android.os.PowerManager
import android.view.Surface
import org.godotengine.godot.Dictionary
import org.godotengine.godot.Godot
import org.godotengine.godot.plugin.GodotPlugin
import org.godotengine.godot.plugin.UsedByGodot
import java.net.Inet4Address
import java.net.NetworkInterface
import kotlin.math.asin
import kotlin.math.atan2

/**
 * NEXUS AR - Plugin Android nativo (Godot Android Plugin v2 em Kotlin).
 * Fornece:
 * - Fusao de sensores 6-eixos (TYPE_GAME_ROTATION_VECTOR + TYPE_GYROSCOPE) remapeada para a
 *   orientacao horizontal atual da tela (camera RA e mira 3DOF sem deriva de inclinacao).
 * - MulticastLock e IPv4 Wi-Fi para descoberta LAN UDP/DNS-SD.
 * - Telemetria real de bateria e estado termico.
 * Nenhuma imagem, dado pessoal ou credencial e armazenado ou transmitido.
 */
class NexusAndroidBridge(godot: Godot) : GodotPlugin(godot), SensorEventListener {

    private var multicastLock: WifiManager.MulticastLock? = null
    private var sensorManager: SensorManager? = null
    private var rotSensor: Sensor? = null
    private var gyroSensor: Sensor? = null
    private var sensorsRegistered = false

    private val rawRotMatrix = FloatArray(9)
    private val camRotMatrix = FloatArray(9)
    private val remappedRotMatrix = FloatArray(9)
    private val eulerAngles = FloatArray(3)

    @Volatile private var hasRotationSample = false
    @Volatile private var curYaw = 0f
    @Volatile private var curPitch = 0f
    @Volatile private var curRoll = 0f
    @Volatile private var gyroX = 0f
    @Volatile private var gyroY = 0f
    @Volatile private var gyroZ = 0f

    override fun getPluginName(): String = "NexusAndroidBridge"

    override fun onMainCreate(activity: android.app.Activity?): android.view.View? {
        val view = super.onMainCreate(activity)
        startOrientationSensors()
        return view
    }

    override fun onMainResume() {
        super.onMainResume()
        startOrientationSensors()
    }

    override fun onMainPause() {
        stopOrientationSensors()
        super.onMainPause()
    }

    private fun startOrientationSensors() {
        if (sensorsRegistered) return
        val ctx = activity?.applicationContext ?: return
        val sm = ctx.getSystemService(Context.SENSOR_SERVICE) as? SensorManager ?: return
        sensorManager = sm
        rotSensor = sm.getDefaultSensor(Sensor.TYPE_GAME_ROTATION_VECTOR)
            ?: sm.getDefaultSensor(Sensor.TYPE_ROTATION_VECTOR)
        gyroSensor = sm.getDefaultSensor(Sensor.TYPE_GYROSCOPE)

        rotSensor?.let { sm.registerListener(this, it, SensorManager.SENSOR_DELAY_GAME) }
        gyroSensor?.let { sm.registerListener(this, it, SensorManager.SENSOR_DELAY_GAME) }
        sensorsRegistered = (rotSensor != null || gyroSensor != null)
    }

    private fun stopOrientationSensors() {
        if (!sensorsRegistered) return
        sensorManager?.unregisterListener(this)
        sensorsRegistered = false
    }

    override fun onSensorChanged(event: SensorEvent?) {
        if (event == null) return
        val displayRot = getDisplayRotation()
        when (event.sensor.type) {
            Sensor.TYPE_GAME_ROTATION_VECTOR, Sensor.TYPE_ROTATION_VECTOR -> {
                SensorManager.getRotationMatrixFromVector(rawRotMatrix, event.values)
                // Remap so the device held upright facing the environment (rear camera forward)
                // reports yaw around world UP, pitch up/down from horizon, and roll around forward axis.
                when (displayRot) {
                    Surface.ROTATION_90 -> {
                        // Landscape left (top of phone on left): X'=screen right (+Y_dev), Y'=rear camera forward (-Z_dev), Z'=screen up (-X_dev)
                        SensorManager.remapCoordinateSystem(
                            rawRotMatrix,
                            SensorManager.AXIS_Y,
                            SensorManager.AXIS_MINUS_Z,
                            remappedRotMatrix
                        )
                    }
                    Surface.ROTATION_270 -> {
                        // Landscape right (top of phone on right): X'=screen right (-Y_dev), Y'=rear camera forward (-Z_dev), Z'=screen up (+X_dev)
                        SensorManager.remapCoordinateSystem(
                            rawRotMatrix,
                            SensorManager.AXIS_MINUS_Y,
                            SensorManager.AXIS_MINUS_Z,
                            remappedRotMatrix
                        )
                    }
                    else -> {
                        SensorManager.remapCoordinateSystem(
                            rawRotMatrix,
                            SensorManager.AXIS_X,
                            SensorManager.AXIS_MINUS_Z,
                            remappedRotMatrix
                        )
                    }
                }
                SensorManager.getOrientation(remappedRotMatrix, eulerAngles)
                // azimuth (yaw) around world UP: turning right increases azimuth -> negate for Godot Y rotation
                curYaw = -eulerAngles[0]
                // pitch: tilting rear camera UP makes values[1] negative -> negate for Godot +X look-up
                curPitch = -eulerAngles[1]
                curRoll = -eulerAngles[2]
                hasRotationSample = true
            }
            Sensor.TYPE_GYROSCOPE -> {
                val gx = event.values[0]
                val gy = event.values[1]
                val gz = event.values[2]
                when (displayRot) {
                    Surface.ROTATION_90 -> {
                        // Device +Y points right, -X points up
                        gyroX = gy    // pitch rate (around screen right)
                        gyroY = -gx   // yaw rate (around screen up)
                        gyroZ = gz    // roll rate
                    }
                    Surface.ROTATION_270 -> {
                        gyroX = -gy
                        gyroY = gx
                        gyroZ = gz
                    }
                    else -> {
                        gyroX = gx
                        gyroY = gy
                        gyroZ = gz
                    }
                }
            }
        }
    }

    override fun onAccuracyChanged(sensor: Sensor?, accuracy: Int) {}

    @Suppress("DEPRECATION")
    private fun getDisplayRotation(): Int {
        val act = activity ?: return Surface.ROTATION_90
        return try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                act.display?.rotation ?: Surface.ROTATION_90
            } else {
                act.windowManager?.defaultDisplay?.rotation ?: Surface.ROTATION_90
            }
        } catch (_: Exception) {
            Surface.ROTATION_90
        }
    }

    @UsedByGodot
    fun getOrientationSensors(): Dictionary {
        if (!sensorsRegistered) {
            startOrientationSensors()
        }
        val d = Dictionary()
        d["active"] = hasRotationSample
        d["yaw"] = curYaw
        d["pitch"] = curPitch
        d["roll"] = curRoll
        d["gyro_x"] = gyroX
        d["gyro_y"] = gyroY
        d["gyro_z"] = gyroZ
        return d
    }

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
        stopOrientationSensors()
        setMulticastLock(false)
        super.onMainDestroy()
    }
}
