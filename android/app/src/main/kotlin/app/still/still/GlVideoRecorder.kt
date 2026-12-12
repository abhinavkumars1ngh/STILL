package app.still.still

import android.annotation.SuppressLint
import android.media.AudioFormat
import android.media.AudioRecord
import android.media.MediaCodec
import android.media.MediaCodecInfo
import android.media.MediaFormat
import android.media.MediaMuxer
import android.media.MediaRecorder
import android.util.Log
import android.view.Surface
import java.io.File
import java.util.concurrent.atomic.AtomicBoolean
import kotlin.math.abs
import kotlin.math.log10
import kotlin.math.max
import kotlin.math.min
import kotlin.math.sqrt

/**
 * Hardware MediaCodec + MediaMuxer GPU-graded MP4 video recorder with optional
 * synchronised AAC audio recording and real RMS audio level metering.
 *
 * GlPreviewRenderer draws the exact same OpenGL ES 3.0 3D LUT + vignette shader
 * into [inputSurface] so preview and exported video match frame-for-frame.
 */
class GlVideoRecorder(
    private val outPath: String,
    reqWidth: Int,
    reqHeight: Int,
    val fps: Int,
    codecName: String,
    private val enableAudio: Boolean,
    private val onAudioLevel: (Double, Double) -> Unit,
) {
    // Portrait upright dimensions (even pixel counts for MediaCodec)
    val width: Int = max(2, min(reqWidth, reqHeight) and 1.inv())
    val height: Int = max(2, max(reqWidth, reqHeight) and 1.inv())
    val codec: String = if (codecName.lowercase() == "hevc") "hevc" else "h264"

    private val mime = if (codec == "hevc") MediaFormat.MIMETYPE_VIDEO_HEVC else MediaFormat.MIMETYPE_VIDEO_AVC
    private val videoEncoder: MediaCodec
    val inputSurface: Surface
    private val muxer: MediaMuxer
    private val muxerLock = Any()

    private var videoTrackIndex = -1
    private var audioTrackIndex = -1
    private var muxerStarted = false
    private var videoFormatPending: MediaFormat? = null
    private var audioFormatPending: MediaFormat? = null

    private val running = AtomicBoolean(true)
    private var startPtsUs = -1L
    private var lastPtsUs = -1L
    @Volatile var droppedFrames = 0
    @Volatile var hasAudio = false

    private var audioThread: Thread? = null
    private var audioEncoder: MediaCodec? = null
    private var audioRecord: AudioRecord? = null

    private val videoBufInfo = MediaCodec.BufferInfo()

    init {
        File(outPath).delete()
        val bitrate = when {
            width * height >= 2160 * 3840 -> 28_000_000
            width * height >= 1080 * 1920 -> 14_000_000
            else -> 6_000_000
        }
        val fmt = MediaFormat.createVideoFormat(mime, width, height).apply {
            setInteger(MediaFormat.KEY_COLOR_FORMAT, MediaCodecInfo.CodecCapabilities.COLOR_FormatSurface)
            setInteger(MediaFormat.KEY_BIT_RATE, bitrate)
            setInteger(MediaFormat.KEY_FRAME_RATE, fps)
            setInteger(MediaFormat.KEY_I_FRAME_INTERVAL, 1)
        }
        videoEncoder = MediaCodec.createEncoderByType(mime).apply {
            configure(fmt, null, null, MediaCodec.CONFIGURE_FLAG_ENCODE)
        }
        inputSurface = videoEncoder.createInputSurface()
        videoEncoder.start()

        muxer = MediaMuxer(outPath, MediaMuxer.OutputFormat.MUXER_OUTPUT_MPEG_4)

        if (enableAudio) {
            startAudioPipeline()
        }
    }

    @SuppressLint("MissingPermission")
    private fun startAudioPipeline() {
        try {
            val sampleRate = 44100
            val channelConfig = AudioFormat.CHANNEL_IN_MONO
            val audioFmt = AudioFormat.ENCODING_PCM_16BIT
            val minBuf = AudioRecord.getMinBufferSize(sampleRate, channelConfig, audioFmt)
            if (minBuf <= 0) return

            val rec = AudioRecord(
                MediaRecorder.AudioSource.CAMCORDER,
                sampleRate,
                channelConfig,
                audioFmt,
                max(minBuf * 2, 4096),
            )
            if (rec.state != AudioRecord.STATE_INITIALIZED) {
                rec.release()
                return
            }

            val aFmt = MediaFormat.createAudioFormat(MediaFormat.MIMETYPE_AUDIO_AAC, sampleRate, 1).apply {
                setInteger(MediaFormat.KEY_AAC_PROFILE, MediaCodecInfo.CodecProfileLevel.AACObjectLC)
                setInteger(MediaFormat.KEY_BIT_RATE, 128_000)
                setInteger(MediaFormat.KEY_MAX_INPUT_SIZE, 16384)
            }
            val aEnc = MediaCodec.createEncoderByType(MediaFormat.MIMETYPE_AUDIO_AAC).apply {
                configure(aFmt, null, null, MediaCodec.CONFIGURE_FLAG_ENCODE)
                start()
            }
            rec.startRecording()
            audioRecord = rec
            audioEncoder = aEnc
            hasAudio = true

            audioThread = Thread({
                val pcm = ByteArray(2048)
                val info = MediaCodec.BufferInfo()
                var lastMeterMs = 0L
                val startNs = System.nanoTime()
                while (running.get()) {
                    val read = rec.read(pcm, 0, pcm.size)
                    if (read > 0) {
                        val nowMs = System.currentTimeMillis()
                        if (nowMs - lastMeterMs >= 120) {
                            lastMeterMs = nowMs
                            val (db, peak) = computeDb(pcm, read)
                            onAudioLevel(db, peak)
                        }
                        val inIdx = aEnc.dequeueInputBuffer(10_000)
                        if (inIdx >= 0) {
                            val inBuf = aEnc.getInputBuffer(inIdx)
                            inBuf?.clear()
                            inBuf?.put(pcm, 0, read)
                            val ptsUs = (System.nanoTime() - startNs) / 1000L
                            aEnc.queueInputBuffer(inIdx, 0, read, ptsUs, 0)
                        }
                    }
                    drainAudio(aEnc, info, false)
                }
                // Signal EOS to audio encoder
                val inIdx = aEnc.dequeueInputBuffer(10_000)
                if (inIdx >= 0) {
                    val ptsUs = (System.nanoTime() - startNs) / 1000L
                    aEnc.queueInputBuffer(inIdx, 0, 0, ptsUs, MediaCodec.BUFFER_FLAG_END_OF_STREAM)
                }
                drainAudio(aEnc, info, true)
            }, "still-audio-enc").also { it.start() }
        } catch (t: Throwable) {
            Log.w(TAG, "Audio pipeline unavailable; continuing video-only", t)
            hasAudio = false
        }
    }

    private fun computeDb(pcm: ByteArray, length: Int): Pair<Double, Double> {
        var sumSq = 0.0
        var peak = 0.0
        val count = length / 2
        for (i in 0 until count) {
            val lo = pcm[i * 2].toInt() and 0xFF
            val hi = pcm[i * 2 + 1].toInt()
            val sample = ((hi shl 8) or lo).toShort()
            val n = abs(sample.toDouble()) / 32768.0
            sumSq += n * n
            if (n > peak) peak = n
        }
        val rms = sqrt(sumSq / max(count, 1))
        val db = if (rms > 1e-6) max(-60.0, 20.0 * log10(rms)) else -60.0
        val peakDb = if (peak > 1e-6) max(-60.0, 20.0 * log10(peak)) else -60.0
        return db to peakDb
    }

    private fun maybeStartMuxerLocked() {
        if (muxerStarted) return
        val vFmt = videoFormatPending ?: return
        if (hasAudio && audioFormatPending == null) return
        videoTrackIndex = muxer.addTrack(vFmt)
        audioFormatPending?.let { audioTrackIndex = muxer.addTrack(it) }
        muxer.start()
        muxerStarted = true
    }

    private fun drainAudio(aEnc: MediaCodec, info: MediaCodec.BufferInfo, endOfStream: Boolean) {
        while (true) {
            val outIdx = aEnc.dequeueOutputBuffer(info, if (endOfStream) 10_000 else 0)
            when {
                outIdx == MediaCodec.INFO_TRY_AGAIN_LATER -> if (!endOfStream) break
                outIdx == MediaCodec.INFO_OUTPUT_FORMAT_CHANGED -> synchronized(muxerLock) {
                    audioFormatPending = aEnc.outputFormat
                    maybeStartMuxerLocked()
                }
                outIdx >= 0 -> {
                    val buf = aEnc.getOutputBuffer(outIdx)
                    if (buf != null && info.size > 0 && (info.flags and MediaCodec.BUFFER_FLAG_CODEC_CONFIG) == 0) {
                        synchronized(muxerLock) {
                            if (muxerStarted && audioTrackIndex >= 0) {
                                buf.position(info.offset)
                                buf.limit(info.offset + info.size)
                                muxer.writeSampleData(audioTrackIndex, buf, info)
                            }
                        }
                    }
                    aEnc.releaseOutputBuffer(outIdx, false)
                    if ((info.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM) != 0) break
                }
            }
        }
    }

    /** Called on the GL thread right after eglSwapBuffers on the encoder surface. */
    fun drainVideo(endOfStream: Boolean) {
        if (endOfStream) {
            try { videoEncoder.signalEndOfInputStream() } catch (_: Throwable) {}
        }
        while (true) {
            val outIdx = videoEncoder.dequeueOutputBuffer(videoBufInfo, if (endOfStream) 10_000 else 0)
            when {
                outIdx == MediaCodec.INFO_TRY_AGAIN_LATER -> if (!endOfStream) break
                outIdx == MediaCodec.INFO_OUTPUT_FORMAT_CHANGED -> synchronized(muxerLock) {
                    videoFormatPending = videoEncoder.outputFormat
                    maybeStartMuxerLocked()
                }
                outIdx >= 0 -> {
                    val buf = videoEncoder.getOutputBuffer(outIdx)
                    if (buf != null && videoBufInfo.size > 0 && (videoBufInfo.flags and MediaCodec.BUFFER_FLAG_CODEC_CONFIG) == 0) {
                        synchronized(muxerLock) {
                            if (muxerStarted && videoTrackIndex >= 0) {
                                if (startPtsUs < 0) startPtsUs = videoBufInfo.presentationTimeUs
                                lastPtsUs = videoBufInfo.presentationTimeUs
                                buf.position(videoBufInfo.offset)
                                buf.limit(videoBufInfo.offset + videoBufInfo.size)
                                muxer.writeSampleData(videoTrackIndex, buf, videoBufInfo)
                            }
                        }
                    }
                    videoEncoder.releaseOutputBuffer(outIdx, false)
                    if ((videoBufInfo.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM) != 0) break
                }
            }
        }
    }

    /** Finalises encoders and muxer, returning recording metadata. */
    fun stop(): Map<String, Any> {
        running.set(false)
        try { drainVideo(true) } catch (t: Throwable) { Log.w(TAG, "drainVideo EOS", t) }
        try { audioThread?.join(1500) } catch (_: Throwable) {}
        try { audioRecord?.stop(); audioRecord?.release() } catch (_: Throwable) {}
        try { audioEncoder?.stop(); audioEncoder?.release() } catch (_: Throwable) {}
        try { videoEncoder.stop(); videoEncoder.release() } catch (_: Throwable) {}
        try { inputSurface.release() } catch (_: Throwable) {}
        synchronized(muxerLock) {
            if (muxerStarted) {
                try { muxer.stop() } catch (t: Throwable) { Log.w(TAG, "muxer.stop", t) }
            }
            try { muxer.release() } catch (_: Throwable) {}
        }
        val f = File(outPath)
        val durMs = if (startPtsUs >= 0 && lastPtsUs >= startPtsUs) ((lastPtsUs - startPtsUs) / 1000L).toInt() else 0
        return mapOf(
            "path" to outPath,
            "durationMs" to durMs,
            "width" to width,
            "height" to height,
            "fps" to fps,
            "fileSizeBytes" to (if (f.exists()) f.length() else 0L),
            "droppedFrames" to droppedFrames,
            "hasAudio" to hasAudio,
            "codec" to codec,
        )
    }

    companion object {
        private const val TAG = "StillVideoRec"
    }
}
