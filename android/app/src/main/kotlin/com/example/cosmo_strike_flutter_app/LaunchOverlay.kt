package com.example.cosmo_strike_flutter_app

import android.app.Activity
import android.content.Context
import android.graphics.Canvas
import android.graphics.Paint
import android.os.Build
import android.view.View
import android.view.ViewGroup

/**
 * Holds the launch picture (the ship, centred) over the first Flutter frame
 * while the system takes its own splash down: the copy it hands over shows no
 * icon for its first frames, which would blink. Flutter's LaunchSplash starts
 * with the same picture, so this can go at any moment without being seen.
 *
 * Same shape as tools/retro/build_brand.py and lib/widgets/launch_splash.dart.
 */
class LaunchOverlay private constructor(context: Context) : View(context) {
    private val dot = 7f * resources.displayMetrics.density
    private val ink = Paint().apply { color = 0xFF1C321F.toInt() }

    init {
        importantForAccessibility = IMPORTANT_FOR_ACCESSIBILITY_NO
    }

    override fun onDraw(canvas: Canvas) {
        canvas.drawColor(0xFFCCDDA4.toInt())
        val left = width / 2f - 21 / 2f * dot
        val top = height / 2f - 15 / 2f * dot
        for (i in HULL.indices step 3) {
            val x = left + HULL[i] * dot
            val y = top + HULL[i + 1] * dot
            canvas.drawRect(x, y, x + HULL[i + 2] * dot, y + dot, ink)
        }
    }

    private fun remove() {
        (parent as? ViewGroup)?.removeView(this)
    }

    /** Flutter's first frame is on screen underneath. */
    fun onFlutterReady() {
        // The system splash normally hands over at once; if it never does.
        postDelayed(::remove, if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) 250L else 0L)
    }

    companion object {
        /** The hull as x, y, width runs on its grid. */
        private val HULL = intArrayOf(
            4,0,9, 2,1,15, 4,2,4, 5,3,8, 2,4,8, 12,4,3, 0,5,10, 13,5,4, 2,6,18, 3,7,18, 2,8,18, 0,9,17, 2,10,13, 5,11,8, 4,12,4, 2,13,15, 4,14,9,
        )

        /** Covers [activity] with the launch picture. Call once, in onCreate. */
        fun install(activity: Activity): LaunchOverlay {
            val overlay = LaunchOverlay(activity)
            overlay.translationZ = 1000f
            (activity.window.decorView as ViewGroup).addView(
                overlay,
                ViewGroup.LayoutParams(
                    ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT,
                ),
            )
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                activity.splashScreen.setOnExitAnimationListener { splash ->
                    splash.remove()
                    overlay.post(overlay::remove)
                }
            }
            return overlay
        }
    }
}
