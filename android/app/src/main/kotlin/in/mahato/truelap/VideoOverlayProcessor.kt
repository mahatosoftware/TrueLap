package `in`.mahato.truelap

import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.RectF
import android.graphics.SurfaceTexture
import android.graphics.Typeface
import android.media.MediaCodec
import android.media.MediaCodecInfo
import android.media.MediaExtractor
import android.media.MediaFormat
import android.media.MediaMetadataRetriever
import android.media.MediaMuxer
import android.opengl.EGL14
import android.opengl.EGLConfig
import android.opengl.EGLContext
import android.opengl.EGLDisplay
import android.opengl.EGLExt
import android.opengl.EGLSurface
import android.opengl.GLES11Ext
import android.opengl.GLES20
import android.opengl.GLUtils
import android.opengl.Matrix
import android.view.Surface
import java.io.File
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.nio.FloatBuffer
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import java.util.TimeZone
import kotlin.math.max
import kotlin.math.roundToInt

/**
 * Hardware-accelerated MP4 video processor that composites a per-frame
 * PTS-synchronized timestamp HUD directly into the encoded video frames
 * while preserving original resolution, aspect ratio, and audio track.
 */
object VideoOverlayProcessor {

    data class Params(
        val inputPath: String,
        val outputPath: String,
        val burnTimestamp: Boolean,
        val burnFinishLine: Boolean,
        val finishLineX: Double,
        val position: String,
        val formatPreset: String,
        val fontSize: Double,
        val textColorArgb: Int,
        val backgroundOpacity: Double,
        val tournamentName: String,
        val matchId: String,
        val cameraLabel: String,
        val recordingStartEpochMillis: Long,
        val utcOffsetMillis: Int,
        val matchElapsedAtStartMillis: Long
    )

