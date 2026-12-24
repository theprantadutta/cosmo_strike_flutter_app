package com.example.cosmo_strike_flutter_app

import android.animation.Animator
import android.animation.AnimatorListenerAdapter
import android.animation.ValueAnimator
import android.app.Activity
import android.content.Context
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.LinearGradient
import android.graphics.Paint
import android.graphics.Path
import android.graphics.RadialGradient
import android.graphics.Shader
import android.graphics.drawable.Drawable
import android.os.Build
import android.view.MotionEvent
import android.view.View
import android.view.ViewGroup
import android.view.animation.DecelerateInterpolator
import android.view.animation.LinearInterpolator
import android.view.animation.OvershootInterpolator
import android.widget.ImageView
import android.window.SplashScreenView
import androidx.annotation.RequiresApi
import java.time.Duration
import java.time.Instant
import kotlin.math.hypot
import kotlin.math.max

/**
 * The end of the launch splash: the ship blasts off and a prism ring opens
 * from the sun onto the first real screen.
 *
 * Android 12+ plays the entrance itself (drawable-v31/splash_launch.xml);
 * older versions show the still launch_background. Both stay up until Flutter
 * draws its first frame, which main.dart holds back until Home is ready. This
 * view then covers that frame with the same picture and plays the exit, so
 * the animation never adds loading time. If Home is ready while the ship is
 * still flying in, the entrance is finished here from the same moment.
 *
 * Shapes and timing mirror tools/marketing/render_logo_options.py and
 * ios/Runner/SceneDelegate.swift: change all three together.
 */
class LaunchOverlay private constructor(context: Context) : View(context) {
    private val density = resources.displayMetrics.density
    private val unit = UNIT_DP * density

    /** Centre of the mark and of the wordmark, in this view (NaN = default). */
    private var markX = Float.NaN
    private var markY = Float.NaN
    private var brandY = Float.NaN

    private var entranceMs = ENTRANCE_MS.toFloat()
    private var exitMs = 0f
    private var animator: ValueAnimator? = null
    private var started = false

    private val brand: Drawable? = runCatching { context.getDrawable(R.drawable.branding) }.getOrNull()

    private val fill = Paint(Paint.ANTI_ALIAS_FLAG)
    private val stroke = Paint(Paint.ANTI_ALIAS_FLAG).apply { style = Paint.Style.STROKE }
    private val hole = Path()
    private val sunClip = Path().apply { addCircle(SUN_X, SUN_Y, SUN_R, Path.Direction.CW) }

    private val sunShader = LinearGradient(182f, 800f, 842f, 140f, PRISM, PRISM_AT, Shader.TileMode.CLAMP)
    private val glowShader = RadialGradient(
        SUN_X, SUN_Y, 470f,
        intArrayOf(0x99FF8AD8.toInt(), 0x80FF8AD8.toInt(), 0x26FF8AD8, 0x00FF8AD8),
        floatArrayOf(0f, .68f, .82f, 1f), Shader.TileMode.CLAMP,
    )
    private val litShader = vertical(-430f, 330f, 0xFFFFFFFF.toInt(), 0xFFC9C6DE.toInt())
    private val dimShader = vertical(-430f, 330f, 0xFF6F6A94.toInt(), 0xFF38335A.toInt())
    private val midShader = vertical(-40f, 330f, 0xFFB9B4D6.toInt(), 0xFF7E78A6.toInt())
    private val flameShader =
        vertical(300f, 470f, Color.WHITE, 0xFF7CF5FF.toInt(), 0x007CF5FF)
    private val spineShader = LinearGradient(-26f, 320f, 26f, -430f, PRISM, PRISM_AT, Shader.TileMode.CLAMP)

