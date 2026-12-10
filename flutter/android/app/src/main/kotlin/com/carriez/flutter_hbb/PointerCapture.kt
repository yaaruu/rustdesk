package com.carriez.flutter_hbb

import android.app.Activity
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.view.InputDevice
import android.view.MotionEvent
import android.view.View
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.android.FlutterView
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import kotlin.math.roundToInt
import kotlin.math.sign

/**
 * Mouse lock for a physical mouse: Android pointer capture.
 *
 * While captured, the system cursor is hidden, the mouse has no screen edges, and raw
 * relative movement arrives here instead of as Flutter pointer events. Movement is summed
 * and sent to Dart at most every [FLUSH_MS]; a 1000 Hz mouse would otherwise flood the
 * platform channel. Buttons and wheel are sent at once, after any pending movement.
 *
 * Shares the channel and method names of the macOS native relative mouse mode
 * (`org.rustdesk.rustdesk/host`), so `RelativeMouseModel` drives both the same way.
 */
class PointerCapture(private val activity: Activity, messenger: BinaryMessenger) {
    private val channel = MethodChannel(messenger, "org.rustdesk.rustdesk/host")
    private val handler = Handler(Looper.getMainLooper())
    private var pendingDx = 0f
    private var pendingDy = 0f
    private var flushPosted = false
    private var buttons = 0
    private var wanted = false

    /** The enable call, answered once Android grants capture (or not, after a timeout). */
    private var pendingEnable: MethodChannel.Result? = null

    private val flush = Runnable {
        flushPosted = false
        flushMove()
    }

    // Android ignores a capture request while the window has no focus; no callback follows.
    private val enableTimeout = Runnable {
        pendingEnable?.success(false)
        pendingEnable = null
        disable()
    }

    init {
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "enableNativeRelativeMouseMode" -> enable(result)
                "disableNativeRelativeMouseMode" -> {
                    disable()
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun view(): View? = activity.findViewById<FlutterView>(FlutterActivity.FLUTTER_VIEW_ID)

    private fun enable(result: MethodChannel.Result) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return result.success(false)
        val view = view() ?: return result.success(false)
        wanted = true
        buttons = 0
        view.setOnCapturedPointerListener { _, event -> onCaptured(event) }
        if (view.hasPointerCapture()) return result.success(true)
        pendingEnable?.success(false)
        pendingEnable = result
        handler.removeCallbacks(enableTimeout)
        handler.postDelayed(enableTimeout, ENABLE_TIMEOUT_MS)
        view.requestFocus()
        view.requestPointerCapture()
    }

    private fun disable() {
        wanted = false
        handler.removeCallbacks(enableTimeout)
        pendingEnable?.success(false)
        pendingEnable = null
        // Drop movement not sent yet; release buttons while Dart still accepts them.
        handler.removeCallbacks(flush)
        flushPosted = false
        pendingDx = 0f
        pendingDy = 0f
        releaseButtons()
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val view = view() ?: return
        view.releasePointerCapture()
        view.setOnCapturedPointerListener(null)
    }

    /** From [Activity.onPointerCaptureChanged]. Android drops capture when the app loses focus. */
    fun onCaptureChanged(hasCapture: Boolean) {
        if (hasCapture) {
            handler.removeCallbacks(enableTimeout)
            pendingEnable?.success(true)
            pendingEnable = null
            return
        }
        if (!wanted) return
        disable()
        channel.invokeMethod("onCaptureLost", null)
    }

    private fun onCaptured(event: MotionEvent): Boolean {
        when (event.actionMasked) {
            MotionEvent.ACTION_MOVE, MotionEvent.ACTION_HOVER_MOVE -> {
                addMove(event)
            }
            MotionEvent.ACTION_BUTTON_PRESS, MotionEvent.ACTION_BUTTON_RELEASE -> {
                flushMove()
                sendButtons(event.buttonState)
            }
            MotionEvent.ACTION_SCROLL -> {
                flushMove()
                // Same direction convention as Flutter's wheel path in InputModel:
                // wheel up / left is positive on the peer.
                val v = event.getAxisValue(MotionEvent.AXIS_VSCROLL)
                val h = event.getAxisValue(MotionEvent.AXIS_HSCROLL)
                if (v != 0f || h != 0f) {
                    channel.invokeMethod(
                        "onMouseWheel",
                        mapOf("dx" to -h.sign.toInt(), "dy" to v.sign.toInt())
                    )
                }
            }
            MotionEvent.ACTION_DOWN, MotionEvent.ACTION_UP -> {
                // Some mice report the primary button only as down/up.
                addMove(event)
                flushMove()
                sendButtons(event.buttonState)
            }
        }
        return true
    }

    private fun addMove(event: MotionEvent) {
        // SOURCE_MOUSE_RELATIVE: x/y are the deltas of each sample. Other captured
        // sources (touchpads) report AXIS_RELATIVE_X/Y.
        val relative = event.isFromSource(InputDevice.SOURCE_MOUSE_RELATIVE)
        for (i in 0 until event.historySize) {
            if (relative) {
                pendingDx += event.getHistoricalX(i)
                pendingDy += event.getHistoricalY(i)
            } else {
                pendingDx += event.getHistoricalAxisValue(MotionEvent.AXIS_RELATIVE_X, i)
                pendingDy += event.getHistoricalAxisValue(MotionEvent.AXIS_RELATIVE_Y, i)
            }
        }
        if (relative) {
            pendingDx += event.x
            pendingDy += event.y
        } else {
            pendingDx += event.getAxisValue(MotionEvent.AXIS_RELATIVE_X)
            pendingDy += event.getAxisValue(MotionEvent.AXIS_RELATIVE_Y)
        }
        if (!flushPosted) {
            flushPosted = true
            handler.postDelayed(flush, FLUSH_MS)
        }
    }

    private fun flushMove() {
        val dx = pendingDx.roundToInt()
        val dy = pendingDy.roundToInt()
        if (dx == 0 && dy == 0) return
        // Keep the sub-pixel remainder for the next batch.
        pendingDx -= dx
        pendingDy -= dy
        channel.invokeMethod("onMouseDelta", mapOf("dx" to dx, "dy" to dy))
    }

    /** Sends one event per button whose state changed; values are Flutter's button bits. */
    private fun sendButtons(state: Int) {
        val now = toFlutterButtons(state)
        val changed = now xor buttons
        if (changed == 0) return
        for (bit in FLUTTER_BUTTONS) {
            if ((changed and bit) != 0) {
                channel.invokeMethod(
                    "onMouseButton",
                    mapOf("buttons" to bit, "down" to ((now and bit) != 0))
                )
            }
        }
        buttons = now
    }

    private fun releaseButtons() {
        if (buttons != 0) sendButtons(0)
    }

    private fun toFlutterButtons(state: Int): Int {
        var b = 0
        if ((state and MotionEvent.BUTTON_PRIMARY) != 0) b = b or 0x01
        if ((state and MotionEvent.BUTTON_SECONDARY) != 0) b = b or 0x02
        if ((state and MotionEvent.BUTTON_TERTIARY) != 0) b = b or 0x04
        if ((state and MotionEvent.BUTTON_BACK) != 0) b = b or 0x08
        if ((state and MotionEvent.BUTTON_FORWARD) != 0) b = b or 0x10
        return b
    }

    companion object {
        private const val FLUSH_MS = 8L
        private const val ENABLE_TIMEOUT_MS = 500L
        private val FLUTTER_BUTTONS = intArrayOf(0x01, 0x02, 0x04, 0x08, 0x10)
    }
}