    fun process(params: Params): Map<String, Any> {
        val inputFile = File(params.inputPath)
        if (!inputFile.exists()) {
            return mapOf(
                "burned" to false,
                "outputPath" to params.inputPath,
                "errorMessage" to "Input video does not exist"
            )
        }

        val retriever = MediaMetadataRetriever()
        var rotationDegrees = 0
        var sourceFps = 30.0
        try {
            retriever.setDataSource(params.inputPath)
            rotationDegrees = retriever.extractMetadata(
                MediaMetadataRetriever.METADATA_KEY_VIDEO_ROTATION
            )?.toIntOrNull() ?: 0
        } catch (_: Exception) {
        } finally {
            try {
                retriever.release()
            } catch (_: Exception) {
            }
        }

        val videoExtractor = MediaExtractor()
        val audioExtractor = MediaExtractor()
        var decoder: MediaCodec? = null
        var encoder: MediaCodec? = null
        var muxer: MediaMuxer? = null
        var eglHelper: EglCompositor? = null

        try {
            videoExtractor.setDataSource(params.inputPath)
            var videoTrackIndex = -1
            var videoFormat: MediaFormat? = null
            for (i in 0 until videoExtractor.trackCount) {
                val fmt = videoExtractor.getTrackFormat(i)
                val mime = fmt.getString(MediaFormat.KEY_MIME) ?: ""
                if (mime.startsWith("video/")) {
                    videoTrackIndex = i
                    videoFormat = fmt
                    break
                }
            }
            if (videoTrackIndex < 0 || videoFormat == null) {
                return mapOf(
                    "burned" to false,
                    "outputPath" to params.inputPath,
                    "errorMessage" to "No video track found"
                )
            }
            videoExtractor.selectTrack(videoTrackIndex)

            val rawWidth = videoFormat.getInteger(MediaFormat.KEY_WIDTH)
            val rawHeight = videoFormat.getInteger(MediaFormat.KEY_HEIGHT)
            if (videoFormat.containsKey(MediaFormat.KEY_FRAME_RATE)) {
                sourceFps = videoFormat.getInteger(MediaFormat.KEY_FRAME_RATE).toDouble().coerceAtLeast(1.0)
            }
            val sourceBitrate = if (videoFormat.containsKey(MediaFormat.KEY_BIT_RATE)) {
                videoFormat.getInteger(MediaFormat.KEY_BIT_RATE)
            } else {
                (rawWidth * rawHeight * 4).coerceIn(2_000_000, 20_000_000)
            }

            // Output upright display dimensions so text & video align in both portrait & landscape
            val swapDims = rotationDegrees == 90 || rotationDegrees == 270
            val outWidth = if (swapDims) rawHeight else rawWidth
            val outHeight = if (swapDims) rawWidth else rawHeight

            val outFormat = MediaFormat.createVideoFormat(MediaFormat.MIMETYPE_VIDEO_AVC, outWidth, outHeight).apply {
                setInteger(MediaFormat.KEY_COLOR_FORMAT, MediaCodecInfo.CodecCapabilities.COLOR_FormatSurface)
                setInteger(MediaFormat.KEY_BIT_RATE, sourceBitrate)
                setInteger(MediaFormat.KEY_FRAME_RATE, sourceFps.roundToInt())
                setInteger(MediaFormat.KEY_I_FRAME_INTERVAL, 1)
            }

            encoder = MediaCodec.createEncoderByType(MediaFormat.MIMETYPE_VIDEO_AVC)
            encoder.configure(outFormat, null, null, MediaCodec.CONFIGURE_FLAG_ENCODE)
            val encoderSurface = encoder.createInputSurface()
            encoder.start()

            eglHelper = EglCompositor(encoderSurface, outWidth, outHeight, params)
            val decoderSurface = Surface(eglHelper.surfaceTexture)

            val inputMime = videoFormat.getString(MediaFormat.KEY_MIME) ?: MediaFormat.MIMETYPE_VIDEO_AVC
            decoder = MediaCodec.createDecoderByType(inputMime)
            decoder.configure(videoFormat, decoderSurface, null, 0)
            decoder.start()

            // Check optional audio track
            audioExtractor.setDataSource(params.inputPath)
            var audioTrackIndex = -1
            var audioFormat: MediaFormat? = null
            for (i in 0 until audioExtractor.trackCount) {
                val fmt = audioExtractor.getTrackFormat(i)
                val mime = fmt.getString(MediaFormat.KEY_MIME) ?: ""
                if (mime.startsWith("audio/")) {
                    audioTrackIndex = i
                    audioFormat = fmt
                    break
                }
            }
            if (audioTrackIndex >= 0) {
                audioExtractor.selectTrack(audioTrackIndex)
            }

            muxer = MediaMuxer(params.outputPath, MediaMuxer.OutputFormat.MUXER_OUTPUT_MPEG_4)
            var muxerVideoTrack = -1
            var muxerAudioTrack = -1
            var muxerStarted = false

            val decInfo = MediaCodec.BufferInfo()
            val encInfo = MediaCodec.BufferInfo()
            var inputDone = false
            var decoderDone = false
            var encoderDone = false
            var frameCount = 0
            var droppedFrames = 0
            var lastPtsUs = -1L
            var firstPtsUs = -1L
            val expectedFrameUs = (1_000_000.0 / sourceFps).toLong()

            while (!encoderDone) {
                if (!inputDone) {
                    val inIdx = decoder.dequeueInputBuffer(10_000)
                    if (inIdx >= 0) {
                        val buf = decoder.getInputBuffer(inIdx)!!
                        val sampleSize = videoExtractor.readSampleData(buf, 0)
                        if (sampleSize < 0) {
                            decoder.queueInputBuffer(inIdx, 0, 0, 0L, MediaCodec.BUFFER_FLAG_END_OF_STREAM)
                            inputDone = true
                        } else {
                            val pts = videoExtractor.sampleTime
                            decoder.queueInputBuffer(inIdx, 0, sampleSize, pts, 0)
                            videoExtractor.advance()
                        }
                    }
                }

                if (!decoderDone) {
                    val outIdx = decoder.dequeueOutputBuffer(decInfo, 10_000)
                    if (outIdx >= 0) {
                        val doRender = decInfo.size > 0
                        decoder.releaseOutputBuffer(outIdx, doRender)
                        if (doRender) {
                            if (firstPtsUs < 0) firstPtsUs = decInfo.presentationTimeUs
                            val relPtsUs = (decInfo.presentationTimeUs - firstPtsUs).coerceAtLeast(0L)
                            if (lastPtsUs >= 0) {
                                val delta = relPtsUs - lastPtsUs
                                if (delta > (expectedFrameUs * 1.65).toLong()) {
                                    droppedFrames += ((delta / expectedFrameUs) - 1).toInt().coerceAtLeast(0)
                                }
                            }
                            lastPtsUs = relPtsUs
                            frameCount++

                            eglHelper.awaitNewImage()
                            eglHelper.drawFrame(
                                ptsMillis = relPtsUs / 1000L,
                                frameNumber = frameCount,
                                presentationTimeNs = decInfo.presentationTimeUs * 1000L
                            )
                        }
                        if ((decInfo.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM) != 0) {
                            decoderDone = true
                            encoder.signalEndOfInputStream()
                        }
                    }
                }

                while (true) {
                    val encIdx = encoder.dequeueOutputBuffer(encInfo, 5_000)
                    if (encIdx == MediaCodec.INFO_TRY_AGAIN_LATER) {
                        break
                    } else if (encIdx == MediaCodec.INFO_OUTPUT_FORMAT_CHANGED) {
                        if (!muxerStarted) {
                            muxerVideoTrack = muxer.addTrack(encoder.outputFormat)
                            if (audioTrackIndex >= 0 && audioFormat != null) {
                                muxerAudioTrack = muxer.addTrack(audioFormat)
                            }
                            muxer.start()
                            muxerStarted = true
                        }
                    } else if (encIdx >= 0) {
                        val encodedBuf = encoder.getOutputBuffer(encIdx)!!
                        if ((encInfo.flags and MediaCodec.BUFFER_FLAG_CODEC_CONFIG) == 0 && encInfo.size > 0 && muxerStarted) {
                            encodedBuf.position(encInfo.offset)
                            encodedBuf.limit(encInfo.offset + encInfo.size)
                            muxer.writeSampleData(muxerVideoTrack, encodedBuf, encInfo)
                        }
                        encoder.releaseOutputBuffer(encIdx, false)
                        if ((encInfo.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM) != 0) {
                            encoderDone = true
                            break
                        }
                    }
                }
            }

            // Copy audio track directly without re-encoding
            if (muxerStarted && muxerAudioTrack >= 0) {
                val audioBuf = ByteBuffer.allocate(256 * 1024)
                val audioInfo = MediaCodec.BufferInfo()
                while (true) {
                    val sampleSize = audioExtractor.readSampleData(audioBuf, 0)
                    if (sampleSize < 0) break
                    audioInfo.offset = 0
                    audioInfo.size = sampleSize
                    audioInfo.presentationTimeUs = audioExtractor.sampleTime
                    audioInfo.flags = audioExtractor.sampleFlags
                    muxer.writeSampleData(muxerAudioTrack, audioBuf, audioInfo)
                    audioExtractor.advance()
                }
            }

            val totalDurationMs = if (lastPtsUs > 0) (lastPtsUs / 1000L).toInt() else 0
            val estimatedFps = if (totalDurationMs > 0) (frameCount * 1000.0 / totalDurationMs) else sourceFps

            return mapOf(
                "burned" to true,
                "outputPath" to params.outputPath,
                "frameCount" to frameCount,
                "droppedFrames" to droppedFrames,
                "estimatedFps" to estimatedFps,
                "width" to outWidth,
                "height" to outHeight,
                "durationMillis" to totalDurationMs
            )
        } catch (e: Exception) {
            return mapOf(
                "burned" to false,
                "outputPath" to params.inputPath,
                "errorMessage" to (e.message ?: e.toString())
            )
        } finally {
            try { decoder?.stop(); decoder?.release() } catch (_: Exception) {}
            try { encoder?.stop(); encoder?.release() } catch (_: Exception) {}
            try { muxer?.stop(); muxer?.release() } catch (_: Exception) {}
            try { videoExtractor.release() } catch (_: Exception) {}
            try { audioExtractor.release() } catch (_: Exception) {}
            try { eglHelper?.release() } catch (_: Exception) {}
        }
    }

