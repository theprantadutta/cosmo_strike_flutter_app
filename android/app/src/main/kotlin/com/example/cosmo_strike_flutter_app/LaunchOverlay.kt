package com.example.cosmo_strike_flutter_app

import android.animation.Animator
import android.animation.AnimatorListenerAdapter
import android.animation.ValueAnimator
import android.app.Activity
import android.content.Context
import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.drawable.Drawable
import android.os.Build
import android.view.MotionEvent
import android.view.View
import android.view.ViewGroup
import android.view.animation.LinearInterpolator
import android.widget.ImageView
import android.window.SplashScreenView
import androidx.annotation.RequiresApi
import java.time.Duration
import java.time.Instant
import kotlin.math.ceil
import kotlin.math.floor
import kotlin.math.max
import kotlin.math.min

/**
 * The end of the launch splash: the ship dashes off the screen and the LCD
 * breaks up, block by block behind it, onto the first real screen.
 *
 * Android 12+ plays the entrance itself (drawable-v31/splash_launch.xml: the
 * dots switch on column by column); older versions show the still
 * launch_background. Both stay up until Flutter draws its first frame, which
 * main.dart holds back until Home is ready. This view then covers that frame
 * with the same picture and plays the exit, so the animation never adds
 * loading time. If Home is ready while the dots are still filling in, the
 * entrance is finished here from the same moment.
 *
 * Shapes and timing mirror tools/retro/build_brand.py and
 * ios/Runner/SceneDelegate.swift: change all three together.
 */
class LaunchOverlay private constructor(context: Context) : View(context) {
    private val density = resources.displayMetrics.density
    private val dot = DOT_DP * density

    /** Centre of the mark and of the wordmark, in this view (NaN = default). */
    private var markX = Float.NaN
    private var markY = Float.NaN
    private var brandY = Float.NaN

    private var entranceMs = ENTRANCE_MS.toFloat()
    private var exitMs = 0f
    private var animator: ValueAnimator? = null
    private var started = false

    private val brand: Drawable? = runCatching { context.getDrawable(R.drawable.branding) }.getOrNull()

    // Hard edges: these are LCD dots.
    private val ink = Paint().apply { color = INK }
    private val screen = Paint().apply { color = PAPER }

    init {
        importantForAccessibility = IMPORTANT_FOR_ACCESSIBILITY_NO
    }

    // Home is live underneath: never swallow a tap.
    @Suppress("ClickableViewAccessibility")
    override fun onTouchEvent(event: MotionEvent): Boolean = false

    /** Takes over from the system splash exactly where it left off. */
    @RequiresApi(Build.VERSION_CODES.S)
    private fun takeOver(splash: SplashScreenView) {
        val here = IntArray(2).also(::getLocationInWindow)
        val there = IntArray(2)
        splash.iconView?.takeIf { it.width > 0 }?.let {
            it.getLocationInWindow(there)
            markX = there[0] - here[0] + it.width / 2f
            markY = there[1] - here[1] + it.height / 2f
        }
        // The wordmark view has no public getter.
        for (i in 0 until splash.childCount) {
            val child = splash.getChildAt(i)
            if (child === splash.iconView || child.width == 0 || child.height == 0) continue
            if (child is ImageView || child.background != null) {
                child.getLocationInWindow(there)
                brandY = there[1] - here[1] + child.height / 2f
            }
        }
        splash.iconAnimationStart?.let {
            val ms = Duration.between(it, Instant.now()).toMillis()
            entranceMs = ms.coerceIn(0L, ENTRANCE_MS).toFloat()
        }
    }

    private fun start() {
        if (started) return
        started = true
        if (!ValueAnimator.areAnimatorsEnabled()) {
            remove()
            return
        }
        // Finish switching on first when the app was faster than the dots.
        val from = entranceMs
        val wait = max(0f, READY_MS - from)
        animator = ValueAnimator.ofFloat(0f, wait + EXIT_MS).apply {
            duration = (wait + EXIT_MS).toLong()
            interpolator = LinearInterpolator()
            addUpdateListener {
                val t = it.animatedValue as Float
                entranceMs = from + t
                exitMs = max(0f, t - wait)
                invalidate()
            }
            addListener(object : AnimatorListenerAdapter() {
                override fun onAnimationEnd(animation: Animator) = remove()
            })
            start()
        }
    }

    private fun remove() {
        (parent as? ViewGroup)?.removeView(this)
    }

    override fun onDetachedFromWindow() {
        animator?.removeAllListeners()
        animator?.cancel()
        super.onDetachedFromWindow()
    }

