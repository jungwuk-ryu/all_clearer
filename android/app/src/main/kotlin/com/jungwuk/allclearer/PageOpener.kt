package com.jungwuk.allclearer

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.Intent
import android.net.Uri
import android.os.Build

/**
 * 예매 페이지를 앱 밖에서 엽니다.
 *
 * 새 작업으로 여는 것이 중요합니다. 그러지 않으면 페이지가 카운트다운과 한 묶음이
 * 되어, 작은 창 안에서 예매 페이지가 열립니다.
 */
class PageOpener(private val activity: Activity, private val pip: PipController) {
    /** 앱이 화면을 다 쓰고 있어도 반으로 나눠 옆에 띄울 수 있는지. */
    val canSplit: Boolean
        get() = Build.VERSION.SDK_INT >= Build.VERSION_CODES.S_V2

    /**
     * [follow]면 카운트다운이 작은 창으로 따라가고, [beside]면 화면을 나눠 옆에 엽니다.
     * 이미 화면을 나눠 쓰고 있으면 언제나 옆에 엽니다.
     */
    fun open(url: String, follow: Boolean, beside: Boolean): Boolean {
        val split = beside || activity.isInMultiWindowMode
        val page =
            Intent(Intent.ACTION_VIEW, Uri.parse(url))
                .addCategory(Intent.CATEGORY_BROWSABLE)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        if (split) page.addFlags(Intent.FLAG_ACTIVITY_LAUNCH_ADJACENT)
        try {
            activity.startActivity(page)
        } catch (_: ActivityNotFoundException) {
            return false
        } catch (_: SecurityException) {
            return false
        }
        // 페이지를 먼저 엽니다. 작은 창만 남은 앱은 뒤로 물러난 것으로 여겨져 다른
        // 화면을 띄우지 못할 수 있습니다.
        if (follow && !split) pip.enter()
        return true
    }
}