    private class EglCompositor(
        private val outputSurface: Surface,
        private val width: Int,
        private val height: Int,
        private val params: Params
    ) : SurfaceTexture.OnFrameAvailableListener {

        private var eglDisplay: EGLDisplay = EGL14.EGL_NO_DISPLAY
        private var eglContext: EGLContext = EGL14.EGL_NO_CONTEXT
        private var eglSurface: EGLSurface = EGL14.EGL_NO_SURFACE

        private var videoProgram = 0
        private var overlayProgram = 0
        private var videoTexId = 0
        private var overlayTexId = 0

        val surfaceTexture: SurfaceTexture
        private val frameSyncObject = Object()
        private var frameAvailable = false

        private val quadVertices: FloatBuffer
        private val stMatrix = FloatArray(16)
        private val identityMatrix = FloatArray(16)

        private val dateFmt = SimpleDateFormat("yyyy-MM-dd HH:mm:ss.SSS", Locale.US).apply {
            val tz = TimeZone.getDefault()
            tz.rawOffset = params.utcOffsetMillis
            timeZone = tz
        }

        private val textPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = params.textColorArgb
            typeface = Typeface.MONOSPACE
            isFakeBoldText = true
            val scale = max(1.0f, width / 720.0f)
            textSize = (params.fontSize * scale).toFloat()
        }

