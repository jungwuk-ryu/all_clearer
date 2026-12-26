package com.jungwuk.allclearer

import android.app.Activity
import android.app.PictureInPictureParams
import android.content.pm.PackageManager
import android.graphics.Rect
import android.os.Build
import android.util.Rational

/**
 * 카운트다운을 작은 창으로 띄웁니다.
 *
 * 안드로이드의 PiP는 앱 화면을 그대로 줄인 것이라, 소리와 진동, 시계가 하나도
 * 끊기지 않고 이어집니다.
 */
class PipController(private val activity: Activity) {
    private var autoEnter = false
    private var source: Rect? = null

    val isSupported: Boolean
        get() =
            Build.VERSION.SDK_INT >= Build.VERSION_CODES.O &&
                activity.packageManager.hasSystemFeature(PackageManager.FEATURE_PICTURE_IN_PICTURE)

    fun enter(): Boolean {
        if (!isSupported) return false
        // 사용자가 설정에서 이 앱의 PiP를 꺼 두었으면 예외가 납니다.
        return runCatching { activity.enterPictureInPictureMode(params()) }.getOrDefault(false)
    }

    /** 라이브 화면에서 홈으로 나가거나 다른 앱으로 넘어가면 저절로 PiP가 됩니다. */
    fun setAutoEnter(enabled: Boolean) {
        autoEnter = enabled
        if (isSupported && Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            activity.setPictureInPictureParams(params())
        }
    }

    /**
     * 작은 창으로 줄어들 자리. 큰 숫자의 자리를 알려 주면 숫자가 그대로 줄어들고,
     * 모르면 시스템이 하얀 판으로 가린 채 바꿉니다.
     */
    fun setSource(rect: Rect) {
        if (rect == source) return
        source = rect
        if (isSupported && autoEnter) activity.setPictureInPictureParams(params())
    }

    /** 안드로이드 11 이하에는 자동 전환이 없어 직접 들어갑니다. */
    fun onUserLeaveHint() {
        if (autoEnter && Build.VERSION.SDK_INT < Build.VERSION_CODES.S) enter()
    }

    private fun params(): PictureInPictureParams =
        PictureInPictureParams.Builder()
            .setAspectRatio(Rational(2, 1))
            .apply {
                source?.let(::setSourceRectHint)
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                    setAutoEnterEnabled(autoEnter)
                    setSeamlessResizeEnabled(true)
                }
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                    setTitle(activity.getString(R.string.app_name))
                }
            }
            .build()
}
