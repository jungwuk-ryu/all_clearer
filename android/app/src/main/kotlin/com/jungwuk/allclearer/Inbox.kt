package com.jungwuk.allclearer

import android.app.Activity
import android.content.Intent
import android.os.Bundle

/**
 * 다른 앱에서 보낸 글을 받아 앱에 건넵니다. 공유 메뉴의 올클러와, 글을 길게 눌러
 * 고르면 나오는 메뉴가 모두 이리로 옵니다.
 *
 * 앱의 화면이 바로 받으면 보낸 앱의 작업 안에 카운트다운이 하나 더 생깁니다. 그래서
 * 화면 없이 받아, 이미 떠 있는 앱을 앞으로 부릅니다.
 */
class InboxActivity : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        packageManager.getLaunchIntentForPackage(packageName)?.let {
            startActivity(it.putExtra(Inbox.TEXT, read(intent)).addFlags(TO_THE_SAME_SCREEN))
        }
        finish()
    }

    private fun read(intent: Intent): String =
        when (intent.action) {
            Intent.ACTION_PROCESS_TEXT -> listOf(Intent.EXTRA_PROCESS_TEXT)
            // 브라우저는 페이지의 제목을 따로 담아 보냅니다.
            else -> listOf(Intent.EXTRA_SUBJECT, Intent.EXTRA_TEXT)
        }
            .mapNotNull { intent.getCharSequenceExtra(it)?.toString() }
            .distinct()
            .joinToString("\n")

    private companion object {
        const val TO_THE_SAME_SCREEN =
            Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP
    }
}

/** 받았지만 아직 Dart가 가져가지 않은 글. */
class Inbox {
    private var text: String? = null

    /** [intent]에 보내온 글이 있으면 담아 둡니다. */
    fun receive(intent: Intent): Boolean {
        // 최근 앱에서 되살아나면 예전에 받은 글이 그대로 따라옵니다.
        if (intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY != 0) return false
        val sent = intent.getStringExtra(TEXT)
        if (sent.isNullOrBlank()) return false
        text = sent
        return true
    }

    fun take(): String? = text.also { text = null }

    companion object {
        const val TEXT = "com.jungwuk.allclearer.TEXT"
    }
}
