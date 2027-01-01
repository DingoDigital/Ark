package com.dingo.sound

import android.media.*
import android.os.Handler
import android.os.HandlerThread
import android.os.Looper
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.BufferedOutputStream
import java.io.ByteArrayOutputStream
import java.io.FileOutputStream
import java.io.OutputStream
import java.nio.ByteBuffer
import java.nio.ByteOrder

/** Samples (16 bits, one channel) to AAC and back, on a thread of its own. */
class SoundCode : FlutterPlugin, MethodChannel.MethodCallHandler {
    private lateinit var line: MethodChannel
    private lateinit var thread: HandlerThread
    private lateinit var work: Handler
    private val screen = Handler(Looper.getMainLooper())
    private val files = HashMap<Int, ToFile>()
    private val sounds = HashMap<Int, FromMemory>()
    private var next = 1

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        thread = HandlerThread("sound").also { it.start() }
        work = Handler(thread.looper)
        line = MethodChannel(binding.binaryMessenger, "sound_code").also { it.setMethodCallHandler(this) }
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        line.setMethodCallHandler(null)
        work.post {
            files.values.forEach { runCatching { it.end() } }
            files.clear()
            sounds.clear()
        }
        thread.quitSafely()
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        work.post {
            val got = runCatching { answer(call) }
            screen.post { got.fold({ result.success(it) }, { result.error("sound", it.message ?: it.javaClass.simpleName, null) }) }
        }
    }

    private fun answer(c: MethodCall): Any? {
        val id = c.argument<Int>("id") ?: 0
        return when (c.method) {
            "begin" -> next++.also { files[it] = ToFile(c.argument<String>("path")!!, c.argument<Int>("rate")!!, c.argument<Int>("bits")!!) }
            "add" -> { files[id]!!.add(c.argument<ByteArray>("pcm")!!); null }
            "end" -> { files.remove(id)?.end(); null }
            "open" -> { val s = FromMemory(c.argument<ByteArray>("bytes")!!); val n = next++; sounds[n] = s; listOf(n, s.rate, (s.long / 1000).toInt()) }
            "read" -> sounds[id]!!.read(c.argument<Int>("from")!! * 1000L, c.argument<Int>("to")!! * 1000L)
            "close" -> { sounds.remove(id); null }
            else -> throw IllegalArgumentException(c.method)
        }
    }
}

private const val WAIT = 10_000L

private class ToFile(path: String, private val rate: Int, bits: Int) {
    private val out: OutputStream = BufferedOutputStream(FileOutputStream(path), 8192)
    private val codec = MediaCodec.createEncoderByType("audio/mp4a-latm")
    private val info = MediaCodec.BufferInfo()
    private var samples = 0L
    private var since = 0

    init {
        val f = MediaFormat.createAudioFormat("audio/mp4a-latm", rate, 1)
        f.setInteger(MediaFormat.KEY_AAC_PROFILE, MediaCodecInfo.CodecProfileLevel.AACObjectLC)
        f.setInteger(MediaFormat.KEY_BIT_RATE, bits)
        f.setInteger(MediaFormat.KEY_MAX_INPUT_SIZE, 16384)
        codec.configure(f, null, null, MediaCodec.CONFIGURE_FLAG_ENCODE)
        codec.start()
    }

    fun add(pcm: ByteArray) {
        var at = 0
        var idle = 0
        while (at < pcm.size) {
            val i = codec.dequeueInputBuffer(WAIT)
            // Said, and not waited for without end, if the system takes nothing any more.
            if (i < 0 && ++idle > 500) throw IllegalStateException("the system stopped taking sound")
            if (i >= 0) {
                idle = 0
                val b = codec.getInputBuffer(i)!!
                b.clear()
                val n = minOf(b.remaining(), pcm.size - at)
                b.put(pcm, at, n)
                codec.queueInputBuffer(i, 0, n, samples * 1_000_000 / rate, 0)
                samples += n / 2
                at += n
            }
            drain(false)
        }
        // On the disk every few seconds, whatever becomes of the app.
        since += pcm.size
        if (since > rate * 4) { out.flush(); since = 0 }
    }

    private fun drain(toEnd: Boolean) {
        var idle = 0
        while (true) {
            val i = codec.dequeueOutputBuffer(info, if (toEnd) WAIT else 0)
            if (i < 0) {
                if (!toEnd || i == MediaCodec.INFO_TRY_AGAIN_LATER && ++idle > 200) return
                continue
            }
            if (info.size > 0 && info.flags and MediaCodec.BUFFER_FLAG_CODEC_CONFIG == 0) {
                val b = ByteArray(info.size)
                codec.getOutputBuffer(i)!!.apply { position(info.offset) }.get(b)
                out.write(head(b.size + 7))
                out.write(b)
            }
            codec.releaseOutputBuffer(i, false)
            if (info.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM != 0) return
        }
    }

    private val rates = listOf(96000, 88200, 64000, 48000, 44100, 32000, 24000, 22050, 16000, 12000, 11025, 8000)

    /** What stands before each piece in an ADTS file. */
    private fun head(n: Int): ByteArray {
        val r = rates.indexOf(rate)
        return byteArrayOf(0xFF.toByte(), 0xF1.toByte(), (1 shl 6 or (r shl 2)).toByte(), (1 shl 6 or (n shr 11)).toByte(), (n shr 3 and 0xFF).toByte(), (n and 7 shl 5 or 0x1F).toByte(), 0xFC.toByte())
    }

