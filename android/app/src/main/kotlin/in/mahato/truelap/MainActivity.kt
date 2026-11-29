package `in`.mahato.truelap

import android.os.Handler
import android.os.Looper
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {
    private val channelName = "in.mahato.truelap/video_overlay"
    private val executor = Executors.newSingleThreadExecutor()
    private val mainHandler = Handler(Looper.getMainLooper())

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                if (call.method == "burnTimestampOverlay") {
                    val args = call.arguments as? Map<*, *>
                    if (args == null) {
                        result.error("INVALID_ARGS", "Expected map arguments", null)
                        return@setMethodCallHandler
                    }
                    val params = VideoOverlayProcessor.Params(
                        inputPath = args["inputPath"] as? String ?: "",
                        outputPath = args["outputPath"] as? String ?: "",
                        burnTimestamp = args["burnTimestamp"] as? Boolean ?: true,
                        burnFinishLine = args["burnFinishLine"] as? Boolean ?: true,
                        finishLineX = (args["finishLineX"] as? Number)?.toDouble() ?: 0.52,
                        position = args["position"] as? String ?: "topLeft",
                        formatPreset = args["formatPreset"] as? String ?: "fullWithMillis",
                        fontSize = (args["fontSize"] as? Number)?.toDouble() ?: 14.0,
                        textColorArgb = (args["textColorArgb"] as? Number)?.toInt() ?: -1,
                        backgroundOpacity = (args["backgroundOpacity"] as? Number)?.toDouble() ?: 0.72,
                        tournamentName = args["tournamentName"] as? String ?: "SportsTurf Meet",
                        matchId = args["matchId"] as? String ?: "MATCH-01",
                        cameraLabel = args["cameraLabel"] as? String ?: "Finish Line Cam A",
                        recordingStartEpochMillis = (args["recordingStartEpochMillis"] as? Number)?.toLong() ?: 0L,
                        utcOffsetMillis = (args["utcOffsetMillis"] as? Number)?.toInt() ?: 0,
                        matchElapsedAtStartMillis = (args["matchElapsedAtStartMillis"] as? Number)?.toLong() ?: 0L
                    )
                    executor.execute {
                        val response = VideoOverlayProcessor.process(params)
                        mainHandler.post { result.success(response) }
                    }
                } else {
                    result.notImplemented()
                }
            }
    }

    override fun onDestroy() {
        executor.shutdown()
        super.onDestroy()
    }
}
