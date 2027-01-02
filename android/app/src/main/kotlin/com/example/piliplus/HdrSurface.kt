package com.example.piliplus

import android.content.Context
import android.media.MediaCodecInfo.CodecProfileLevel
import android.media.MediaCodecList
import android.media.MediaFormat
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.view.Display
import android.view.SurfaceHolder
import android.view.SurfaceView
import android.view.View
import android.widget.FrameLayout
import com.alexmercerind.mediakitandroidhelper.MediaKitAndroidHelper
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.StandardMessageCodec
import io.flutter.plugin.platform.PlatformView
import io.flutter.plugin.platform.PlatformViewFactory

/** A compositor surface for the decoder. Flutter draws controls and danmaku above it. */
class HdrSurface private constructor(context: Context, messenger: BinaryMessenger, id: Int) :
    PlatformView, SurfaceHolder.Callback {
    companion object {
        const val VIEW_TYPE = "com.example.piliplus/android_hdr"

        @Suppress("DEPRECATION")
        fun support(display: Display?, call: MethodCall): String {
            if (Build.VERSION.SDK_INT < 24 || display == null) return "display"
            val type = when (call.argument<String>("gamma")) {
                "pq" -> Display.HdrCapabilities.HDR_TYPE_HDR10
                "hlg" -> Display.HdrCapabilities.HDR_TYPE_HLG
                else -> return "format"
            }
            val types = if (Build.VERSION.SDK_INT >= 34) {
                display.mode.supportedHdrTypes
            } else {
                display.hdrCapabilities?.supportedHdrTypes ?: return "display"
            }
            if (type !in types) return "display"
            val mime = call.argument<String>("mime") ?: return "format"
            val profiles = when (mime) {
                MediaFormat.MIMETYPE_VIDEO_HEVC -> intArrayOf(
                    CodecProfileLevel.HEVCProfileMain10, CodecProfileLevel.HEVCProfileMain10HDR10,
                    CodecProfileLevel.HEVCProfileMain10HDR10Plus
                )
                MediaFormat.MIMETYPE_VIDEO_AV1 -> intArrayOf(
                    CodecProfileLevel.AV1ProfileMain10, CodecProfileLevel.AV1ProfileMain10HDR10,
                    CodecProfileLevel.AV1ProfileMain10HDR10Plus
                )
                MediaFormat.MIMETYPE_VIDEO_VP9 -> intArrayOf(
                    CodecProfileLevel.VP9Profile2, CodecProfileLevel.VP9Profile2HDR,
                    CodecProfileLevel.VP9Profile2HDR10Plus
                )
                else -> return "format"
            }
            val width = call.argument<Int>("width") ?: return "format"
            val height = call.argument<Int>("height") ?: return "format"
            val supported = MediaCodecList(MediaCodecList.REGULAR_CODECS).codecInfos.any { info ->
                if (info.isEncoder || mime !in info.supportedTypes ||
                    (Build.VERSION.SDK_INT >= 29 && !info.isHardwareAccelerated)
                ) return@any false
                runCatching {
                    val caps = info.getCapabilitiesForType(mime)
                    caps.profileLevels.any { it.profile in profiles } &&
                        caps.videoCapabilities?.isSizeSupported(width, height) == true
                }.getOrDefault(false)
            }
            return if (supported) "supported" else "decoder"
        }
    }

    class Factory(private val messenger: BinaryMessenger) :
        PlatformViewFactory(StandardMessageCodec.INSTANCE) {
        override fun create(context: Context, viewId: Int, args: Any?) =
            HdrSurface(context, messenger, viewId)
    }

    private val surfaceView = SurfaceView(context)
    // Wrap SurfaceView in a FrameLayout to avoid Flutter 3.50's API 34+
    // PlatformViewsController2 `view instanceof SurfaceView` SurfaceControl
    // clip/alpha transaction crash when popping the video route.
    private val container = FrameLayout(context).apply {
        addView(
            surfaceView,
            FrameLayout.LayoutParams(
                FrameLayout.LayoutParams.MATCH_PARENT,
                FrameLayout.LayoutParams.MATCH_PARENT,
            ),
        )
    }
    private val channel = MethodChannel(messenger, "$VIEW_TYPE/$id")
    private var listening = false
    private var wid = 0L

    init {
        surfaceView.holder.addCallback(this)
        channel.setMethodCallHandler { call, result ->
            if (call.method == "listen") {
                listening = true
                attach(surfaceView.holder)
                result.success(null)
            } else if (call.method == "hide") {
                if ((call.arguments as? Number)?.toLong() == wid) {
                    listening = false
                    surfaceView.visibility = View.INVISIBLE
                    container.visibility = View.INVISIBLE
                }
                result.success(null)
            } else {
                result.notImplemented()
            }
        }
    }

    override fun getView(): View = container

    override fun surfaceCreated(holder: SurfaceHolder) = attach(holder)
    override fun surfaceChanged(holder: SurfaceHolder, format: Int, width: Int, height: Int) = Unit
    override fun surfaceDestroyed(holder: SurfaceHolder) = detach()

    private fun attach(holder: SurfaceHolder) {
        if (!listening || wid != 0L || !holder.surface.isValid) return
        wid = MediaKitAndroidHelper.newGlobalObjectRef(holder.surface)
        channel.invokeMethod("available", wid)
    }

    private fun detach() {
        val ref = wid
        if (ref == 0L) return
        wid = 0L
        val release = {
            // Delay DeleteGlobalRef (matching media_kit_video's VideoOutput.java)
            // so libmpv's mediacodec_embed thread finishes tearing down safely.
            Handler(Looper.getMainLooper()).postDelayed({
                MediaKitAndroidHelper.deleteGlobalObjectRef(ref)
            }, 5000L)
        }
        channel.invokeMethod("lost", ref, object : MethodChannel.Result {
            override fun success(result: Any?) { release() }
            override fun error(code: String, message: String?, details: Any?) { release() }
            override fun notImplemented() { release() }
        })
    }

    override fun dispose() {
        listening = false
        surfaceView.holder.removeCallback(this)
        detach()
        channel.setMethodCallHandler(null)
    }
}