    private val leftHull = polygon(0f, -430f, -62f, -40f, -290f, 200f, -190f, 330f, 0f, 235f)
    private val rightHull = polygon(0f, -430f, 62f, -40f, 290f, 200f, 190f, 330f, 0f, 235f)
    private val leftWing = polygon(-62f, -40f, -290f, 200f, -190f, 330f, -70f, 150f)
    private val rightWing = polygon(62f, -40f, 70f, 150f, 190f, 330f, 290f, 200f)
    private val spine = polygon(0f, -430f, -16f, -60f, -26f, 320f, 26f, 320f, 16f, -60f)
    private val flame = polygon(-46f, 300f, 0f, 470f, 46f, 300f)
    private val canopy = Path().apply {
        moveTo(0f, -205f)
        cubicTo(34f, -150f, 38f, -70f, 0f, -20f)
        cubicTo(-38f, -70f, -34f, -150f, 0f, -205f)
        close()
    }
    private val glint = Path().apply {
        moveTo(-6f, -182f)
        cubicTo(-24f, -140f, -26f, -95f, -12f, -62f)
        cubicTo(-14f, -100f, -12f, -140f, -6f, -182f)
        close()
    }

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
        // Finish the fly-in first when the app was faster than the ship.
        val from = entranceMs
        val wait = max(0f, SHIP_READY_MS - from)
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
        val sunY = cy + (SUN_Y - ART_CY) * unit

        // The opening: everything but the ship is cut away from the sun out.
        val open = phase(exitMs, 170f, EXIT_MS).let { it * it }
        val radius = open * (hypot(width.toFloat(), height.toFloat()) * .62f)
        canvas.save()
        if (radius > 0f) {
            hole.rewind()
            hole.fillType = Path.FillType.EVEN_ODD
            hole.addRect(0f, 0f, width.toFloat(), height.toFloat(), Path.Direction.CW)
            hole.addCircle(cx, sunY, radius, Path.Direction.CW)
            canvas.clipPath(hole)
        }
        canvas.drawColor(BACKGROUND)
        drawBrand(canvas, cx)
        canvas.save()
        canvas.translate(cx, cy)
        canvas.scale(unit, unit)
        canvas.translate(-ART_CX, -ART_CY)
        drawSun(canvas)
        canvas.restore()
        canvas.restore()

        if (radius > 0f) {
            stroke.shader = null
            stroke.color = 0xFF7CF5FF.toInt()
            stroke.alpha = (255 * (1f - open)).toInt()
            stroke.strokeWidth = 5f * density
            canvas.drawCircle(cx, sunY, radius, stroke)
            stroke.color = 0xFFFF8AD8.toInt()
            stroke.alpha = (170 * (1f - open)).toInt()
            stroke.strokeWidth = 12f * density
            canvas.drawCircle(cx, sunY, radius + 8f * density, stroke)
        }

