package com.jungwuk.allclearer

import android.content.Context
import android.media.AudioAttributes
import android.speech.tts.TextToSpeech
import java.util.Locale

/** 남은 시간을 한국어로 읽어 줍니다. */
class Speech(private val context: Context) {
    private var engine: TextToSpeech? = null
    private var ready = false

    fun prepare() {
        if (engine != null) return
        engine =
            TextToSpeech(context) { status ->
                val tts = engine ?: return@TextToSpeech
                if (status != TextToSpeech.SUCCESS) return@TextToSpeech
                ready = tts.setLanguage(Locale.KOREAN) >= TextToSpeech.LANG_AVAILABLE
                tts.setSpeechRate(1.1f)
                tts.setAudioAttributes(
                    AudioAttributes.Builder()
                        .setUsage(AudioAttributes.USAGE_MEDIA)
                        .setContentType(AudioAttributes.CONTENT_TYPE_SPEECH)
                        .build(),
                )
            }
    }

    fun speak(text: String) {
        if (ready) engine?.speak(text, TextToSpeech.QUEUE_FLUSH, null, "cue")
    }

    fun stop() {
        if (ready) engine?.stop()
    }

    fun release() {
        engine?.shutdown()
        engine = null
        ready = false
    }
}
