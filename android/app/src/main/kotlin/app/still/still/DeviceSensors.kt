package app.still.still

import android.content.Context
import android.hardware.Sensor
import android.hardware.SensorEvent
import android.hardware.SensorEventListener
import android.hardware.SensorManager
import android.os.Handler
import android.os.HandlerThread
import android.os.PowerManager
import android.view.OrientationEventListener
import kotlin.math.atan2
import kotlin.math.hypot

/**
 * Level (accelerometer), device orientation and thermal events. Runs on its own thread.
 *
 * level: roll = degrees, positive when the device is tilted clockwise (viewed from the front), 0 when upright portrait;
 *        pitch = 0 when the device is vertical, positive when the top tilts back (towards face-up).
 * orientation: `degrees` is the clockwise rotation UI icons must apply to stay upright
 *        (= 360 - clockwise device rotation from natural portrait).
 */
class DeviceSensors(private val ctx: Context, private val emit: (Map<String, Any?>) -> Unit) {
    private var thread: HandlerThread? = null
    private var handler: Handler? = null
    private var sm: SensorManager? = null
    private var orientationListener: OrientationEventListener? = null
    private var thermalListener: PowerManager.OnThermalStatusChangedListener? = null
    private var active = false

    /** Clockwise rotation of the device from natural portrait, quantised to 0/90/180/270. */
    @Volatile var deviceRotation = 0
        private set

    private var gx = 0f
    private var gy = 9.8f
    private var gz = 0f
    private var lastLevel = 0L
    private var haveG = false

    private val accel = object : SensorEventListener {
        override fun onSensorChanged(e: SensorEvent) {
            if (!haveG) { gx = e.values[0]; gy = e.values[1]; gz = e.values[2]; haveG = true }
            val a = 0.35f
            gx += a * (e.values[0] - gx)
            gy += a * (e.values[1] - gy)
            gz += a * (e.values[2] - gz)
            val now = System.currentTimeMillis()
            if (now - lastLevel < 50) return
            lastLevel = now
            val roll = Math.toDegrees(atan2((-gx).toDouble(), gy.toDouble()))
            val pitch = Math.toDegrees(atan2(gz.toDouble(), hypot(gx.toDouble(), gy.toDouble())))
            emit(mapOf("type" to "level", "roll" to roll, "pitch" to pitch))
        }
        override fun onAccuracyChanged(s: Sensor?, accuracy: Int) {}
    }

    @Synchronized
    fun setActive(on: Boolean) {
        if (on == active) return
        active = on
        if (on) start() else stop()
    }

    private fun start() {
        val t = HandlerThread("still-sensors").also { it.start() }
        thread = t
        val h = Handler(t.looper)
        handler = h
        val mgr = ctx.getSystemService(Context.SENSOR_SERVICE) as SensorManager
        sm = mgr
        mgr.getDefaultSensor(Sensor.TYPE_ACCELEROMETER)?.let {
            mgr.registerListener(accel, it, 40_000, h)
        }
        orientationListener = object : OrientationEventListener(ctx) {
            override fun onOrientationChanged(o: Int) {
                if (o == ORIENTATION_UNKNOWN) return
                val q = ((o + 45) / 90 * 90) % 360
                if (q != deviceRotation) {
                    deviceRotation = q
                    emitOrientation()
                }
            }
        }.also { if (it.canDetectOrientation()) it.enable() }
        val pm = ctx.getSystemService(Context.POWER_SERVICE) as PowerManager
        thermalListener = PowerManager.OnThermalStatusChangedListener { s ->
            emit(mapOf("type" to "thermal", "state" to thermalName(s)))
        }.also { pm.addThermalStatusListener({ r -> h.post(r) }, it) }
        emitOrientation()
    }

    private fun emitOrientation() {
        emit(mapOf("type" to "orientation", "degrees" to (360 - deviceRotation) % 360))
    }

    private fun stop() {
        sm?.unregisterListener(accel)
        orientationListener?.disable()
        orientationListener = null
        thermalListener?.let {
            (ctx.getSystemService(Context.POWER_SERVICE) as PowerManager).removeThermalStatusListener(it)
        }
        thermalListener = null
        haveG = false
        thread?.quitSafely()
        thread = null
        handler = null
    }

    companion object {
        fun thermalName(status: Int): String = when (status) {
            PowerManager.THERMAL_STATUS_NONE, PowerManager.THERMAL_STATUS_LIGHT -> "nominal"
            PowerManager.THERMAL_STATUS_MODERATE -> "fair"
            PowerManager.THERMAL_STATUS_SEVERE -> "serious"
            else -> "critical"
        }
    }
}