        canvas.save()
        canvas.translate(cx, cy)
        canvas.scale(unit, unit)
        canvas.translate(-ART_CX, -ART_CY)
        drawShip(canvas, cy)
        canvas.restore()
    }

    private fun drawBrand(canvas: Canvas, cx: Float) {
        val image = brand ?: return
        val w = 200f * density
        val h = 80f * density
        // Android 12+ puts it 60 dp up, launch_background.xml 24 dp.
        val margin = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) 60f else 24f
        val y = if (brandY.isNaN()) height - margin * density - h / 2f else brandY
        image.alpha = (255 * (1f - phase(exitMs, 0f, 200f))).toInt()
        image.setBounds(
            (cx - w / 2).toInt(), (y - h / 2).toInt(), (cx + w / 2).toInt(), (y + h / 2).toInt(),
        )
        image.draw(canvas)
    }

    private fun drawSun(canvas: Canvas) {
        val s = SUN_FROM + (1f - SUN_FROM) * OVERSHOOT.getInterpolation(phase(entranceMs, 0f, 500f))
        canvas.save()
        canvas.scale(s, s, SUN_X, SUN_Y)
        fill.shader = glowShader
        canvas.drawCircle(SUN_X, SUN_Y, 470f, fill)
        fill.shader = sunShader
        canvas.drawCircle(SUN_X, SUN_Y, SUN_R, fill)
        canvas.clipPath(sunClip)
        fill.shader = null
        fill.color = 0xFF1B0C46.toInt()
        canvas.drawRect(150f, 590f, 874f, 610f, fill)
        canvas.drawRect(150f, 650f, 874f, 680f, fill)
        canvas.drawRect(150f, 722f, 874f, 764f, fill)
        canvas.restore()

        val ring = phase(entranceMs, 520f, 900f)
        if (ring > 0f && ring < 1f) {
            stroke.color = 0xFF7CF5FF.toInt()
            stroke.alpha = (230 * (1f - ring)).toInt()
            stroke.strokeWidth = 10f
            canvas.drawCircle(SUN_X, SUN_Y, 334f * (1f + .5f * CUBIC.getInterpolation(ring)), stroke)
        }
    }

    private fun drawShip(canvas: Canvas, cy: Float) {
        val arrive = QUINT.getInterpolation(phase(entranceMs, 80f, 700f))
        if (arrive <= 0f) return
        // Dip, then accelerate off the top edge.
        val dip = phase(exitMs, 0f, 110f)
        val go = phase(exitMs, 90f, 440f)
        val away = cy / unit + 900f
        val y = 260f * (1f - arrive) + 26f * dip - go * go * go * away

        val lit = OVERSHOOT.getInterpolation(phase(entranceMs, 360f, 680f))
        val flicker = if (entranceMs < 700f) 1f else {
            val beat = ((entranceMs - 700f) / 110f) % 2f
            1f - .22f * (if (beat < 1f) beat else 2f - beat)
        }
        val burn = lit * flicker + dip * 1.1f + go * 4f

        canvas.save()
        canvas.translate(0f, y)
        canvas.scale(arrive, arrive, ART_CX, 520f)
        canvas.translate(ART_CX, 520f)
        canvas.scale(.98f, .98f)
        fill.color = Color.BLACK
        if (burn > 0f) {
            canvas.save()
            canvas.scale(1f, burn, 0f, 300f)
            shape(canvas, flame, flameShader)
            canvas.restore()
        }
        shape(canvas, leftHull, litShader)
        shape(canvas, rightHull, dimShader)
        shape(canvas, leftWing, midShader)
        shape(canvas, rightWing, 0xFF4A446F.toInt())
        shape(canvas, spine, spineShader)
        shape(canvas, canopy, 0xFF0B0914.toInt())
        shape(canvas, glint, 0xFF7CF5FF.toInt())
        canvas.restore()
    }

    private fun shape(canvas: Canvas, path: Path, shader: Shader) {
        fill.shader = shader
        canvas.drawPath(path, fill)
    }

    private fun shape(canvas: Canvas, path: Path, color: Int) {
        fill.shader = null
        fill.color = color
        canvas.drawPath(path, fill)
    }

    companion object {
        /** windowSplashScreenAnimationDuration in values-v31/styles.xml. */
        private const val ENTRANCE_MS = 900L
        private const val SHIP_READY_MS = 700f
        private const val EXIT_MS = 560f

        /** The system splash normally hands over at once; if it never does. */
        private const val HAND_OVER_LIMIT_MS = 250L

        private const val UNIT_DP = 256f * .66f / 1024f
        private const val ART_CX = 512f
        private const val ART_CY = 540f
        private const val SUN_X = 512f
        private const val SUN_Y = 470f
        private const val SUN_R = 330f
        private const val SUN_FROM = .9f
        private val BACKGROUND = 0xFF0A0A0D.toInt()
        private val PRISM = intArrayOf(
            0xFF7CF5FF.toInt(), 0xFFA78BFA.toInt(), 0xFFFF8AD8.toInt(), 0xFFFFD58A.toInt(),
        )
        private val PRISM_AT = floatArrayOf(0f, .38f, .7f, 1f)
        private val OVERSHOOT = OvershootInterpolator()
        private val QUINT = DecelerateInterpolator(2.5f)
        private val CUBIC = DecelerateInterpolator(1.5f)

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

        private fun vertical(from: Float, to: Float, vararg colors: Int) =
            LinearGradient(0f, from, 0f, to, colors, null, Shader.TileMode.CLAMP)

        private fun polygon(vararg p: Float) = Path().apply {
            moveTo(p[0], p[1])
            for (i in 2 until p.size step 2) lineTo(p[i], p[i + 1])
            close()
        }
    }

    /** Flutter's first frame (Home) is on screen underneath. */
    fun onFlutterReady() {
        val delay = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) HAND_OVER_LIMIT_MS else 0L
        postDelayed({ start() }, delay)
    }
}
