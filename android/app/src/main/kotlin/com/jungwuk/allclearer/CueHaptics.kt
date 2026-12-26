package com.jungwuk.allclearer

import android.content.Context
import android.os.Build
import android.os.Handler
import android.os.HandlerThread
import android.os.Process
import android.os.SystemClock
import android.os.VibrationAttributes
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager

/**
 * 정해진 순간에 진동을 울립니다.
 *
 * 화면을 그리는 스레드와 분리된 높은 우선순위 스레드에서 울리므로, 화면이 바쁠 때도
 * 박자가 밀리지 않습니다.
 */
class CueHaptics(context: Context) {
    private val vibrator: Vibrator? =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            context.getSystemService(VibratorManager::class.java)?.defaultVibrator
        } else {
            @Suppress("DEPRECATION")
            context.getSystemService(Context.VIBRATOR_SERVICE) as? Vibrator
        }?.takeIf { it.hasVibrator() }

    private val thread = HandlerThread("cue-haptics", Process.THREAD_PRIORITY_URGENT_AUDIO)
    private val handler: Handler by lazy {
        thread.start()
        Handler(thread.looper)
    }

    private val effects: List<VibrationEffect> by lazy { listOf(tick(), beat(), half(), go()) }

    /** [atUs]는 앱의 단조 시계 기준이고, [nowUs]는 요청을 보낸 순간입니다. */
    fun schedule(nowUs: Long, sharedClock: Boolean, atUs: List<Long>, kinds: List<Int>) {
        cancel()
        if (vibrator == null) return
        // 진동 효과를 처음 만들 때는 시스템에 물어보느라 몇 밀리초가 걸립니다. 첫 박자가
        // 그만큼 밀리지 않게 미리 만들어 둡니다.
        handler.post { effects.size }
        // 앱의 단조 시계는 elapsedRealtimeNanos와 같은 시계라서, 채널을 건너오는 데
        // 걸린 시간까지 정확히 뺄 수 있습니다.
        val reference = if (sharedClock) SystemClock.elapsedRealtimeNanos() / 1000 else nowUs
        val uptime = SystemClock.uptimeMillis()
        atUs.zip(kinds).forEach { (at, kind) ->
            val waitMs = (at - reference - MOTOR_LEAD_US) / 1000
            if (waitMs >= 0) {
                handler.postAtTime({ play(kind) }, TOKEN, uptime + waitMs)
            }
        }
    }

    fun play(kind: Int) {
        val vibrator = vibrator ?: return
        val effect = effects.getOrNull(kind) ?: return
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            // 알람 용도로 표시해야 절전이나 '터치 진동 끔'에서도 울립니다.
            vibrator.vibrate(
                effect,
                VibrationAttributes.createForUsage(VibrationAttributes.USAGE_ALARM),
            )
        } else {
            vibrator.vibrate(effect)
        }
    }

    fun cancel() {
        handler.removeCallbacksAndMessages(TOKEN)
    }

    fun release() {
        cancel()
        vibrator?.cancel()
        thread.quitSafely()
    }

    private fun primitive(vararg parts: Pair<Int, Float>): VibrationEffect? {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.R) return null
        val ids = parts.map { it.first }.toIntArray()
        if (vibrator?.areAllPrimitivesSupported(*ids) != true) return null
        return VibrationEffect.startComposition()
            .apply { parts.forEach { (id, scale) -> addPrimitive(id, scale) } }
            .compose()
    }

    private fun shot(ms: Long, strength: Int): VibrationEffect =
        VibrationEffect.createOneShot(
            ms,
            if (vibrator?.hasAmplitudeControl() == true) strength
            else VibrationEffect.DEFAULT_AMPLITUDE,
        )

    private fun tick() =
        primitive(VibrationEffect.Composition.PRIMITIVE_TICK to .7f) ?: shot(12, 90)

    private fun half() =
        primitive(VibrationEffect.Composition.PRIMITIVE_TICK to .5f) ?: shot(10, 70)

    private fun beat() =
        primitive(VibrationEffect.Composition.PRIMITIVE_CLICK to 1f) ?: shot(28, 220)

    private fun go(): VibrationEffect = shot(320, 255)

    private companion object {
        val TOKEN = Any()

        /** 진동 모터가 손에 느껴질 만큼 도는 데 걸리는 시간. */
        const val MOTOR_LEAD_US = 12_000L
    }
}
