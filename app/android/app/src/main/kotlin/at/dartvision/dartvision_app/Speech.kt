package at.dartvision.dartvision_app

import android.content.Context
import android.speech.tts.TextToSpeech
import java.util.Locale

/**
 * German speech output with the text-to-speech engine of the phone.
 *
 * The engine starts with the first text; texts that arrive before it is
 * ready wait. All calls and callbacks happen on the main thread.
 */
class Speech(private val context: Context) {
    private enum class State { OFF, STARTING, READY, UNAVAILABLE }

    private class Waiting(val text: String, val done: (Boolean) -> Unit)

    private var engine: TextToSpeech? = null
    private var state = State.OFF
    private val waiting = mutableListOf<Waiting>()
    private var count = 0

    /** Speaks [text] after what is being said; [done] tells if that works. */
    fun speak(text: String, done: (Boolean) -> Unit) {
        when (state) {
            State.READY -> done(say(text))
            State.UNAVAILABLE -> done(false)
            State.STARTING -> waiting.add(Waiting(text, done))
            State.OFF -> {
                waiting.add(Waiting(text, done))
                state = State.STARTING
                engine = TextToSpeech(context) { status -> started(status) }
            }
        }
    }

    /** Stops speaking and drops texts that still wait. */
    fun stop() {
        engine?.stop()
    }

    /** Frees the engine. */
    fun shutdown() {
        engine?.shutdown()
        engine = null
        state = State.OFF
        waiting.forEach { it.done(false) }
        waiting.clear()
    }

    private fun started(status: Int) {
        state = if (status == TextToSpeech.SUCCESS && useGerman()) State.READY else State.UNAVAILABLE
        val texts = waiting.toList()
        waiting.clear()
        texts.forEach { it.done(state == State.READY && say(it.text)) }
    }

    private fun useGerman(): Boolean {
        val tts = engine ?: return false
        if (tts.setLanguage(Locale.GERMANY) < TextToSpeech.LANG_AVAILABLE) return false
        // Prefer a voice that is stored on the phone.
        if (tts.voice?.isNetworkConnectionRequired == true) {
            tts.voices
                ?.firstOrNull { it.locale.language == "de" && !it.isNetworkConnectionRequired }
                ?.let { tts.voice = it }
        }
        return true
    }

    private fun say(text: String): Boolean =
        engine?.speak(text, TextToSpeech.QUEUE_ADD, null, "dartvision${count++}") ==
            TextToSpeech.SUCCESS
}