    fun end() {
        try {
            var i = codec.dequeueInputBuffer(WAIT)
            var tries = 0
            while (i < 0 && tries++ < 200) { drain(false); i = codec.dequeueInputBuffer(WAIT) }
            if (i >= 0) {
                codec.queueInputBuffer(i, 0, 0, samples * 1_000_000 / rate, MediaCodec.BUFFER_FLAG_END_OF_STREAM)
                drain(true)
            }
        } finally {
            out.close()
            runCatching { codec.stop() }
            codec.release()
        }
    }
}

private class FromMemory(private val bytes: ByteArray) {
    var rate = 0
    var long = 0L

    init {
        val x = open()
        long = runCatching { x.second.getLong(MediaFormat.KEY_DURATION) }.getOrDefault(0)
        x.first.release()
        read(0, 60_000) // its own word for the rate isn't always what comes out
        if (rate == 0) throw IllegalStateException("nothing in it")
    }

    private fun open(): Pair<MediaExtractor, MediaFormat> {
        val x = MediaExtractor()
        x.setDataSource(object : MediaDataSource() {
            override fun readAt(at: Long, to: ByteArray, off: Int, size: Int): Int {
                if (at >= bytes.size) return -1
                val n = minOf(size.toLong(), bytes.size - at).toInt()
                System.arraycopy(bytes, at.toInt(), to, off, n)
                return n
            }
            override fun getSize() = bytes.size.toLong()
            override fun close() {}
        })
        for (i in 0 until x.trackCount) {
            val f = x.getTrackFormat(i)
            if (f.getString(MediaFormat.KEY_MIME)?.startsWith("audio/") == true) { x.selectTrack(i); return Pair(x, f) }
        }
        x.release()
        throw IllegalStateException("no sound in it")
    }

    /** From and to in microseconds. */
    fun read(from: Long, to: Long): ByteArray {
        val (x, f) = open()
        val codec = MediaCodec.createDecoderByType(f.getString(MediaFormat.KEY_MIME)!!)
        val out = ByteArrayOutputStream()
        val info = MediaCodec.BufferInfo()
        try {
            codec.configure(f, null, null, 0)
            codec.start()
            x.seekTo(maxOf(0, from - 200_000), MediaExtractor.SEEK_TO_PREVIOUS_SYNC)
            var fed = false
            var idle = 0
            var channels = 1
            var floats = false
            while (idle < 300) {
                if (!fed) {
                    val i = codec.dequeueInputBuffer(0)
                    if (i >= 0) {
                        val n = x.readSampleData(codec.getInputBuffer(i)!!, 0)
                        if (n < 0 || x.sampleTime > to + 200_000) {
                            codec.queueInputBuffer(i, 0, 0, 0, MediaCodec.BUFFER_FLAG_END_OF_STREAM)
                            fed = true
                        } else {
                            codec.queueInputBuffer(i, 0, n, x.sampleTime, 0)
                            x.advance()
                        }
                    }
                }
                val i = codec.dequeueOutputBuffer(info, WAIT)
                if (i == MediaCodec.INFO_OUTPUT_FORMAT_CHANGED) {
                    val o = codec.outputFormat
                    rate = o.getInteger(MediaFormat.KEY_SAMPLE_RATE)
                    channels = o.getInteger(MediaFormat.KEY_CHANNEL_COUNT)
                    floats = o.containsKey(MediaFormat.KEY_PCM_ENCODING) && o.getInteger(MediaFormat.KEY_PCM_ENCODING) == AudioFormat.ENCODING_PCM_FLOAT
                }
                if (i < 0) { idle++; continue }
                idle = 0
                if (info.size > 0) {
                    val b = codec.getOutputBuffer(i)!!.order(ByteOrder.nativeOrder())
                    b.position(info.offset).limit(info.offset + info.size)
                    mix(b, channels, floats, info.presentationTimeUs, from, to, out)
                }
                codec.releaseOutputBuffer(i, false)
                if (info.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM != 0 || info.presentationTimeUs >= to) break
            }
        } finally {
            runCatching { codec.stop() }
            codec.release()
            x.release()
        }
        return out.toByteArray()
    }

    private fun mix(b: ByteBuffer, channels: Int, floats: Boolean, at: Long, from: Long, to: Long, out: ByteArrayOutputStream) {
        val n = b.remaining() / (if (floats) 4 else 2) / channels
        val a = Math.round((from - at) * rate / 1e6).coerceIn(0, n.toLong()).toInt()
        val z = Math.round((to - at) * rate / 1e6).coerceIn(0, n.toLong()).toInt()
        val start = b.position()
        val got = ByteArray(maxOf(0, z - a) * 2)
        for (i in a until z) {
            var s = 0f
            for (c in 0 until channels) {
                val p = i * channels + c
                s += if (floats) b.getFloat(start + p * 4) * 32767f else b.getShort(start + p * 2).toFloat()
            }
            val v = (s / channels).toInt().coerceIn(-32768, 32767)
            got[(i - a) * 2] = v.toByte()
            got[(i - a) * 2 + 1] = (v shr 8).toByte()
        }
        out.write(got)
    }
}