    override fun onDraw(canvas: Canvas) {
        val cx = if (markX.isNaN()) width / 2f else markX
        val cy = if (markY.isNaN()) height / 2f else markY
        val gone = phase(exitMs, 90f, EXIT_MS)
        if (gone <= 0f) {
            canvas.drawColor(PAPER)
        } else {
            // Blocks go from left to right, a little out of order.
            val size = BLOCK_DP * density
            val cols = ceil(width / size).toInt()
            val rows = ceil(height / size).toInt()
            for (x in 0 until cols) {
                for (y in 0 until rows) {
                    val order = (x * 37 + y * 53 + x * y * 7) % 100 / 100f
                    if (gone >= x / cols.toFloat() * .7f + order * .3f) continue
                    canvas.drawRect(x * size, y * size, (x + 1) * size, (y + 1) * size, screen)
                }
            }
        }
        if (exitMs < 90f) drawBrand(canvas, cx)

        // Dip back two dots, then go. Whole dots only.
        val dip = phase(exitMs, 0f, 90f)
        val go = phase(exitMs, 90f, 420f)
        val move = floor(-2f * dip + go * go * (width / dot)) * dot
        val left = cx - COLS / 2f * dot + move
        val top = cy - ROWS / 2f * dot
        val on = floor((entranceMs - 60f) / 22f).toInt()
        for (i in HULL.indices step 3) {
            val x = HULL[i]
            val end = min(x + HULL[i + 2], on + 1)
            if (end > x) dots(canvas, left, top, x, HULL[i + 1], end - x)
        }
        if (entranceMs < 560f) return
        val beat = ((entranceMs - 560f) / 90f).toInt() % 2
        if (exitMs > 0f) {
            for (x in 1..9) dots(canvas, left, top, -x, 7, 1)
            for (x in 1..4) {
                dots(canvas, left, top, -x, 6, 1)
                dots(canvas, left, top, -x, 8, 1)
            }
        } else if (beat == 0) {
            dots(canvas, left, top, -1, 7, 1)
            dots(canvas, left, top, -3, 7, 1)
        } else {
            dots(canvas, left, top, -2, 7, 1)
            dots(canvas, left, top, -1, 6, 1)
            dots(canvas, left, top, -1, 8, 1)
        }
    }

    private fun dots(canvas: Canvas, left: Float, top: Float, x: Int, y: Int, w: Int) =
        canvas.drawRect(left + x * dot, top + y * dot, left + (x + w) * dot, top + (y + 1) * dot, ink)

    private fun drawBrand(canvas: Canvas, cx: Float) {
        val image = brand ?: return
        val w = 200f * density
        val h = 80f * density
        // Android 12+ puts it 60 dp up, launch_background.xml 24 dp.
        val margin = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) 60f else 24f
        val y = if (brandY.isNaN()) height - margin * density - h / 2f else brandY
        image.setBounds(
            (cx - w / 2).toInt(), (y - h / 2).toInt(), (cx + w / 2).toInt(), (y + h / 2).toInt(),
        )
        image.draw(canvas)
    }

    companion object {
        /** windowSplashScreenAnimationDuration in values-v31/styles.xml. */
        private const val ENTRANCE_MS = 900L
        private const val READY_MS = 560f
        private const val EXIT_MS = 560f

        /** The system splash normally hands over at once; if it never does. */
        private const val HAND_OVER_LIMIT_MS = 250L

        private const val DOT_DP = 7f
        private const val BLOCK_DP = 28f
        private const val COLS = 21
        private const val ROWS = 15
        private val PAPER = 0xFFCCDDA4.toInt()
        private val INK = 0xFF1C321F.toInt()

        /** The hull as x, y, width runs on its grid. */
        private val HULL = intArrayOf(
            4,0,9, 2,1,15, 4,2,4, 5,3,8, 2,4,8, 12,4,3, 0,5,10, 13,5,4, 2,6,18, 3,7,18, 2,8,18, 0,9,17, 2,10,13, 5,11,8, 4,12,4, 2,13,15, 4,14,9,
        )

        /** Covers [activity] with the splash picture. Call once, in onCreate. */
        fun install(activity: Activity): LaunchOverlay {
            val overlay = LaunchOverlay(activity)
            // Above everything in the window, the system's copy of its splash
            // included: that copy shows no icon for its first frames.
            overlay.translationZ = 1000f
            (activity.window.decorView as ViewGroup).addView(
                overlay,
                ViewGroup.LayoutParams(
                    ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT,
                ),
            )
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                activity.splashScreen.setOnExitAnimationListener { splash ->
                    if (!overlay.started && overlay.isAttachedToWindow) overlay.takeOver(splash)
                    overlay.invalidate()
                    overlay.start()
                    splash.remove()
                }
            }
            return overlay
        }

        private fun phase(t: Float, from: Float, to: Float) = ((t - from) / (to - from)).coerceIn(0f, 1f)
    }

    /** Flutter's first frame (Home) is on screen underneath. */
    fun onFlutterReady() {
        val delay = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) HAND_OVER_LIMIT_MS else 0L
        postDelayed({ start() }, delay)
    }
}