        private val bgPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            val alpha = (params.backgroundOpacity.coerceIn(0.1, 0.95) * 255).toInt()
            color = Color.argb(alpha, 10, 15, 28)
        }

        private val borderPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = Color.argb(140, 56, 189, 248)
            style = Paint.Style.STROKE
            strokeWidth = max(1.5f, width / 640.0f)
        }

        init {
            Matrix.setIdentityM(identityMatrix, 0)
            val coords = floatArrayOf(
                -1f, -1f, 0f, 0f,
                 1f, -1f, 1f, 0f,
                -1f,  1f, 0f, 1f,
                 1f,  1f, 1f, 1f
            )
            quadVertices = ByteBuffer.allocateDirect(coords.size * 4)
                .order(ByteOrder.nativeOrder())
                .asFloatBuffer()
                .apply { put(coords); position(0) }

            initEgl()
            initShadersAndTextures()
            surfaceTexture = SurfaceTexture(videoTexId)
            surfaceTexture.setOnFrameAvailableListener(this)
        }

        private fun initEgl() {
            eglDisplay = EGL14.eglGetDisplay(EGL14.EGL_DEFAULT_DISPLAY)
            val version = IntArray(2)
            EGL14.eglInitialize(eglDisplay, version, 0, version, 1)

            val attribList = intArrayOf(
                EGL14.EGL_RED_SIZE, 8,
                EGL14.EGL_GREEN_SIZE, 8,
                EGL14.EGL_BLUE_SIZE, 8,
                EGL14.EGL_ALPHA_SIZE, 8,
                EGL14.EGL_RENDERABLE_TYPE, EGL14.EGL_OPENGL_ES2_BIT,
                0x3142, 1, // EGL_RECORDABLE_ANDROID
                EGL14.EGL_NONE
            )
            val configs = arrayOfNulls<EGLConfig>(1)
            val numConfigs = IntArray(1)
            EGL14.eglChooseConfig(eglDisplay, attribList, 0, configs, 0, 1, numConfigs, 0)

            val ctxAttribs = intArrayOf(EGL14.EGL_CONTEXT_CLIENT_VERSION, 2, EGL14.EGL_NONE)
            eglContext = EGL14.eglCreateContext(eglDisplay, configs[0], EGL14.EGL_NO_CONTEXT, ctxAttribs, 0)
            val surfAttribs = intArrayOf(EGL14.EGL_NONE)
            eglSurface = EGL14.eglCreateWindowSurface(eglDisplay, configs[0], outputSurface, surfAttribs, 0)
            EGL14.eglMakeCurrent(eglDisplay, eglSurface, eglSurface, eglContext)
        }

        private fun initShadersAndTextures() {
            val vsh = """
                uniform mat4 uTexMatrix;
                attribute vec4 aPosition;
                attribute vec4 aTexCoord;
                varying vec2 vTexCoord;
                void main() {
                    gl_Position = aPosition;
                    vTexCoord = (uTexMatrix * aTexCoord).xy;
                }
            """.trimIndent()

            val fshExt = """
                #extension GL_OES_EGL_image_external : require
                precision mediump float;
                varying vec2 vTexCoord;
                uniform samplerExternalOES sTexture;
                void main() {
                    gl_FragColor = texture2D(sTexture, vTexCoord);
                }
            """.trimIndent()

            val fsh2d = """
                precision mediump float;
                varying vec2 vTexCoord;
                uniform sampler2D sTexture;
                void main() {
                    gl_FragColor = texture2D(sTexture, vTexCoord);
                }
            """.trimIndent()

            videoProgram = createProgram(vsh, fshExt)
            overlayProgram = createProgram(vsh, fsh2d)

            val texIds = IntArray(2)
            GLES20.glGenTextures(2, texIds, 0)
            videoTexId = texIds[0]
            overlayTexId = texIds[1]

            GLES20.glBindTexture(GLES11Ext.GL_TEXTURE_EXTERNAL_OES, videoTexId)
            GLES20.glTexParameteri(GLES11Ext.GL_TEXTURE_EXTERNAL_OES, GLES20.GL_TEXTURE_MIN_FILTER, GLES20.GL_LINEAR)
            GLES20.glTexParameteri(GLES11Ext.GL_TEXTURE_EXTERNAL_OES, GLES20.GL_TEXTURE_MAG_FILTER, GLES20.GL_LINEAR)
            GLES20.glTexParameteri(GLES11Ext.GL_TEXTURE_EXTERNAL_OES, GLES20.GL_TEXTURE_WRAP_S, GLES20.GL_CLAMP_TO_EDGE)
            GLES20.glTexParameteri(GLES11Ext.GL_TEXTURE_EXTERNAL_OES, GLES20.GL_TEXTURE_WRAP_T, GLES20.GL_CLAMP_TO_EDGE)

            GLES20.glBindTexture(GLES20.GL_TEXTURE_2D, overlayTexId)
            GLES20.glTexParameteri(GLES20.GL_TEXTURE_2D, GLES20.GL_TEXTURE_MIN_FILTER, GLES20.GL_LINEAR)
            GLES20.glTexParameteri(GLES20.GL_TEXTURE_2D, GLES20.GL_TEXTURE_MAG_FILTER, GLES20.GL_LINEAR)
            GLES20.glTexParameteri(GLES20.GL_TEXTURE_2D, GLES20.GL_TEXTURE_WRAP_S, GLES20.GL_CLAMP_TO_EDGE)
            GLES20.glTexParameteri(GLES20.GL_TEXTURE_2D, GLES20.GL_TEXTURE_WRAP_T, GLES20.GL_CLAMP_TO_EDGE)
        }

        override fun onFrameAvailable(st: SurfaceTexture?) {
            synchronized(frameSyncObject) {
                frameAvailable = true
                frameSyncObject.notifyAll()
            }
        }

        fun awaitNewImage() {
            synchronized(frameSyncObject) {
                while (!frameAvailable) {
                    frameSyncObject.wait(2500)
                    if (!frameAvailable) break
                }
                frameAvailable = false
            }
            surfaceTexture.updateTexImage()
            surfaceTexture.getTransformMatrix(stMatrix)
        }

        fun drawFrame(ptsMillis: Long, frameNumber: Int, presentationTimeNs: Long) {
            GLES20.glViewport(0, 0, width, height)
            GLES20.glClearColor(0f, 0f, 0f, 1f)
            GLES20.glClear(GLES20.GL_COLOR_BUFFER_BIT)

            // 1. Draw video frame
            GLES20.glDisable(GLES20.GL_BLEND)
            drawQuad(videoProgram, GLES11Ext.GL_TEXTURE_EXTERNAL_OES, videoTexId, stMatrix)

            // 2. Render dynamic timestamp bitmap & blend over video
            val overlayBitmap = renderOverlayBitmap(ptsMillis, frameNumber)
            GLES20.glEnable(GLES20.GL_BLEND)
            GLES20.glBlendFunc(GLES20.GL_SRC_ALPHA, GLES20.GL_ONE_MINUS_SRC_ALPHA)
            GLES20.glBindTexture(GLES20.GL_TEXTURE_2D, overlayTexId)
            GLUtils.texImage2D(GLES20.GL_TEXTURE_2D, 0, overlayBitmap, 0)
            overlayBitmap.recycle()

            // Flip Y for Canvas -> OpenGL texture coordinates
            val flipY = FloatArray(16)
            Matrix.setIdentityM(flipY, 0)
            Matrix.translateM(flipY, 0, 0f, 1f, 0f)
            Matrix.scaleM(flipY, 0, 1f, -1f, 1f)
            drawQuad(overlayProgram, GLES20.GL_TEXTURE_2D, overlayTexId, flipY)

            EGLExt.eglPresentationTimeANDROID(eglDisplay, eglSurface, presentationTimeNs)
            EGL14.eglSwapBuffers(eglDisplay, eglSurface)
        }

        private fun renderOverlayBitmap(ptsMillis: Long, frameNumber: Int): Bitmap {
            val bmp = Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888)
            val canvas = Canvas(bmp)

            // 1. Draw vertical laser finish-line hairline at normalized finishLineX
            if (params.burnFinishLine) {
                val lineX = (width * params.finishLineX.toFloat()).coerceIn(0f, width.toFloat())
                val lineStroke = max(2.5f, width / 480.0f)
                val linePaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                    color = Color.argb(230, 239, 68, 68) // TrueLapColors.falseStartRed
                    strokeWidth = lineStroke
                }
                canvas.drawLine(lineX, 0f, lineX, height.toFloat(), linePaint)

                // Crisp FINISH pill at bottom of the line
                val tagPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                    color = Color.WHITE
                    typeface = Typeface.MONOSPACE
                    isFakeBoldText = true
                    textSize = max(10f, width / 80.0f)
                }
                val tagText = "FINISH"
                val tagW = tagPaint.measureText(tagText)
                val pad = tagPaint.textSize * 0.45f
                val tagRect = RectF(
                    (lineX - tagW / 2f - pad).coerceIn(4f, width - tagW - pad * 2 - 4f),
                    height - tagPaint.textSize - pad * 2.6f,
                    (lineX + tagW / 2f + pad).coerceIn(tagW + pad * 2 + 4f, width - 4f),
                    height - pad * 0.6f
                )
                val tagBg = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                    color = Color.argb(220, 239, 68, 68)
                }
                canvas.drawRoundRect(tagRect, 6f, 6f, tagBg)
                canvas.drawText(tagText, tagRect.left + pad, tagRect.bottom - pad * 0.8f, tagPaint)
            }

            // 1b. Draw subtle TrueLap broadcast watermark in opposite corner
            drawTrueLapWatermark(canvas)

            if (!params.burnTimestamp) {
                return bmp
            }

            // 2. Draw timestamp HUD box
            val lines = buildLines(ptsMillis, frameNumber)
            val padX = textPaint.textSize * 0.65f
            val padY = textPaint.textSize * 0.45f
            val lineHeight = textPaint.textSize * 1.25f

            var maxTextWidth = 0f
            for (line in lines) {
                val w = textPaint.measureText(line)
                if (w > maxTextWidth) maxTextWidth = w
            }

            val boxW = (maxTextWidth + padX * 2).coerceAtMost(width * 0.92f)
            val boxH = lines.size * lineHeight + padY * 2
            val margin = max(14f, width * 0.02f)

            val left = when (params.position) {
                "topRight", "bottomRight" -> (width - boxW - margin).coerceAtLeast(margin)
                else -> margin
            }
            val top = when (params.position) {
                "bottomLeft", "bottomRight" -> (height - boxH - margin).coerceAtLeast(margin)
                else -> margin
            }

            val rect = RectF(left, top, left + boxW, top + boxH)
            val radius = textPaint.textSize * 0.4f
            canvas.drawRoundRect(rect, radius, radius, bgPaint)
            canvas.drawRoundRect(rect, radius, radius, borderPaint)

            var y = top + padY - textPaint.ascent()
            for (line in lines) {
                canvas.drawText(line, left + padX, y, textPaint)
                y += lineHeight
            }
            return bmp
        }

        private fun buildLines(ptsMillis: Long, frameNumber: Int): List<String> {
            val wallStr = dateFmt.format(Date(params.recordingStartEpochMillis + ptsMillis))
            val recStr = formatHmsMs(ptsMillis)
            val matchStr = formatHmsMs(params.matchElapsedAtStartMillis + ptsMillis)
            val frameStr = "F#${frameNumber.toString().padLeft(5, '0')}"

            return when (params.formatPreset) {
                "compactElapsed" -> listOf(
                    "TrueLap | ${params.cameraLabel} | ${params.matchId}",
                    "REC $recStr | $frameStr"
                )
                "wallClockAndFrame" -> listOf(
                    "TrueLap | ${params.cameraLabel}",
                    "$wallStr | $frameStr"
                )
                "matchAndTournament" -> listOf(
                    "TrueLap | ${params.tournamentName} | ${params.matchId}",
                    "MATCH $matchStr | REC $recStr | $frameStr"
                )
                else -> listOf(
                    "TrueLap | ${params.tournamentName} | ${params.matchId} | ${params.cameraLabel}",
                    wallStr,
                    "REC $recStr | MATCH $matchStr | $frameStr"
                )
            }
        }

        private fun drawTrueLapWatermark(canvas: Canvas) {
            val wmPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                color = Color.argb(235, 56, 189, 248) // TrueLap cyanAccent
                typeface = Typeface.MONOSPACE
                isFakeBoldText = true
                textSize = max(12f, width / 56.0f)
            }
            val label = "TrueLap"
            val textW = wmPaint.measureText(label)
            val padX = wmPaint.textSize * 0.55f
            val padY = wmPaint.textSize * 0.35f
            val boxW = textW + padX * 2f
            val boxH = wmPaint.textSize * 1.25f + padY * 2f
            val margin = max(14f, width * 0.02f)

            // Place in bottom-right unless timestamp HUD is already at bottomRight (then top-right)
            val left = width - boxW - margin
            val top = if (params.burnTimestamp && params.position == "bottomRight") {
                margin
            } else {
                height - boxH - margin
            }
            val rect = RectF(left, top, left + boxW, top + boxH)
            canvas.drawRoundRect(rect, 8f, 8f, bgPaint)
            canvas.drawRoundRect(rect, 8f, 8f, borderPaint)
            canvas.drawText(label, left + padX, top + padY - wmPaint.ascent(), wmPaint)
        }

        private fun formatHmsMs(ms: Long): String {
            val safe = ms.coerceAtLeast(0L)
            val h = (safe / 3_600_000L).toString().padStart(2, '0')
            val m = ((safe % 3_600_000L) / 60_000L).toString().padStart(2, '0')
            val s = ((safe % 60_000L) / 1_000L).toString().padStart(2, '0')
            val rem = (safe % 1_000L).toString().padStart(3, '0')
            return "$h:$m:$s.$rem"
        }

        private fun String.padLeft(len: Int, ch: Char) = padStart(len, ch)

        private fun drawQuad(program: Int, target: Int, texId: Int, texMatrix: FloatArray) {
            GLES20.glUseProgram(program)
            val aPos = GLES20.glGetAttribLocation(program, "aPosition")
            val aTex = GLES20.glGetAttribLocation(program, "aTexCoord")
            val uMat = GLES20.glGetUniformLocation(program, "uTexMatrix")

            quadVertices.position(0)
            GLES20.glVertexAttribPointer(aPos, 2, GLES20.GL_FLOAT, false, 16, quadVertices)
            GLES20.glEnableVertexAttribArray(aPos)

            quadVertices.position(2)
            GLES20.glVertexAttribPointer(aTex, 2, GLES20.GL_FLOAT, false, 16, quadVertices)
            GLES20.glEnableVertexAttribArray(aTex)

            GLES20.glUniformMatrix4fv(uMat, 1, false, texMatrix, 0)
            GLES20.glActiveTexture(GLES20.GL_TEXTURE0)
            GLES20.glBindTexture(target, texId)
            GLES20.glDrawArrays(GLES20.GL_TRIANGLE_STRIP, 0, 4)
        }

        private fun createProgram(vsh: String, fsh: String): Int {
            val vs = loadShader(GLES20.GL_VERTEX_SHADER, vsh)
            val fs = loadShader(GLES20.GL_FRAGMENT_SHADER, fsh)
            return GLES20.glCreateProgram().also {
                GLES20.glAttachShader(it, vs)
                GLES20.glAttachShader(it, fs)
                GLES20.glLinkProgram(it)
            }
        }

        private fun loadShader(type: Int, src: String): Int {
            return GLES20.glCreateShader(type).also {
                GLES20.glShaderSource(it, src)
                GLES20.glCompileShader(it)
            }
        }

        fun release() {
            surfaceTexture.release()
            EGL14.eglMakeCurrent(eglDisplay, EGL14.EGL_NO_SURFACE, EGL14.EGL_NO_SURFACE, EGL14.EGL_NO_CONTEXT)
            EGL14.eglDestroySurface(eglDisplay, eglSurface)
            EGL14.eglDestroyContext(eglDisplay, eglContext)
            EGL14.eglTerminate(eglDisplay)
        }
    }
}
