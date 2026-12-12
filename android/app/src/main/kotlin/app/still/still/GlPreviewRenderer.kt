package app.still.still

import android.graphics.SurfaceTexture
import android.opengl.EGL14
import android.opengl.EGLConfig
import android.opengl.EGLContext
import android.opengl.EGLDisplay
import android.opengl.EGLExt
import android.opengl.EGLSurface
import android.opengl.GLES11Ext
import android.opengl.GLES30
import android.opengl.Matrix
import android.os.Handler
import android.os.HandlerThread
import android.util.Log
import android.view.Surface
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.nio.FloatBuffer
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit

/** Thread-safe holder of the current "look" so a renderer created later picks it up. */
class LutState {
    @Volatile var size = 0
    @Volatile var data: ByteArray? = null
    @Volatile var vignette = 0f
    @Volatile var feather = 0f
    @Volatile var enabled = true
}

/**
 * Camera (OES SurfaceTexture) -> 3D LUT + vignette -> Flutter texture, on a dedicated GL thread.
 *
 * Output is rotated so that it is upright for a portrait-held device. Front cameras are mirrored.
 * Matrix: texMatrix = ST * T(.5) * Rz(sensorOrientation) * [flipX if mirror] * T(-.5), applied to the
 * upright output coordinate (origin bottom-left) to get the sensor-native sample coordinate.
 */
