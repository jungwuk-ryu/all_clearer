package com.jungwuk.allclearer

import android.content.res.Configuration
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var channel: MethodChannel? = null
    private var haptics: CueHaptics? = null
    private var speech: Speech? = null
    private val pip = PipController(this)

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val haptics = CueHaptics(applicationContext).also { this.haptics = it }
        val speech = Speech(applicationContext).also { this.speech = it }
        channel =
            MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL).apply {
                setMethodCallHandler { call, result ->
                    when (call.method) {
                        "haptics.schedule" -> {
                            haptics.schedule(
                                nowUs = call.argument<Number>("now")!!.toLong(),
                                sharedClock = call.argument<Boolean>("sharedClock") ?: false,
                                atUs = call.argument<List<Number>>("at")!!.map { it.toLong() },
                                kinds = call.argument<List<Number>>("kind")!!.map { it.toInt() },
                            )
                            result.success(null)
                        }
                        "haptics.play" -> {
                            haptics.play(call.argument<Int>("kind") ?: 0)
                            result.success(null)
                        }
                        "haptics.cancel" -> {
                            haptics.cancel()
                            result.success(null)
                        }
                        "speech.prepare" -> {
                            speech.prepare()
                            result.success(null)
                        }
                        "speech.speak" -> {
                            speech.speak(call.argument<String>("text").orEmpty())
                            result.success(null)
                        }
                        "speech.stop" -> {
                            speech.stop()
                            result.success(null)
                        }
                        "pip.isSupported" -> result.success(pip.isSupported)
                        "pip.enter" -> result.success(pip.enter())
                        "pip.autoEnter" -> {
                            pip.setAutoEnter(call.argument<Boolean>("enabled") ?: false)
                            result.success(null)
                        }
                        // 안드로이드의 PiP는 앱 화면을 그대로 줄여 보여주므로 따로
                        // 그릴 것이 없습니다.
                        "pip.update", "pip.exit" -> result.success(null)
                        else -> result.notImplemented()
                    }
                }
            }
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        channel?.setMethodCallHandler(null)
        channel = null
        haptics?.release()
        haptics = null
        speech?.release()
        speech = null
        super.cleanUpFlutterEngine(flutterEngine)
    }

    override fun onUserLeaveHint() {
        super.onUserLeaveHint()
        pip.onUserLeaveHint()
    }

    override fun onPictureInPictureModeChanged(
        isInPictureInPictureMode: Boolean,
        newConfig: Configuration,
    ) {
        super.onPictureInPictureModeChanged(isInPictureInPictureMode, newConfig)
        channel?.invokeMethod("pip.active", isInPictureInPictureMode)
    }

    private companion object {
        const val CHANNEL = "com.jungwuk.allclearer/native"
    }
}
