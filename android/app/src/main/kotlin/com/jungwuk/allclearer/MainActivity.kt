package com.jungwuk.allclearer

import android.content.Intent
import android.content.res.Configuration
import android.graphics.Rect
import android.os.Build
import android.os.Bundle
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var channel: MethodChannel? = null
    private var haptics: CueHaptics? = null
    private var speech: Speech? = null
    private val pip = PipController(this)
    private val pages = PageOpener(this, pip)
    private val inbox = Inbox()

    override fun onCreate(savedInstanceState: Bundle?) {
        // 되살아난 화면은 예전에 받은 글을 다시 열지 않습니다.
        if (savedInstanceState == null) inbox.receive(intent)
        super.onCreate(savedInstanceState)
        // 안드로이드 15부터는 카메라 구멍 옆까지 저절로 그립니다. 그 전의 기기에서도
        // 맞춰 주지 않으면 가로로 눕혔을 때 한쪽이 검게 빕니다.
        if (Build.VERSION.SDK_INT in Build.VERSION_CODES.P..Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
            window.attributes =
                window.attributes.apply {
                    layoutInDisplayCutoutMode =
                        WindowManager.LayoutParams.LAYOUT_IN_DISPLAY_CUTOUT_MODE_SHORT_EDGES
                }
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        if (inbox.receive(intent)) channel?.invokeMethod("inbox.arrived", null)
    }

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
                        "pip.source" -> {
                            val (left, top, right, bottom) = call.arguments<List<Int>>()!!
                            pip.setSource(Rect(left, top, right, bottom))
                            result.success(null)
                        }
                        // 안드로이드의 PiP는 앱 화면을 그대로 줄여 보여주므로 따로
                        // 그릴 것이 없습니다.
                        "pip.update", "pip.exit" -> result.success(null)
                        "inbox.take" -> result.success(inbox.take())
                        "page.canSplit" -> result.success(pages.canSplit)
                        "page.open" ->
                            result.success(
                                pages.open(
                                    url = call.argument<String>("url").orEmpty(),
                                    follow = call.argument<Boolean>("follow") ?: false,
                                    beside = call.argument<Boolean>("beside") ?: false,
                                ),
                            )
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