class GlPreviewRenderer(
    private val output: SurfaceTexture,
    private val outWidth: Int,
    private val outHeight: Int,
    private val camWidth: Int,
    private val camHeight: Int,
    private val sensorOrientation: Int,
    private val mirror: Boolean,
    private val lut: LutState,
) {
    private val thread = HandlerThread("still-gl").also { it.start() }
    private val handler = Handler(thread.looper)

    private var eglDisplay: EGLDisplay = EGL14.EGL_NO_DISPLAY
    private var eglConfig: EGLConfig? = null
    private var eglContext: EGLContext = EGL14.EGL_NO_CONTEXT
    private var eglSurface: EGLSurface = EGL14.EGL_NO_SURFACE
    private var outSurface: Surface? = null

    private var encEglSurface: EGLSurface = EGL14.EGL_NO_SURFACE
    @Volatile private var activeRecorder: GlVideoRecorder? = null
    private var encStartNs: Long = -1L

    private var program = 0
    private var oesTex = 0
    private var lutTex = 0
    private var camTexture: SurfaceTexture? = null
    private var cameraSurfaceInternal: Surface? = null
    private var uTexMatrix = 0
    private var uLutSize = 0
    private var uVig = 0
    private var uFeather = 0
    private var uLutOn = 0
    private var lutUploadedSize = 0
    private var lutVersionApplied: ByteArray? = null
    private var released = false

    private val stMatrix = FloatArray(16)
    private val texMatrix = FloatArray(16)
    private val tmp = FloatArray(16)
    private val quad: FloatBuffer = ByteBuffer.allocateDirect(8 * 4).order(ByteOrder.nativeOrder())
        .asFloatBuffer().apply { put(floatArrayOf(-1f, -1f, 1f, -1f, -1f, 1f, 1f, 1f)); position(0) }

    @Volatile private var initError: Throwable? = null

    /** Surface to hand to Camera2 as the preview target. Blocks until the GL thread is ready. */
    fun start(): Surface {
        val latch = CountDownLatch(1)
        handler.post {
            try {
                setupEgl()
                setupGl()
            } catch (t: Throwable) {
                Log.e(TAG, "GL init failed", t)
                initError = t
            }
            latch.countDown()
        }
        if (!latch.await(5, TimeUnit.SECONDS)) throw CamError("unsupported", "GL initialisation timed out")
        initError?.let {
            release()
            throw CamError("unsupported", "OpenGL ES 3 preview unavailable: ${it.message}")
        }
        return cameraSurfaceInternal!!
    }

    fun setLutDirty() {
        handler.post { if (!released) applyLut() }
    }

    /** Attaches a GPU-graded MediaCodec input surface onto the live GL thread. */
    fun startRecording(recorder: GlVideoRecorder) {
        val latch = CountDownLatch(1)
        var err: Throwable? = null
        handler.post {
            try {
                if (!released && eglDisplay != EGL14.EGL_NO_DISPLAY && eglConfig != null) {
                    if (encEglSurface != EGL14.EGL_NO_SURFACE) {
                        EGL14.eglDestroySurface(eglDisplay, encEglSurface)
                        encEglSurface = EGL14.EGL_NO_SURFACE
                    }
                    encEglSurface = EGL14.eglCreateWindowSurface(
                        eglDisplay, eglConfig, recorder.inputSurface, intArrayOf(EGL14.EGL_NONE), 0
                    )
                    check(encEglSurface != EGL14.EGL_NO_SURFACE) { "eglCreateWindowSurface(enc) failed" }
                    encStartNs = -1L
                    activeRecorder = recorder
                }
            } catch (t: Throwable) {
                err = t
            }
            latch.countDown()
        }
        latch.await(3, TimeUnit.SECONDS)
        err?.let { throw CamError("video_init_failed", it.message ?: "GL video attach failed") }
    }

    /** Detaches the encoder surface and finalises the MP4 on the GL thread. */
    fun stopRecording(): Map<String, Any>? {
        var result: Map<String, Any>? = null
        val latch = CountDownLatch(1)
        handler.post {
            val rec = activeRecorder
            activeRecorder = null
            if (encEglSurface != EGL14.EGL_NO_SURFACE && eglDisplay != EGL14.EGL_NO_DISPLAY) {
                EGL14.eglMakeCurrent(eglDisplay, eglSurface, eglSurface, eglContext)
                EGL14.eglDestroySurface(eglDisplay, encEglSurface)
                encEglSurface = EGL14.EGL_NO_SURFACE
            }
            if (rec != null) {
                result = rec.stop()
            }
            latch.countDown()
        }
        latch.await(5, TimeUnit.SECONDS)
        return result
    }

    fun release() {
        if (released) return
        released = true
        val latch = CountDownLatch(1)
        handler.post {
            try {
                camTexture?.setOnFrameAvailableListener(null)
                cameraSurfaceInternal?.release()
                camTexture?.release()
                if (eglDisplay != EGL14.EGL_NO_DISPLAY) {
                    EGL14.eglMakeCurrent(eglDisplay, EGL14.EGL_NO_SURFACE, EGL14.EGL_NO_SURFACE, EGL14.EGL_NO_CONTEXT)
                    if (encEglSurface != EGL14.EGL_NO_SURFACE) EGL14.eglDestroySurface(eglDisplay, encEglSurface)
                    if (eglSurface != EGL14.EGL_NO_SURFACE) EGL14.eglDestroySurface(eglDisplay, eglSurface)
                    if (eglContext != EGL14.EGL_NO_CONTEXT) EGL14.eglDestroyContext(eglDisplay, eglContext)
                    EGL14.eglTerminate(eglDisplay)
                }
                activeRecorder?.stop()
                activeRecorder = null
                outSurface?.release()
            } catch (t: Throwable) {
                Log.w(TAG, "release", t)
            }
            eglDisplay = EGL14.EGL_NO_DISPLAY
            eglContext = EGL14.EGL_NO_CONTEXT
            eglSurface = EGL14.EGL_NO_SURFACE
            latch.countDown()
        }
        latch.await(2, TimeUnit.SECONDS)
        thread.quitSafely()
    }

    private fun setupEgl() {
        eglDisplay = EGL14.eglGetDisplay(EGL14.EGL_DEFAULT_DISPLAY)
        check(eglDisplay != EGL14.EGL_NO_DISPLAY) { "no EGL display" }
        val ver = IntArray(2)
        check(EGL14.eglInitialize(eglDisplay, ver, 0, ver, 1)) { "eglInitialize" }
        val attribs = intArrayOf(
            EGL14.EGL_RED_SIZE, 8, EGL14.EGL_GREEN_SIZE, 8, EGL14.EGL_BLUE_SIZE, 8, EGL14.EGL_ALPHA_SIZE, 8,
            EGL14.EGL_RENDERABLE_TYPE, EGLExt.EGL_OPENGL_ES3_BIT_KHR,
            EGL14.EGL_SURFACE_TYPE, EGL14.EGL_WINDOW_BIT,
            0x3142, 1, // EGL_RECORDABLE_ANDROID
            EGL14.EGL_NONE,
        )
        val configs = arrayOfNulls<EGLConfig>(1)
        val num = IntArray(1)
        check(EGL14.eglChooseConfig(eglDisplay, attribs, 0, configs, 0, 1, num, 0) && num[0] > 0) { "no ES3 EGL config" }
        eglConfig = configs[0]
        val ctxAttribs = intArrayOf(EGL14.EGL_CONTEXT_CLIENT_VERSION, 3, EGL14.EGL_NONE)
        eglContext = EGL14.eglCreateContext(eglDisplay, configs[0], EGL14.EGL_NO_CONTEXT, ctxAttribs, 0)
        check(eglContext != EGL14.EGL_NO_CONTEXT) { "eglCreateContext" }
        output.setDefaultBufferSize(outWidth, outHeight)
        outSurface = Surface(output)
        eglSurface = EGL14.eglCreateWindowSurface(eglDisplay, configs[0], outSurface, intArrayOf(EGL14.EGL_NONE), 0)
        check(eglSurface != EGL14.EGL_NO_SURFACE) { "eglCreateWindowSurface" }
        check(EGL14.eglMakeCurrent(eglDisplay, eglSurface, eglSurface, eglContext)) { "eglMakeCurrent" }
        EGL14.eglSwapInterval(eglDisplay, 0)
    }

    private fun setupGl() {
        val ext = GLES30.glGetString(GLES30.GL_EXTENSIONS) ?: ""
        check(ext.contains("GL_OES_EGL_image_external_essl3")) { "GL_OES_EGL_image_external_essl3 missing" }
        program = buildProgram(VERTEX, FRAGMENT)
        uTexMatrix = GLES30.glGetUniformLocation(program, "uTexMatrix")
        uLutSize = GLES30.glGetUniformLocation(program, "uLutSize")
        uVig = GLES30.glGetUniformLocation(program, "uVig")
        uFeather = GLES30.glGetUniformLocation(program, "uFeather")
        uLutOn = GLES30.glGetUniformLocation(program, "uLutOn")
        GLES30.glUseProgram(program)
        GLES30.glUniform1i(GLES30.glGetUniformLocation(program, "uCam"), 0)
        GLES30.glUniform1i(GLES30.glGetUniformLocation(program, "uLut"), 1)

        val t = IntArray(2)
        GLES30.glGenTextures(2, t, 0)
        oesTex = t[0]
        lutTex = t[1]
        GLES30.glActiveTexture(GLES30.GL_TEXTURE0)
        GLES30.glBindTexture(GLES11Ext.GL_TEXTURE_EXTERNAL_OES, oesTex)
        GLES30.glTexParameteri(GLES11Ext.GL_TEXTURE_EXTERNAL_OES, GLES30.GL_TEXTURE_MIN_FILTER, GLES30.GL_LINEAR)
        GLES30.glTexParameteri(GLES11Ext.GL_TEXTURE_EXTERNAL_OES, GLES30.GL_TEXTURE_MAG_FILTER, GLES30.GL_LINEAR)
        GLES30.glTexParameteri(GLES11Ext.GL_TEXTURE_EXTERNAL_OES, GLES30.GL_TEXTURE_WRAP_S, GLES30.GL_CLAMP_TO_EDGE)
        GLES30.glTexParameteri(GLES11Ext.GL_TEXTURE_EXTERNAL_OES, GLES30.GL_TEXTURE_WRAP_T, GLES30.GL_CLAMP_TO_EDGE)

        GLES30.glActiveTexture(GLES30.GL_TEXTURE1)
        GLES30.glBindTexture(GLES30.GL_TEXTURE_3D, lutTex)
        GLES30.glTexParameteri(GLES30.GL_TEXTURE_3D, GLES30.GL_TEXTURE_MIN_FILTER, GLES30.GL_LINEAR)
        GLES30.glTexParameteri(GLES30.GL_TEXTURE_3D, GLES30.GL_TEXTURE_MAG_FILTER, GLES30.GL_LINEAR)
        GLES30.glTexParameteri(GLES30.GL_TEXTURE_3D, GLES30.GL_TEXTURE_WRAP_S, GLES30.GL_CLAMP_TO_EDGE)
        GLES30.glTexParameteri(GLES30.GL_TEXTURE_3D, GLES30.GL_TEXTURE_WRAP_T, GLES30.GL_CLAMP_TO_EDGE)
        GLES30.glTexParameteri(GLES30.GL_TEXTURE_3D, GLES30.GL_TEXTURE_WRAP_R, GLES30.GL_CLAMP_TO_EDGE)

        buildTexMatrixBase()

        val st = SurfaceTexture(oesTex)
        st.setDefaultBufferSize(camWidth, camHeight)
        st.setOnFrameAvailableListener({ drawFrame() }, handler)
        camTexture = st
        cameraSurfaceInternal = Surface(st)
        applyLut()
    }

    /** rot * mirror about centre; the SurfaceTexture matrix is multiplied in per frame. */
    private val baseRotated = FloatArray(16)
    private val baseMirrorOnly = FloatArray(16)
    private var loggedMatrix = false

    private fun buildTexMatrixBase() {
        Matrix.setIdentityM(baseRotated, 0)
        Matrix.translateM(baseRotated, 0, 0.5f, 0.5f, 0f)
        Matrix.rotateM(baseRotated, 0, sensorOrientation.toFloat(), 0f, 0f, 1f)
        if (mirror) Matrix.scaleM(baseRotated, 0, -1f, 1f, 1f)
        Matrix.translateM(baseRotated, 0, -0.5f, -0.5f, 0f)

        Matrix.setIdentityM(baseMirrorOnly, 0)
        if (mirror) {
            Matrix.translateM(baseMirrorOnly, 0, 0.5f, 0.5f, 0f)
            Matrix.scaleM(baseMirrorOnly, 0, -1f, 1f, 1f)
            Matrix.translateM(baseMirrorOnly, 0, -0.5f, -0.5f, 0f)
        }
    }

    private fun applyLut() {
        val data = lut.data
        val size = lut.size
        if (data == null || size < 2 || data.size < size * size * size * 4) {
            lutUploadedSize = 0
            lutVersionApplied = null
            return
        }
        if (data === lutVersionApplied && size == lutUploadedSize) return
        val buf = ByteBuffer.allocateDirect(size * size * size * 4)
        buf.put(data, 0, size * size * size * 4)
        buf.position(0)
        GLES30.glActiveTexture(GLES30.GL_TEXTURE1)
        GLES30.glBindTexture(GLES30.GL_TEXTURE_3D, lutTex)
        GLES30.glPixelStorei(GLES30.GL_UNPACK_ALIGNMENT, 1)
        // x = r, y = g, z = b  -> index = r + g*size + b*size^2
        GLES30.glTexImage3D(
            GLES30.GL_TEXTURE_3D, 0, GLES30.GL_RGBA8, size, size, size, 0,
            GLES30.GL_RGBA, GLES30.GL_UNSIGNED_BYTE, buf,
        )
        lutUploadedSize = size
        lutVersionApplied = data
    }

    private fun drawFrame() {
        if (released) return
        val st = camTexture ?: return
        try {
            st.updateTexImage()
        } catch (t: Throwable) {
            return
        }
        applyLut()
        st.getTransformMatrix(stMatrix)
        // Some Android Camera2 HALs (e.g. Samsung Galaxy S21) already bake the
        // 90°/270° sensor rotation into SurfaceTexture's transform matrix
        // (off-diagonal |m[1]| > |m[0]|). Avoid rotating a second time.
        val stAlreadyRotated = kotlin.math.abs(stMatrix[1]) > kotlin.math.abs(stMatrix[0])
        if (!loggedMatrix) {
            loggedMatrix = true
            Log.d(
                TAG,
                "sensorOrientation=$sensorOrientation mirror=$mirror stAlreadyRotated=$stAlreadyRotated " +
                    "st=[${stMatrix[0]}, ${stMatrix[1]}, ${stMatrix[4]}, ${stMatrix[5]}]"
            )
        }
        val activeBase = if (stAlreadyRotated && sensorOrientation % 180 == 90) {
            baseMirrorOnly
        } else {
            baseRotated
        }
        Matrix.multiplyMM(texMatrix, 0, stMatrix, 0, activeBase, 0)

        GLES30.glViewport(0, 0, outWidth, outHeight)
        GLES30.glUseProgram(program)
        GLES30.glActiveTexture(GLES30.GL_TEXTURE0)
        GLES30.glBindTexture(GLES11Ext.GL_TEXTURE_EXTERNAL_OES, oesTex)
        GLES30.glActiveTexture(GLES30.GL_TEXTURE1)
        GLES30.glBindTexture(GLES30.GL_TEXTURE_3D, lutTex)
        GLES30.glUniformMatrix4fv(uTexMatrix, 1, false, texMatrix, 0)
        val on = lut.enabled
        GLES30.glUniform1i(uLutOn, if (on && lutUploadedSize > 0) 1 else 0)
        GLES30.glUniform1f(uLutSize, lutUploadedSize.toFloat())
        GLES30.glUniform1f(uVig, if (on) lut.vignette else 0f)
        GLES30.glUniform1f(uFeather, lut.feather)
        GLES30.glEnableVertexAttribArray(0)
        GLES30.glVertexAttribPointer(0, 2, GLES30.GL_FLOAT, false, 8, quad)
        GLES30.glDrawArrays(GLES30.GL_TRIANGLE_STRIP, 0, 4)
        EGL14.eglSwapBuffers(eglDisplay, eglSurface)

        // If GPU-graded video recording is active, render the exact same LUT shader to the encoder surface
        val rec = activeRecorder
        if (rec != null && encEglSurface != EGL14.EGL_NO_SURFACE) {
            if (EGL14.eglMakeCurrent(eglDisplay, encEglSurface, encEglSurface, eglContext)) {
                GLES30.glViewport(0, 0, rec.width, rec.height)
                GLES30.glDrawArrays(GLES30.GL_TRIANGLE_STRIP, 0, 4)
                val nowNs = System.nanoTime()
                if (encStartNs < 0L) encStartNs = nowNs
                EGLExt.eglPresentationTimeANDROID(eglDisplay, encEglSurface, nowNs - encStartNs)
                EGL14.eglSwapBuffers(eglDisplay, encEglSurface)
                rec.drainVideo(false)
                EGL14.eglMakeCurrent(eglDisplay, eglSurface, eglSurface, eglContext)
            }
        }
    }

    private fun buildProgram(vs: String, fs: String): Int {
        val v = compile(GLES30.GL_VERTEX_SHADER, vs)
        val f = compile(GLES30.GL_FRAGMENT_SHADER, fs)
        val p = GLES30.glCreateProgram()
        GLES30.glAttachShader(p, v)
        GLES30.glAttachShader(p, f)
        GLES30.glLinkProgram(p)
        val ok = IntArray(1)
        GLES30.glGetProgramiv(p, GLES30.GL_LINK_STATUS, ok, 0)
        check(ok[0] == GLES30.GL_TRUE) { "link: " + GLES30.glGetProgramInfoLog(p) }
        return p
    }

    private fun compile(type: Int, src: String): Int {
        val s = GLES30.glCreateShader(type)
        GLES30.glShaderSource(s, src)
        GLES30.glCompileShader(s)
        val ok = IntArray(1)
        GLES30.glGetShaderiv(s, GLES30.GL_COMPILE_STATUS, ok, 0)
        check(ok[0] == GLES30.GL_TRUE) { "shader: " + GLES30.glGetShaderInfoLog(s) }
        return s
    }

    companion object {
        private const val TAG = "StillGl"

        private const val VERTEX = """#version 300 es
layout(location = 0) in vec2 aPos;
uniform mat4 uTexMatrix;
out vec2 vTex;
out vec2 vQ;
void main() {
  vQ = aPos * 0.5 + 0.5;
  vTex = (uTexMatrix * vec4(vQ, 0.0, 1.0)).xy;
  gl_Position = vec4(aPos, 0.0, 1.0);
}
"""

        // Vignette per docs/NATIVE_CONTRACT.md: x,y in [-1,1]; r = |(x,y)|/sqrt(2); edge0 = 0.9*(1-feather);
        // s = smoothstep; gain = 1 - vignette*s, applied AFTER the LUT. LUT coord = (v*(size-1)+0.5)/size.
        private const val FRAGMENT = """#version 300 es
#extension GL_OES_EGL_image_external_essl3 : require
precision highp float;
precision highp sampler3D;
uniform samplerExternalOES uCam;
uniform sampler3D uLut;
uniform float uLutSize;
uniform float uVig;
uniform float uFeather;
uniform int uLutOn;
in vec2 vTex;
in vec2 vQ;
out vec4 outColor;
void main() {
  vec3 c = clamp(texture(uCam, vTex).rgb, 0.0, 1.0);
  if (uLutOn == 1) {
    vec3 t = (c * (uLutSize - 1.0) + 0.5) / uLutSize;
    c = texture(uLut, t).rgb;
  }
  if (uVig > 0.0) {
    vec2 p = (vQ - 0.5) * 2.0;
    float r = length(p) / sqrt(2.0);
    float edge0 = 0.9 * (1.0 - uFeather);
    float t = clamp((r - edge0) / (1.0 - edge0), 0.0, 1.0);
    float s = t * t * (3.0 - 2.0 * t);
    c *= 1.0 - uVig * s;
  }
  outColor = vec4(c, 1.0);
}
"""
    }
}
